// AI step: voice / text / photos -> structured ledger actions with a follow-up question when something is missing.
// Provider: Gemini (default, free tier; hears audio directly) or Claude (optional, text and photos only).
import Anthropic from "@anthropic-ai/sdk";
import { log } from "./util.js";
import { GEMINI_ENABLED, GEMINI_MODELS, geminiParse } from "./gemini.js";

const TEXT_MODEL = process.env.ANTHROPIC_TEXT_MODEL || "claude-haiku-5-5";
const PHOTO_MODEL = process.env.ANTHROPIC_PHOTO_MODEL || "claude-opus-5-5";
const EFFORT = process.env.ANTHROPIC_EFFORT || "low"; // short bookkeeping entries need speed, not long reasoning
// Server-side refusal fallback exists for Opus/Sonnet/Fable, not Haiku.
const FALLBACK_MODELS = new Set(["claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-5", "claude-fable-5-2", "claude-fable-5-1"]);

const CLAUDE_ENABLED = !!process.env.ANTHROPIC_API_KEY;
export const PROVIDER = process.env.MOCK === "1" ? "mock"
  : (process.env.AI_PROVIDER || (GEMINI_ENABLED ? "gemini" : CLAUDE_ENABLED ? "anthropic" : "mock"));
export const AI_ENABLED = PROVIDER !== "mock";
export const AUDIO_ENABLED = PROVIDER === "gemini"; // Gemini understands recorded voice directly
const claude = PROVIDER === "anthropic" ? new Anthropic({ timeout: Number(process.env.AI_TIMEOUT_MS || 30000), maxRetries: 1 }) : null;
export const MODELS = PROVIDER === "gemini" ? { provider: "gemini", chain: GEMINI_MODELS }
  : PROVIDER === "anthropic" ? { provider: "anthropic", text: TEXT_MODEL, photo: PHOTO_MODEL } : null;

export const ACTION_TYPES = ["add_credit", "record_payment", "make_payment", "add_purchase", "update_stock", "import_khata", "query_balance", "add_order"];

const schema = {
  type: "object",
  additionalProperties: false,
  required: ["transcript", "readback", "answer", "follow_up", "actions"],
  properties: {
    transcript: { type: "string" },
    readback: { type: "string" },
    answer: { type: "string" },
    follow_up: { type: "string" },
    actions: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["type", "party", "item", "qty", "unit", "amount", "due_date", "note", "confidence", "needs_review", "rate", "gstin", "invoice_no", "taxable", "tax"],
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
          rate: { type: "number" },
          gstin: { type: "string" },
          invoice_no: { type: "string" },
          taxable: { type: "number" },
          tax: { type: "number" },
        },
      },
    },
  },
};

const LANG_NAMES = { en: "English", hi: "Hindi in Devanagari script", bn: "Bengali in Bengali script", ne: "Nepali in Devanagari script", mr: "Marathi in Devanagari script" };

