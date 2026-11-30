// Munshi server: serves the PWA and turns voice transcripts / photos / text into ledger actions with Claude
// (or Gemini). Stateless: runs on Render, Vercel, Cloud Run or any Docker host.
import express from "express";
import Anthropic from "@anthropic-ai/sdk";
import { GoogleGenAI, Type } from "@google/genai";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = process.env.PORT || 8080;
// Comma-separated fallback chain: if a model is busy (503), times out (504) or errors, the next one is tried.
const MODELS = (process.env.GEMINI_MODELS || process.env.GEMINI_MODEL || "gemini-3.5-flash-lite,gemini-3.8-flash,gemini-3.7-flash")
  .split(",").map((s) => s.trim()).filter(Boolean);
const MODEL = MODELS[0];
const PER_MODEL_TIMEOUT_MS = Number(process.env.PER_MODEL_TIMEOUT_MS || 12000);
// Bookkeeping needs speed, not long reasoning: "low" by default; set GEMINI_THINKING="" to use the model default.
const THINKING = process.env.GEMINI_THINKING ?? "low";
const HAS_ANTHROPIC = !!process.env.ANTHROPIC_API_KEY;
const HAS_GEMINI = !!process.env.GEMINI_API_KEY;
// AI_PROVIDER=anthropic|gemini|mock; default: Claude when ANTHROPIC_API_KEY is set, else Gemini, else mock.
const PROVIDER = process.env.MOCK === "1" ? "mock" : (process.env.AI_PROVIDER || (HAS_ANTHROPIC ? "anthropic" : HAS_GEMINI ? "gemini" : "mock"));
const MOCK = PROVIDER === "mock";

const AI_TIMEOUT_MS = Number(process.env.AI_TIMEOUT_MS || 30000);
const ai = HAS_GEMINI ? new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY, httpOptions: { timeout: AI_TIMEOUT_MS } }) : null;
// Claude: reads ANTHROPIC_API_KEY from the environment.
const claude = HAS_ANTHROPIC ? new Anthropic({ timeout: AI_TIMEOUT_MS, maxRetries: 1 }) : null;
const CLAUDE_MODEL = process.env.ANTHROPIC_MODEL || "claude-opus-5-5";
// Bookkeeping entries are short and need speed: low effort by default (thinking can't be turned off on Opus 5.5).
const CLAUDE_EFFORT = process.env.ANTHROPIC_EFFORT || "low";
const ACTIVE_MODEL = PROVIDER === "anthropic" ? CLAUDE_MODEL : PROVIDER === "gemini" ? MODEL : "mock";

const MAX_IMAGES = 6;
const MAX_B64 = 8 * 1024 * 1024; // ~6 MB binary per audio/image part
const RATE_LIMIT = Number(process.env.RATE_LIMIT_PER_MIN || 30);

const log = (level, msg, extra = {}) =>
  console[level === "error" ? "error" : "log"](JSON.stringify({ level, msg, time: new Date().toISOString(), ...extra }));

const app = express();
app.disable("x-powered-by");
app.set("trust proxy", true); // behind Cloud Run / Render / nginx etc.

// Security headers (no external dependency).
app.use((_req, res, next) => {
  res.set({
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "strict-origin-when-cross-origin",
    "Permissions-Policy": "microphone=(self), camera=(self), geolocation=()",
    "Content-Security-Policy":
      "default-src 'self'; img-src 'self' data: blob:; media-src 'self' blob:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'",
  });
  next();
});

// Simple fixed-window rate limit per IP for the AI endpoint.
const hits = new Map();
setInterval(() => hits.clear(), 60_000).unref();
function rateLimit(req, res, next) {
  const n = (hits.get(req.ip) || 0) + 1;
  hits.set(req.ip, n);
  if (n > RATE_LIMIT) return res.status(429).json({ error: "Too many requests. Wait a minute." });
  next();
}

app.use(express.json({ limit: "25mb" }));
// no-cache = revalidate with ETag each load, so a new deploy shows up at once.
app.use(express.static(path.join(__dirname, "public"), { setHeaders: (res, p) => {
  res.set("Cache-Control", p.endsWith(".svg") ? "public, max-age=86400" : "no-cache");
} }));

