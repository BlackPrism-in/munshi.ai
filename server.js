// Munshi server: serves the web app and the API the web and Android apps use.
//   AI (Claude)        lib/ai.js     voice transcripts / text / photos -> ledger actions, with follow-up questions
//   Voice (Sarvam)     lib/stt.js    accurate speech-to-text for Indian languages (optional)
//   Login              lib/auth.js   WhatsApp OTP (Google Sign-In only if configured)
//   WhatsApp messages  lib/messaging.js  approved templates from Munshi's number (payment reminders)
//   Backup + limits    lib/store.js  Supabase (optional; falls back to per-instance memory for limits)
// Stateless: runs on Render, Cloud Run, Vercel or any Docker host.
import express from "express";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { log, IS_PROD } from "./lib/util.js";
import { AI_ENABLED, AUDIO_ENABLED, MODELS, parseEntry, mockResult } from "./lib/ai.js";
import { STT_ENABLED, transcribe, SttError } from "./lib/stt.js";
import {
  GOOGLE_WEB_CLIENT_ID, WHATSAPP_ENABLED, OTP_DEV, verifyGoogle, requestOtp, verifyOtp, sessionToken, readSession, SESSION_TTL_MS,
} from "./lib/auth.js";
import { SYNC_ENABLED, getLedger, putLedger, deleteUser, userCreatedAt, bumpUsage, recordLogin, logReminder } from "./lib/store.js";
import { MESSAGING, APP_URL, sendTemplate, reminderMessage } from "./lib/messaging.js";
import { hmac, normPhone } from "./lib/auth.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = process.env.PORT || 8080;
const MAX_IMAGES = 6;
const MAX_B64 = 8 * 1024 * 1024;
const RATE_LIMIT = Number(process.env.RATE_LIMIT_PER_MIN || 30);
// Fair use per user per day (India time). Generous for a shop; stops runaway cost from one account.
const DAILY_AI = Number(process.env.DAILY_AI_LIMIT || 300);
const DAILY_STT_SECONDS = Number(process.env.DAILY_STT_SECONDS || 900);
// Reminders sent from Munshi's WhatsApp number cost money per message: cap them per shop per day.
const DAILY_REMINDERS = Number(process.env.DAILY_REMINDERS || 50);
// Login is required for AI and voice in production (every request costs money).
const AUTH_REQUIRED = process.env.AUTH_REQUIRED ? process.env.AUTH_REQUIRED === "1" : IS_PROD;
const MOCK = !AI_ENABLED;

const app = express();
app.disable("x-powered-by");
app.set("trust proxy", true);

app.use((_req, res, next) => {
  res.set({
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "strict-origin-when-cross-origin",
    "Permissions-Policy": "microphone=(self), camera=(self), geolocation=()",
    "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
    "Content-Security-Policy": [
      "default-src 'self'",
      "img-src 'self' data: blob:",
      "media-src 'self' blob:",
      "style-src 'self'",
      "script-src 'self'",
      "connect-src 'self'",
      "frame-ancestors 'none'",
    ].join("; "),
  });
  next();
});

const hits = new Map();
setInterval(() => hits.clear(), 60_000).unref();
function rateLimit(req, res, next) {
  const key = req.user?.sub || req.ip;
  const n = (hits.get(key) || 0) + 1;
  hits.set(key, n);
  if (n > RATE_LIMIT) return res.status(429).json({ error: "Too many requests. Wait a minute." });
  next();
}