// Stable part of the system prompt: identical on every request, so it can be cached.
const STABLE_PROMPT = `You are Munshi, a careful bookkeeper for a small Indian shop or distributor.
The shopkeeper speaks Hindi, Hinglish, Bangla-mix, Marathi-mix, Nepali-mix or English, often with background noise, and may correct themselves mid-sentence ("nahi nahi, 15 kilo"): always use the corrected value.
Turn the input (voice transcript, photos, text) into ledger actions.
Fields: party = customer/supplier name as commonly written ("Sharma ji"), reusing an existing name from the shop's list when it clearly matches; item = simple name ("atta", "Parle-G"), reusing an existing stock item name when it clearly matches ("tel" -> "sarson tel" if that is the only oil in stock); qty = quantity (update_stock: positive = received, negative = sold/used); unit = kg, litre, packet, piece, bag…; amount = rupees, exactly as spoken or printed, 0 if unknown; due_date = YYYY-MM-DD if a due date is said (kal = tomorrow), else ""; note = short note or ""; confidence = 0 to 1; needs_review = true when anything is ambiguous or unreadable; transcript = the input as heard ("" for photos only); answer = only for query_balance, else "".
Voice input arrives as speech-to-text and can contain recognition mistakes (wrong spellings of names or numbers in words): use the most likely meaning and set needs_review when unsure.
Rules:
- add_credit with item + qty already reduces stock: NEVER add a separate update_stock for the same goods. Use update_stock only for stock movement with no customer (received, sold for cash, damaged).
- Several items with ONE total amount = one add_credit per item, but the total goes on the FIRST item only; the other items get amount 0. Never repeat the same amount on several actions.
- udhaar / baaki / credit diya / le gaya = add_credit. Paise diye / jama / payment aaya / UPI kiya (by customer) = record_payment.
- A supplier bill photo = add_purchase per bill (amount = bill total) plus item lines as update_stock with positive qty, party = supplier name. On the add_purchase also copy, exactly as printed: gstin = the supplier's 15-character GSTIN, invoice_no = the bill/invoice number, taxable = value before GST, tax = total GST charged (CGST+SGST, or IGST). Unknown or not printed: "" or 0. On every other action: rate 0, gstin "", invoice_no "", taxable 0, tax 0 (except rate on add_order).
- An order to deliver or pack later ("Verma ji ka order: 10 kilo cheeni, 5 tel", "bhej dena", "pack kar do", a salesman reporting a customer's order) = add_order, one per item: party = the customer, item, qty, unit, rate = price per unit if said else 0, amount = qty × rate or 0. An order does not change balances or stock until it is billed.
- If the shopkeeper says they paid part of a bill, also add make_payment for that part.
- A photographed paper khata / ledger page = one import_khata per customer line with their outstanding balance as amount. Unreadable lines: needs_review=true.
- If no quantity or unit is said, use qty 0 and empty unit (don't guess 1). If no customer is named (cash sale, stock arrived), leave party empty.
- Never invent amounts, names or quantities.
- Keep numbers exactly as spoken or printed. "dedh sau" = 150, "dhai hazaar" = 2500, "sava" = 1.25x.
- A question like "Sharma ji ka kitna baaki hai?" = query_balance; answer it from the shop's balances.
- Business questions ("is hafte kitna wasool hua?", "aaj kitni bikri hui?", "sabse zyada baaki kiska hai?", "is mahine kharcha kitna?") = one query_balance with party "" and answer from the shop's figures below, with rupee amounts as digits. If the figures don't cover it, say so briefly.
- follow_up: when something ESSENTIAL is missing or ambiguous (no amount for a credit or payment, no customer name for udhaar, two customers could match, an item you cannot tell apart), write ONE short, polite question to ask the shopkeeper by voice, e.g. "Kitne rupaye ka?" or "Kaun se Sharma ji — Ramesh Sharma ya Suresh Sharma?". Still return the best-guess actions with needs_review=true. When nothing essential is missing, follow_up = "".
- If the conversation shows earlier turns (what was said before and what you asked), combine everything into ONE complete entry; the latest answer wins.
- readback: one short sentence ending with a confirmation question. The answer and follow_up fields use the same language as the readback.
- Keep party and item names as the shopkeeper said them; numbers stay as digits.`;

function dynamicPrompt(ctx, lang) {
  const today = new Date().toISOString().slice(0, 10);
  const langLine = LANG_NAMES[lang]
    ? `Write readback, answer and follow_up in ${LANG_NAMES[lang]} (the shopkeeper's chosen app language), whatever language they spoke in.`
    : `Write readback, answer and follow_up in the language mix the shopkeeper used, ending like "sahi hai?".`;
  return `Today is ${today}.
${langLine}
${ctx?.current_party ? `The shopkeeper is on the ledger page of "${String(ctx.current_party).slice(0, 60)}": if no name is said, the entry is for this party.\n` : ""}The shop's customers/suppliers with balances (positive = they owe us, negative = we owe them):
${JSON.stringify(ctx?.parties || []).slice(0, 4000)}
The shop's stock items: ${JSON.stringify(ctx?.items || []).slice(0, 2000)}
${ctx?.stats ? `The shop's figures (rupees; today/this week from Monday/this month/last month): ${JSON.stringify(ctx.stats).slice(0, 3000)}` : ""}`;
}