function validate(body) {
  const { audio, images = [], text = "" } = body || {};
  if (typeof text !== "string" || text.length > 2000) return "Text too long.";
  if (!Array.isArray(images) || images.length > MAX_IMAGES) return `At most ${MAX_IMAGES} photos.`;
  for (const p of [audio, ...images].filter(Boolean)) {
    if (typeof p.data !== "string" || p.data.length > MAX_B64) return "A file is too large.";
    if (p.mimeType && !/^(audio|image)\/[\w.+-]+$/.test(p.mimeType)) return "Unsupported file type.";
  }
  if (!audio && !images.length && !text.trim()) return "Send audio, images or text.";
  return null;
}

const ACTION_TYPES = [
  "add_credit",      // customer took goods on udhaar: their balance goes up
  "record_payment",  // customer paid us: their balance goes down
  "make_payment",    // we paid a supplier: what we owe goes down
  "add_purchase",    // we bought stock from a supplier (from a bill or voice)
  "update_stock",    // stock in (+) or out (-) without money
  "import_khata",    // one line from a photographed paper khata page: opening balance
  "query_balance",   // question, no write
];

const responseSchema = {
  type: Type.OBJECT,
  properties: {
    transcript: { type: Type.STRING, description: "What the user said, verbatim, in the script they spoke (empty if no audio)." },
    readback: { type: Type.STRING, description: "Short confirmation to speak back to the shopkeeper, in the same language mix they used. Mention party, amount and item." },
    answer: { type: Type.STRING, description: "For query_balance only: the answer in the user's language. Otherwise empty." },
    actions: {
      type: Type.ARRAY,
      items: {
        type: Type.OBJECT,
        properties: {
          type: { type: Type.STRING, enum: ACTION_TYPES },
          party: { type: Type.STRING, description: "Customer or supplier name as commonly written, e.g. 'Sharma ji'. Reuse an existing name from context when it clearly matches." },
          item: { type: Type.STRING, description: "Item name in simple English or Hinglish, e.g. 'atta', 'Parle-G'. Empty if none." },
          qty: { type: Type.NUMBER, description: "Quantity. For update_stock: positive = stock received, negative = sold/used." },
          unit: { type: Type.STRING, description: "kg, g, litre, packet, piece, box, bag, etc." },
          amount: { type: Type.NUMBER, description: "Rupees. Exactly as spoken or printed. Never invent; use 0 if unknown." },
          due_date: { type: Type.STRING, description: "ISO date YYYY-MM-DD if a due date is said (kal = tomorrow). Empty otherwise." },
          note: { type: Type.STRING },
          confidence: { type: Type.NUMBER, description: "0 to 1: how sure you are this action is right." },
          needs_review: { type: Type.BOOLEAN, description: "true if anything is ambiguous, unreadable or missing." },
        },
        required: ["type", "party", "amount", "confidence", "needs_review"],
      },
    },
  },
  required: ["readback", "actions"],
};

const LANG_NAMES = { en: "English", hi: "Hindi in Devanagari script", bn: "Bengali in Bengali script", ne: "Nepali in Devanagari script", mr: "Marathi in Devanagari script" };

const claudeSchema = {
  type: "object",
  additionalProperties: false,
  required: ["transcript", "readback", "answer", "actions"],
  properties: {
    transcript: { type: "string" },
    readback: { type: "string" },
    answer: { type: "string" },
    actions: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["type", "party", "item", "qty", "unit", "amount", "due_date", "note", "confidence", "needs_review"],
        properties: {
          type: { type: "string", enum: ACTION_TYPES },
          party: { type: "string" },
          item: { type: "string" },
          qty: { type: "number" },
          unit: { type: "string" },
          amount: { type: "number" },
          due_date: { type: "string" },
          note: { type: "string" },
          confidence: { type: "number" },
          needs_review: { type: "boolean" },
        },
      },
    },
  },
};