function auth(req, _res, next) {
  req.user = readSession((req.get("authorization") || "").replace(/^Bearer\s+/i, ""));
  next();
}
// A session stays signed for 30 days, so after the account is deleted its other sessions must be refused here:
// otherwise their next backup would recreate the account. A session is valid only if the users row exists and was
// created before the session was issued (a sign-up again after deletion doesn't revive old sessions).
// Each user's created_at is cached for 10 minutes; deleting the account clears it at once.
const accounts = new Map(); // user id -> { createdAt, checkedAt }
const SKEW_MS = 5_000; // server vs database clock (both NTP-synced)
async function sessionValid(session) {
  if (!SYNC_ENABLED) return true;
  const issuedAt = session.iat || session.exp - SESSION_TTL_MS;
  let a = accounts.get(session.sub);
  if (!a || Date.now() - a.checkedAt > 600_000) {
    try {
      a = { createdAt: await userCreatedAt(session.sub), checkedAt: Date.now() };
    } catch (err) {
      log("warn", "account check failed", { err: err.message.slice(0, 200) }); // don't lock people out when the database is down
      return true;
    }
    if (a.createdAt === null) return false; // not cached: a new login will create the row
    accounts.set(session.sub, a);
  }
  return a.createdAt <= issuedAt + SKEW_MS;
}
async function requireUser(req, res, next) {
  if (!req.user || !(await sessionValid(req.user))) {
    return res.status(401).json({ error: "Login karein.", code: "login_required" });
  }
  next();
}
const maybeRequireUser = (req, res, next) => (AUTH_REQUIRED ? requireUser(req, res, next) : next());
const userKey = (req) => req.user?.sub || `ip:${req.ip}`;

app.use(express.json({ limit: "25mb" }));
app.use(express.static(path.join(__dirname, "public"), { setHeaders: (res, p) => {
  res.set("Cache-Control", p.endsWith(".svg") ? "public, max-age=86400" : "no-cache");
} }));
app.use("/api", auth);

const fail = (res, err, fallback = "Kuch gadbad hui. Dobara try karein.") => {
  const status = err?.status && err.status < 600 ? err.status : 500;
  if (status >= 500) log("error", "request failed", { err: String(err?.message || err).slice(0, 400) });
  res.status(status).json({ error: status >= 500 && status !== 503 && !(err instanceof SttError) ? fallback : String(err.message) });
};

// ---------- Config: what this server offers ----------
app.get("/api/config", (_req, res) => res.json({
  google_client_id: GOOGLE_WEB_CLIENT_ID,
  login: { google: !!GOOGLE_WEB_CLIENT_ID, whatsapp: WHATSAPP_ENABLED, dev_otp: OTP_DEV },
  auth_required: AUTH_REQUIRED,
  voice_audio: AUDIO_ENABLED, // send the recording to /api/parse; else use the device's speech-to-text
  accurate_voice: STT_ENABLED,
  sync: SYNC_ENABLED,
  reminders: !!MESSAGING, // payment reminders can go from Munshi's own WhatsApp number
  play_url: process.env.PLAY_STORE_URL || "", app_store_url: process.env.APP_STORE_URL || "",
}));

app.get("/api/health", (_req, res) => res.json({
  ok: true, mock: MOCK, models: MODELS, voice_audio: AUDIO_ENABLED, accurate_voice: STT_ENABLED, sync: SYNC_ENABLED,
  login: { google: !!GOOGLE_WEB_CLIENT_ID, whatsapp: WHATSAPP_ENABLED, dev_otp: OTP_DEV },
}));

// ---------- Login ----------
app.post("/api/auth/google", rateLimit, async (req, res) => {
  try {
    const user = await verifyGoogle(String(req.body?.idToken || ""));
    await recordLogin(user.id, null, refCode(user.id));
    res.json({ token: sessionToken(user), user: { name: user.name, email: user.email } });
  } catch (err) { fail(res, err.status ? err : Object.assign(err, { status: 401 })); }
});
app.post("/api/auth/otp/request", rateLimit, async (req, res) => {
  try { res.json(await requestOtp(req.body?.phone)); } catch (err) { fail(res, err); }
});
app.post("/api/auth/otp/verify", rateLimit, async (req, res) => {
  try {
    const user = verifyOtp(req.body?.phone, req.body?.code, req.body?.challenge);
    const ref = String(req.body?.ref || "").replace(/[^\w-]/g, "").slice(0, 32);
    await recordLogin(user.id, user.phone, refCode(user.id), ref); // the users row exists before the app gets its session
    res.json({ token: sessionToken(user), phone: user.phone, user: { name: "", email: "" } });
  } catch (err) { fail(res, err); }
});