function userText({ text, spoken, images, history }) {
  const turns = (Array.isArray(history) ? history : []).slice(-3)
    .map((h) => `Shopkeeper said: ${String(h.said || "").slice(0, 500)}\nYou asked: ${String(h.asked || "").slice(0, 300)}`).join("\n");
  const now = text.trim()
    ? `${turns ? "Shopkeeper now answers" : spoken ? "Spoken input (speech-to-text)" : "Typed input"}: ${text}`
    : "Process these photo(s).";
  return `${turns ? `Earlier in this same entry:\n${turns}\n\n` : ""}${now}${images.length && text.trim() ? "\nUse it together with the photo(s)." : ""}`;
}

/** Returns { parsed, model, usage }. audio: { mimeType, data } (Gemini only). */
export async function parseEntry({ text = "", images = [], audio = null, spoken = false, history = [], context = {}, lang = "" }) {
  if (PROVIDER === "gemini") {
    const parts = [];
    if (audio?.data) parts.push({ inlineData: { mimeType: audio.mimeType || "audio/wav", data: audio.data } });
    for (const img of images) parts.push({ inlineData: { mimeType: img.mimeType || "image/jpeg", data: img.data } });
    const said = audio?.data && !text.trim() ? "(see the voice recording)" : text;
    parts.push({ text: userText({ text: audio?.data && !text.trim() ? said : text, spoken: spoken || !!audio, images, history }) +
      (audio?.data ? "\nThe shopkeeper's voice recording is attached: transcribe it into transcript, then build the entry." : "") });
    const { parsed, model } = await geminiParse({ system: `${STABLE_PROMPT}\n\n${dynamicPrompt(context, lang)}`, parts, actionTypes: ACTION_TYPES });
    for (const a of parsed.actions || []) {
      a.item ??= ""; a.qty ??= 0; a.unit ??= ""; a.due_date ??= ""; a.note ??= "";
      a.rate ??= 0; a.gstin ??= ""; a.invoice_no ??= ""; a.taxable ??= 0; a.tax ??= 0;
    }
    parsed.answer ??= "";
    cleanActions(parsed);
    return { parsed, model, usage: null };
  }
  if (audio?.data) throw Object.assign(new Error("This AI can't hear audio; use the phone's voice typing."), { status: 400 });
  const model = images.length ? PHOTO_MODEL : TEXT_MODEL;
  const content = images.map((img) => ({ type: "image", source: { type: "base64", media_type: img.mimeType || "image/jpeg", data: img.data } }));
  content.push({ type: "text", text: userText({ text, spoken, images, history }) });
  const request = {
    model,
    max_tokens: 8000,
    system: [
      { type: "text", text: STABLE_PROMPT, cache_control: { type: "ephemeral" } },
      { type: "text", text: dynamicPrompt(context, lang) },
    ],
    output_config: { effort: EFFORT, format: { type: "json_schema", schema } },
    messages: [{ role: "user", content }],
  };
  let msg;
  if (FALLBACK_MODELS.has(model)) {
    try {
      // Server-side refusal fallback (beta): a declined request is re-run on a fallback model in the same call.
      msg = await claude.beta.messages.create({ ...request, betas: ["server-side-fallback-2026-07-01"], fallbacks: "default" });
    } catch (err) {
      if (!(err instanceof Anthropic.BadRequestError)) throw err;
      log("warn", "claude beta request rejected, retrying without fallbacks", { err: String(err.message).slice(0, 200) });
      msg = await claude.messages.create(request);
    }
  } else {
    msg = await claude.messages.create(request);
  }
  if (msg.stop_reason === "refusal") throw new Error(`Claude declined (${msg.stop_details?.category ?? "unknown"})`);
  if (msg.stop_reason === "max_tokens") throw new Error("Claude response cut off");
  const block = msg.content.find((b) => b.type === "text");
  if (!block) throw new Error("Claude returned no text");
  const parsed = JSON.parse(block.text);
  cleanActions(parsed);
  return { parsed, model: msg.model, usage: msg.usage };
}