function systemPrompt(ctx, lang) {
  const today = new Date().toISOString().slice(0, 10);
  return `You are Munshi, a careful bookkeeper for a small Indian shop or distributor.
Today is ${today}. The shopkeeper speaks Hindi, Hinglish, Bangla-mix, Nepali-mix or English, often with background noise, and may correct themselves mid-sentence ("nahi nahi, 15 kilo") - always use the corrected value.
Turn the input (voice transcript, photos, text) into ledger actions.
Fields: party = customer/supplier name as commonly written ("Sharma ji"), reusing an existing name from the list below when it clearly matches; item = simple name ("atta", "Parle-G"); qty = quantity (update_stock: positive = received, negative = sold/used); unit = kg, litre, packet, piece, bag…; amount = rupees, exactly as spoken or printed, 0 if unknown; due_date = YYYY-MM-DD if a due date is said (kal = tomorrow), else ""; note = short note or ""; confidence = 0 to 1; needs_review = true when anything is ambiguous or unreadable; transcript = the input as heard ("" for photos only); answer = only for query_balance, else "".
Voice input arrives as speech-to-text and can contain recognition mistakes (wrong spellings of names or numbers in words): use the most likely meaning and set needs_review when unsure.
Rules:
- add_credit with item + qty already reduces stock: NEVER add a separate update_stock for the same goods. Use update_stock only for stock movement with no customer (received, sold for cash, damaged).
- Several items with ONE total amount = one add_credit per item, but the total goes on the FIRST item only; the other items get amount 0. Never repeat the same amount on several actions.
- udhaar / baaki / credit diya / le gaya = add_credit. Paise diye / jama / payment aaya / UPI kiya (by customer) = record_payment.
- A supplier bill photo = add_purchase per bill (amount = bill total) plus item lines as update_stock with positive qty, party = supplier name.
- If the shopkeeper says they paid part of a bill, also add make_payment for that part.
- A photographed paper khata / ledger page = one import_khata per customer line with their outstanding balance as amount. Unreadable lines: needs_review=true.
- If no quantity or unit is said, use qty 0 and empty unit (don't guess 1). If no customer is named (cash sale, stock arrived), leave party empty.
- Never invent amounts, names or quantities. If missing or unclear, set needs_review=true and say what is unclear in readback.
- Keep numbers exactly as spoken or printed. "dedh sau" = 150, "dhai hazaar" = 2500, "sava" = 1.25x.
- A question like "Sharma ji ka kitna baaki hai?" = query_balance; answer it from context balances.
- readback: one short sentence ending with a confirmation question${LANG_NAMES[lang] ? `, written in ${LANG_NAMES[lang]} (the shopkeeper's chosen app language), whatever language they spoke in` : ' in the language mix the shopkeeper used, ending like "sahi hai?"'}. The answer field for questions uses the same language.
- Keep party and item names as the shopkeeper said them; numbers stay as digits.
${ctx?.current_party ? `The shopkeeper is on the ledger page of "${String(ctx.current_party).slice(0, 60)}": if no name is said, the entry is for this party.\n` : ""}Existing customers/suppliers with balances (positive = they owe us, negative = we owe them):
${JSON.stringify(ctx?.parties || []).slice(0, 4000)}
Existing stock items: ${JSON.stringify(ctx?.items || []).slice(0, 2000)}`;
}

function mockResult(body) {
  const hasImage = (body.images || []).length > 0;
  if (hasImage) {
    return {
      transcript: "",
      readback: "Gupta Traders ka bill: 3 items, total 4,860 rupaye. Sahi hai?",
      answer: "",
      actions: [
        { type: "add_purchase", party: "Gupta Traders", item: "", qty: 0, unit: "", amount: 4860, due_date: "", note: "Bill #2231", confidence: 0.93, needs_review: false },
        { type: "update_stock", party: "Gupta Traders", item: "atta", qty: 50, unit: "kg", amount: 0, due_date: "", note: "", confidence: 0.95, needs_review: false },
        { type: "update_stock", party: "Gupta Traders", item: "Parle-G", qty: 24, unit: "packet", amount: 0, due_date: "", note: "", confidence: 0.9, needs_review: false },
        { type: "update_stock", party: "Gupta Traders", item: "sarson tel", qty: 10, unit: "litre", amount: 0, due_date: "", note: "Quantity smudged", confidence: 0.55, needs_review: true },
      ],
    };
  }
  const tomorrow = new Date(Date.now() + 86400000).toISOString().slice(0, 10);
  return {
    transcript: body.text || "Sharma ji ko 20 kilo atta udhaar, 1150 rupaye, kal tak",
    readback: "Sharma ji, 20 kilo atta, 1,150 udhaar, kal tak. Sahi hai?",
    answer: "",
    actions: [
      { type: "add_credit", party: "Sharma ji", item: "atta", qty: 20, unit: "kg", amount: 1150, due_date: tomorrow, note: "", confidence: 0.96, needs_review: false },
    ],
  };
}

app.post("/api/parse", rateLimit, auth, async (req, res) => {
  const t0 = Date.now();
  const bad = validate(req.body);
  if (bad) return res.status(400).json({ error: bad });
  const { audio, images = [], text = "", context = {} } = req.body;
  try {
    if (MOCK) {
      await new Promise((r) => setTimeout(r, 600));
      return res.json({ ...mockResult(req.body), latency_ms: Date.now() - t0, model: "mock" });
    }
    const system = systemPrompt(context, typeof req.body.lang === "string" ? req.body.lang : "");
    const spoken = req.body.source === "voice";
    let parsed, used;
    if (PROVIDER === "anthropic" && !audio) {
      ({ parsed, used } = await parseWithClaude({ text, images, system, spoken }));
    } else {
      if (!ai) return res.status(400).json({ error: "Voice ke liye phone ki speech recognition use karein (audio upload band hai)." });
    const parts = [];
    if (text.trim()) parts.push({ text: `${spoken ? "Spoken input (speech-to-text)" : "Typed input"}: ${text}` });
    if (audio?.data) parts.push({ inlineData: { mimeType: audio.mimeType || "audio/wav", data: audio.data } });
    for (const img of images.slice(0, 6)) {
      parts.push({ inlineData: { mimeType: img.mimeType || "image/jpeg", data: img.data } });
    }
    if (!text.trim()) parts.push({ text: audio && images.length ? "Use the voice instruction together with the photo(s)." : audio ? "Process this voice entry." : "Process these photo(s)." });

    let lastErr;
    // Each model gets one retry after a short pause when Google rate-limits (429).
    const attempts = MODELS.flatMap((m, i) => (i === 0 ? [m, m] : [m]));
    for (const [i, model] of attempts.entries()) {
      if (i === 1 && !/429|RESOURCE_EXHAUSTED/.test(String(lastErr?.message || ""))) continue;
      if (i === 1) await new Promise((r) => setTimeout(r, 2500));
      try {
        const result = await ai.models.generateContent({
          model,
          contents: [{ role: "user", parts }],
          config: {
            systemInstruction: system,
            responseMimeType: "application/json",
            responseSchema,
            temperature: 0.1,
            httpOptions: { timeout: PER_MODEL_TIMEOUT_MS },
            ...(THINKING && !model.includes("lite") ? { thinkingConfig: { thinkingLevel: THINKING } } : {}),
          },
        });
        parsed = JSON.parse(result.text);
        used = model;
        break;
      } catch (err) {
        lastErr = err;
        log("warn", "model failed, trying next", { model, err: String(err?.message || err).slice(0, 200) });
      }
    }
    if (!parsed) throw lastErr;
    }
    if (!Array.isArray(parsed.actions)) parsed.actions = [];
    // Guard: a credit sale already moves stock, so drop a duplicate stock-out for the same party + item.
    const credited = new Set(parsed.actions.filter((a) => a.type === "add_credit" && a.item)
      .map((a) => `${(a.party || "").toLowerCase()}|${a.item.toLowerCase()}`));
    parsed.actions = parsed.actions.filter((a) => !(a.type === "update_stock" && (a.qty || 0) < 0 &&
      credited.has(`${(a.party || "").toLowerCase()}|${(a.item || "").toLowerCase()}`)));
    // Guard: one spoken total split across items must not be booked twice.
    const seenAmount = new Set();
    for (const a of parsed.actions) {
      if (a.type !== "add_credit" || !a.amount) continue;
      const k = `${(a.party || "").toLowerCase()}|${a.amount}`;
      if (seenAmount.has(k)) { a.amount = 0; a.note = [a.note, "amount counted on first item"].filter(Boolean).join("; "); }
      else seenAmount.add(k);
    }
    const latency_ms = Date.now() - t0;
    log("info", "parse", { model: used, latency_ms, actions: parsed.actions.length, audio: !!audio, images: images.length });
    res.json({ ...parsed, latency_ms, model: used });
  } catch (err) {
    log("error", "parse failed", { err: String(err?.message || err).slice(0, 500) });
    res.status(502).json({ error: "Munshi could not understand that. Please try again." });
  }
});

// ---------- Claude ----------
async function parseWithClaude({ text, images, system, spoken }) {
  const content = [];
  for (const img of images.slice(0, MAX_IMAGES)) {
    content.push({ type: "image", source: { type: "base64", media_type: img.mimeType || "image/jpeg", data: img.data } });
  }
  content.push({
    type: "text",
    text: text.trim()
      ? `${spoken ? "Spoken input (speech-to-text)" : "Typed input"}: ${text}${images.length ? "\nUse it together with the photo(s)." : ""}`
      : "Process these photo(s).",
  });
  const request = {
    model: CLAUDE_MODEL,
    max_tokens: 8000,
    system,
    output_config: { effort: CLAUDE_EFFORT, format: { type: "json_schema", schema: claudeSchema } },
    messages: [{ role: "user", content }],
  };
  let msg;
  try {
    // Server-side refusal fallback (beta): a declined request is re-run on a fallback model in the same call.
    msg = await claude.beta.messages.create({ ...request, betas: ["server-side-fallback-2026-07-01"], fallbacks: "default" });
  } catch (err) {
    if (!(err instanceof Anthropic.BadRequestError)) throw err;
    log("warn", "claude beta request rejected, retrying without fallbacks", { err: String(err.message).slice(0, 200) });
    msg = await claude.messages.create(request);
  }
  if (msg.stop_reason === "refusal") throw new Error(`Claude declined (${msg.stop_details?.category ?? "unknown"})`);
  if (msg.stop_reason === "max_tokens") throw new Error("Claude response cut off");
  const block = msg.content.find((b) => b.type === "text");
  if (!block) throw new Error("Claude returned no text");
  return { parsed: JSON.parse(block.text), used: msg.model };
}

// ---------- WhatsApp OTP login (same design as PrismGo) ----------
// Codes are 6 digits, HMAC-hashed, valid OTP_TTL_SECONDS, max 5 tries, max 3 codes per 10 minutes per phone.
// Delivery: WhatsApp Cloud API authentication template when WHATSAPP_PHONE_NUMBER_ID + WHATSAPP_ACCESS_TOKEN
// are set; otherwise "console" (code logged, and returned to the app outside production for testing).
const AUTH_SECRET = process.env.AUTH_SECRET || crypto.randomBytes(32).toString("hex");
if (!process.env.AUTH_SECRET) log("warn", "AUTH_SECRET not set: sessions reset on restart");
const OTP_TTL_MS = Number(process.env.OTP_TTL_SECONDS || 300) * 1000;
const IS_PROD = process.env.NODE_ENV === "production";
const EXPOSE_CODE = !IS_PROD || process.env.OTP_EXPOSE_CODE === "true";
const WA_ID = process.env.WHATSAPP_PHONE_NUMBER_ID, WA_TOKEN = process.env.WHATSAPP_ACCESS_TOKEN;
const WA_TEMPLATE = process.env.WHATSAPP_OTP_TEMPLATE || "login_code";
const AUTH_REQUIRED = process.env.AUTH_REQUIRED === "1";
// Stateless: the code's hash travels to the app inside a signed challenge, so any server instance (serverless
// included) can verify it. Per-phone and per-challenge counters below are best-effort per instance.
const issuedAt = new Map(); // phone -> [timestamps]
const tries = new Map(); // challenge signature -> wrong attempts
setInterval(() => { issuedAt.clear(); tries.clear(); }, 600000).unref();

const hmac = (s) => crypto.createHmac("sha256", AUTH_SECRET).update(s).digest("hex");
const normPhone = (p) => { const d = String(p || "").replace(/\D/g, ""); return d.length === 10 ? "+91" + d : d.length === 12 && d.startsWith("91") ? "+" + d : null; };
const b64u = (s) => Buffer.from(s).toString("base64url");
function sign(payload) {
  const body = b64u(JSON.stringify(payload));
  return `${body}.${hmac(body)}`;
}
function unsign(tok) {
  const [body, sig] = String(tok || "").split(".");
  if (!body || !sig || sig.length !== 64) return null;
  if (!crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(hmac(body)))) return null;
  try { const p = JSON.parse(Buffer.from(body, "base64url").toString()); return p.exp > Date.now() ? p : null; } catch { return null; }
}
const signToken = (phone) => sign({ t: "session", sub: phone, exp: Date.now() + 30 * 864e5 });
const readToken = (tok) => { const p = unsign(tok); return p?.t === "session" ? p : null; };
async function sendWhatsAppCode(phone, code) {
  const r = await fetch(`https://graph.facebook.com/v21.0/${WA_ID}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${WA_TOKEN}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      messaging_product: "whatsapp", to: phone.replace("+", ""), type: "template",
      template: { name: WA_TEMPLATE, language: { code: "en" }, components: [
        { type: "body", parameters: [{ type: "text", text: code }] },
        { type: "button", sub_type: "url", index: "0", parameters: [{ type: "text", text: code }] },
      ] },
    }),
  });
  if (!r.ok) throw new Error(`WhatsApp send failed: ${r.status} ${(await r.text()).slice(0, 200)}`);
}