// ---------- AI: entry -> ledger actions ----------
function validateParse(body) {
  const { images = [], text = "", history = [], audio = null } = body || {};
  if (typeof text !== "string" || text.length > 2000) return "Text too long.";
  if (!Array.isArray(images) || images.length > MAX_IMAGES) return `At most ${MAX_IMAGES} photos.`;
  if (!Array.isArray(history) || history.length > 5) return "Conversation too long.";
  for (const p of images) {
    if (typeof p?.data !== "string" || p.data.length > MAX_B64) return "A photo is too large.";
    if (p.mimeType && !/^image\/(jpeg|png|webp|gif)$/.test(p.mimeType)) return "Unsupported photo type.";
  }
  if (audio) {
    if (typeof audio.data !== "string" || audio.data.length > MAX_B64) return "Recording too large (keep it under 30 s).";
    if (audio.mimeType && !/^audio\/[\w.+-]+$/.test(audio.mimeType)) return "Unsupported audio type.";
  }
  if (!images.length && !text.trim() && !audio) return "Send voice, text or photos.";
  return null;
}

app.post("/api/parse", maybeRequireUser, rateLimit, async (req, res) => {
  const t0 = Date.now();
  const bad = validateParse(req.body);
  if (bad) return res.status(400).json({ error: bad });
  try {
    if ((await bumpUsage(userKey(req), "ai", 1)) > DAILY_AI) {
      return res.status(429).json({ error: "Aaj ki AI entries ki seema poori. Kal phir se, ya Diye/Mile buttons use karein.", code: "daily_limit" });
    }
    if (MOCK) {
      await new Promise((r) => setTimeout(r, 400));
      if (req.body.audio && !req.body.text) req.body.text = "Sharma ji ko 20 kilo atta udhaar 1150 kal tak";
      return res.json({ ...mockResult(req.body), latency_ms: Date.now() - t0, model: "mock" });
    }
    const { images = [], text = "", history = [], context = {}, audio = null } = req.body;
    if (audio && !AUDIO_ENABLED) return res.status(400).json({ error: "Voice recording is not supported here; use voice typing.", code: "audio_off" });
    const { parsed, model, usage } = await parseEntry({
      text, images, history, context, audio,
      spoken: req.body.source === "voice",
      lang: typeof req.body.lang === "string" ? req.body.lang : "",
    });
    const latency_ms = Date.now() - t0;
    log("info", "parse", { model, latency_ms, actions: parsed.actions.length, images: images.length, audio: !!audio, follow_up: !!parsed.follow_up,
      in: usage?.input_tokens, out: usage?.output_tokens, cache_read: usage?.cache_read_input_tokens });
    res.json({ ...parsed, latency_ms, model });
  } catch (err) {
    fail(res, err, "Munshi samajh nahi paya. Dobara bolo ya type karo.");
  }
});

// ---------- Accurate voice: audio -> text (Sarvam) ----------
app.post("/api/stt", maybeRequireUser, rateLimit, async (req, res) => {
  if (!STT_ENABLED) return res.status(503).json({ error: "Accurate voice is off.", code: "stt_off" });
  const audio = req.body?.audio;
  if (typeof audio?.data !== "string" || audio.data.length > MAX_B64) return res.status(400).json({ error: "Send audio (max ~6 MB, 30 s)." });
  if (audio.mimeType && !/^audio\/[\w.+-]+$/.test(audio.mimeType)) return res.status(400).json({ error: "Unsupported audio type." });
  const seconds = Math.min(30, Math.max(1, Number(req.body.seconds) || 10));
  try {
    if ((await bumpUsage(userKey(req), "stt", seconds)) > DAILY_STT_SECONDS) {
      return res.status(429).json({ error: "Aaj ki accurate voice ki seema poori. Phone ki voice chalegi.", code: "daily_limit" });
    }
    const keyterms = Array.isArray(req.body.keyterms) ? req.body.keyterms : [];
    const out = await transcribe({ audio, lang: req.body.lang, keyterms });
    res.json(out);
  } catch (err) { fail(res, err instanceof SttError ? err : err); }
});