// Guards against double-booking that the model occasionally produces.
export function cleanActions(parsed) {
  if (!Array.isArray(parsed.actions)) parsed.actions = [];
  const credited = new Set(parsed.actions.filter((a) => a.type === "add_credit" && a.item)
    .map((a) => `${(a.party || "").toLowerCase()}|${a.item.toLowerCase()}`));
  parsed.actions = parsed.actions.filter((a) => !(a.type === "update_stock" && (a.qty || 0) < 0 &&
    credited.has(`${(a.party || "").toLowerCase()}|${(a.item || "").toLowerCase()}`)));
  const seen = new Set();
  for (const a of parsed.actions) {
    if (a.type !== "add_credit" || !a.amount) continue;
    const k = `${(a.party || "").toLowerCase()}|${a.amount}`;
    if (seen.has(k)) { a.amount = 0; a.note = [a.note, "amount counted on first item"].filter(Boolean).join("; "); } else seen.add(k);
  }
  parsed.follow_up = typeof parsed.follow_up === "string" ? parsed.follow_up : "";
  return parsed;
}

export function mockResult(body) {
  const tomorrow = new Date(Date.now() + 864e5).toISOString().slice(0, 10);
  if ((body.images || []).length) {
    return {
      transcript: "", readback: "Gupta Traders ka bill: total 4,860 rupaye. Sahi hai?", answer: "", follow_up: "",
      actions: [
        { type: "add_purchase", party: "Gupta Traders", item: "", qty: 0, unit: "", amount: 4860, due_date: "", note: "Bill #2231", confidence: 0.93, needs_review: false, gstin: "09AAACG1234F1Z5", invoice_no: "2231", taxable: 4628.57, tax: 231.43, rate: 0 },
        { type: "update_stock", party: "Gupta Traders", item: "atta", qty: 50, unit: "kg", amount: 0, due_date: "", note: "", confidence: 0.95, needs_review: false },
      ],
    };
  }
  const t = String(body.text || "");
  if (/wasool|kitna|kitni|kharcha|bikri/i.test(t) && /\?|hua|hui/i.test(t) && body.context?.stats) {
    const s = body.context.stats;
    return { transcript: t, readback: "", follow_up: "", actions: [{ type: "query_balance", party: "", item: "", qty: 0, unit: "", amount: 0, due_date: "", note: "", confidence: 0.9, needs_review: false }],
      answer: `Is hafte ${Math.round(s.week?.received || 0)} rupaye wasool hue, aur ${Math.round(s.week?.credit || 0)} ka udhaar gaya.` };
  }
  if (/order/i.test(t)) {
    return { transcript: t, readback: "Verma ji ka order: 10 kilo cheeni, 5 litre tel. Sahi hai?", answer: "", follow_up: "",
      actions: [
        { type: "add_order", party: "Verma ji", item: "cheeni", qty: 10, unit: "kg", rate: 44, amount: 440, due_date: "", note: "", confidence: 0.9, needs_review: false },
        { type: "add_order", party: "Verma ji", item: "sarson tel", qty: 5, unit: "litre", rate: 0, amount: 0, due_date: "", note: "", confidence: 0.85, needs_review: false },
      ] };
  }
  const missingAmount = !/\d/.test(body.text || "") && !(body.history || []).length;
  return {
    transcript: body.text || "", readback: missingAmount ? "Sharma ji ko atta udhaar — kitne rupaye?" : "Sharma ji, 20 kilo atta, 1,150 udhaar, kal tak. Sahi hai?",
    answer: "", follow_up: missingAmount ? "Kitne rupaye ka?" : "",
    actions: [{ type: "add_credit", party: "Sharma ji", item: "atta", qty: 20, unit: "kg", amount: missingAmount ? 0 : 1150, due_date: tomorrow, note: "", confidence: missingAmount ? 0.4 : 0.96, needs_review: missingAmount }],
  };
}