app.post("/api/auth/otp/request", rateLimit, async (req, res) => {
  const phone = normPhone(req.body?.phone);
  if (!phone) return res.status(400).json({ error: "10 digit mobile number daaliye." });
  const now = Date.now();
  const issued = (issuedAt.get(phone) || []).filter((t) => now - t < 600000);
  if (issued.length >= 3) return res.status(429).json({ error: "Bahut zyada code maange. Thodi der baad try karein." });
  issuedAt.set(phone, [...issued, now]);
  const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, "0");
  const challenge = sign({ t: "otp", p: phone, h: hmac(phone + ":" + code), exp: now + OTP_TTL_MS });
  let channel = "console";
  if (WA_ID && WA_TOKEN) {
    try { await sendWhatsAppCode(phone, code); channel = "whatsapp"; }
    catch (e) { log("error", "whatsapp otp failed", { err: String(e.message).slice(0, 300) }); }
  }
  if (channel === "console") log("info", "otp (console)", { phone: phone.slice(0, 5) + "*****" + phone.slice(-2), ...(EXPOSE_CODE ? { code } : {}) });
  if (channel === "console" && !EXPOSE_CODE) return res.status(503).json({ error: "WhatsApp abhi band hai. Thodi der baad try karein." });
  res.json({ sent: channel, phone, challenge, ...(channel === "console" && EXPOSE_CODE ? { devCode: code } : {}) });
});