// ---------- Cloud backup ----------
const requireSync = (_req, res, next) => (SYNC_ENABLED ? next() : res.status(503).json({ error: "Cloud backup is off.", code: "sync_off" }));
app.get("/api/sync", requireUser, requireSync, async (req, res) => {
  try {
    const row = await getLedger(req.user.sub);
    res.json(row ? { data: row.data, rev: row.rev, updated_at: row.updated_at } : { data: null, rev: 0 });
  } catch (err) { fail(res, err); }
});
app.put("/api/sync", requireUser, requireSync, rateLimit, async (req, res) => {
  const data = req.body?.data;
  if (!data || typeof data !== "object" || JSON.stringify(data).length > 5_000_000) return res.status(400).json({ error: "Invalid backup data." });
  try {
    const out = await putLedger(req.user.sub, data, Number(req.body.rev) || 0);
    if (out.ok) return res.json({ rev: out.rev });
    res.status(409).json({ error: "Another device saved first.", code: "conflict", data: out.current?.data ?? null, rev: out.current?.rev ?? 0 });
  } catch (err) { fail(res, err); }
});

// A shop's short public code for /get?ref=… (stored as users.ref_code)
const refCode = (userId) => hmac(`ref:${userId}`).slice(0, 10);

// ---------- Payment reminder from Munshi's WhatsApp number (growth loop: its button brings the customer to /get) ----------
app.post("/api/remind", requireUser, rateLimit, async (req, res) => {
  if (!MESSAGING) return res.status(503).json({ error: "WhatsApp reminders are off.", code: "reminders_off" });
  const b = req.body || {};
  const to = normPhone(b.phone);
  if (!to) return res.status(400).json({ error: "Grahak ka 10 digit mobile number daaliye." });
  const amount = String(b.amount || "").trim();
  if (!b.name || !amount) return res.status(400).json({ error: "Naam aur baaki raashi chahiye." });
  try {
    if ((await bumpUsage(req.user.sub, "wa", 1)) > DAILY_REMINDERS) {
      return res.status(429).json({ error: "Aaj ke WhatsApp reminders ki seema poori. Apne WhatsApp se bhejiye.", code: "daily_limit" });
    }
    // ref: a short code for this shop, so a customer who installs Munshi from the button is credited to it
    const ref = refCode(req.user.sub);
    const m = reminderMessage({ name: b.name, shop: b.shop || "Munshi", amount, due: b.due, lang: String(b.lang || ""), ref });
    const out = await sendTemplate(to, m.template, m.lang, m.body, m.url);
    log("info", "reminder sent", { lang: m.lang, via: MESSAGING });
    if (MESSAGING === "whatsapp") logReminder(req.user.sub, { toHash: hmac(`to:${to}`), template: m.template, lang: m.lang, messageId: out.id });
    res.json({ sent: true, id: out.id, lang: m.lang });
  } catch (err) { fail(res, err); }
});

// Landing for links in reminders: sends phones to the app store (once listed), others to the web app.
app.get("/get", (_req, res) => res.sendFile(path.join(__dirname, "public", "get.html")));

// ---------- Account deletion (Play Store requirement) ----------
app.delete("/api/account", requireUser, async (req, res) => {
  try {
    if (SYNC_ENABLED) await deleteUser(req.user.sub);
    accounts.delete(req.user.sub);
    log("info", "account deleted", { user: req.user.sub.slice(0, 6) + "…" });
    res.json({ deleted: true });
  } catch (err) { fail(res, err); }
});

app.use((err, _req, res, _next) => {
  const status = err.status || 500;
  if (status >= 500) log("error", "unhandled", { err: String(err?.message || err) });
  res.status(status).json({ error: status === 413 ? "Upload too large." : "Bad request." });
});

if (!process.env.VERCEL) {
  const server = app.listen(PORT, () => {
    log("info", `Munshi listening on :${PORT}`, { ai: MOCK ? "mock" : MODELS, accurate_voice: STT_ENABLED, sync: SYNC_ENABLED, auth_required: AUTH_REQUIRED });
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