app.post("/api/auth/otp/verify", rateLimit, (req, res) => {
  const phone = normPhone(req.body?.phone);
  const code = String(req.body?.code || "").replace(/\D/g, "");
  const ch = String(req.body?.challenge || "");
  const o = unsign(ch);
  const n = tries.get(ch) || 0;
  if (!phone || !o || o.t !== "otp" || o.p !== phone || n >= 5) return res.status(401).json({ error: "Code expire ho gaya. Naya code maangiye." });
  const ok = code.length === 6 && crypto.timingSafeEqual(Buffer.from(o.h), Buffer.from(hmac(phone + ":" + code)));
  if (!ok) { tries.set(ch, n + 1); return res.status(401).json({ error: `Galat code. ${4 - n} try bache.` }); }
  tries.set(ch, 5); // one-time use on this instance
  res.json({ token: signToken(phone), phone });
});

function auth(req, res, next) {
  const tok = (req.get("authorization") || "").replace(/^Bearer\s+/i, "");
  req.user = readToken(tok);
  if (AUTH_REQUIRED && !req.user) return res.status(401).json({ error: "Login karein." });
  next();
}

app.get("/api/health", (_req, res) => res.json({ ok: true, provider: PROVIDER, mock: MOCK, model: ACTIVE_MODEL, audio_upload: !!ai }));

// Body too large / bad JSON -> clean JSON error.
app.use((err, _req, res, _next) => {
  const status = err.status || 500;
  if (status >= 500) log("error", "unhandled", { err: String(err?.message || err) });
  res.status(status).json({ error: status === 413 ? "Upload too large." : "Bad request." });
});

// Vercel imports the app as a function; everywhere else it listens on PORT.
if (!process.env.VERCEL) {
  const server = app.listen(PORT, () => {
    log("info", `Munshi listening on :${PORT}`, { provider: PROVIDER, model: ACTIVE_MODEL });
  });
  for (const sig of ["SIGTERM", "SIGINT"]) {
    process.on(sig, () => {
      log("info", `${sig} received, shutting down`);
      server.close(() => process.exit(0));
      setTimeout(() => process.exit(1), 10_000).unref();
    });
  }
}

export default app;
