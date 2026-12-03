// Messages Munshi sends from its own WhatsApp number (WhatsApp Cloud API), the same way PrismGo does:
// each message names a Meta-approved template and fills its variables in order. See docs/whatsapp-templates.md.
//
// MESSAGING_PROVIDER: "whatsapp" (send), "console" (only log; local development), anything else = off.
// Off by default: until the templates are approved, shops send reminders from their own WhatsApp (wa.me link).
import { log } from "./util.js";

const WA_ID = process.env.WHATSAPP_PHONE_NUMBER_ID, WA_TOKEN = process.env.WHATSAPP_ACCESS_TOKEN;
const PROVIDER = (process.env.MESSAGING_PROVIDER || "").toLowerCase();
export const MESSAGING = PROVIDER === "whatsapp" && WA_ID && WA_TOKEN ? "whatsapp" : PROVIDER === "console" ? "console" : "";

// Payment reminder template, one approved copy per language (same name, different language code).
export const REMINDER_TEMPLATE = process.env.WHATSAPP_REMINDER_TEMPLATE || "munshi_payment_reminder";
const REMINDER_LANGS = (process.env.WHATSAPP_REMINDER_LANGS || "en,hi").split(",").map((s) => s.trim()).filter(Boolean);
// Where the "Get Munshi" button points; the template's URL button is APP_URL/get?ref={{1}}.
export const APP_URL = (process.env.APP_URL || "https://munshi.blackprism.in").replace(/\/$/, "");

/** Meta rejects variables with new lines, tabs or more than 4 spaces in a row, and empty ones. */
export const clean = (s, max = 60) => String(s ?? "").replace(/[\r\n\t]+/g, " ").replace(/ {2,}/g, " ").trim().slice(0, max) || "-";

/** Sends one template message. `body` and `url` are the variables in order; `url` fills the dynamic URL button. */
export async function sendTemplate(to, template, lang, body, url = null) {
  const components = [{ type: "body", parameters: body.map((t) => ({ type: "text", text: clean(t) })) }];
  if (url != null) components.push({ type: "button", sub_type: "url", index: "0", parameters: [{ type: "text", text: clean(url, 40) }] });
  if (MESSAGING === "console") { log("info", "whatsapp (console)", { to: to.slice(0, 5) + "…", template, lang, body, url }); return { id: "console" }; }
  if (MESSAGING !== "whatsapp") throw Object.assign(new Error("WhatsApp messages are off."), { status: 503 });
  const r = await fetch(`https://graph.facebook.com/v21.0/${WA_ID}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${WA_TOKEN}`, "Content-Type": "application/json" },
    body: JSON.stringify({ messaging_product: "whatsapp", to: to.replace("+", ""), type: "template", template: { name: template, language: { code: lang }, components } }),
    signal: AbortSignal.timeout(15000),
  });
  const out = await r.json().catch(() => ({}));
  if (!r.ok) {
    log("error", "whatsapp send failed", { status: r.status, template, lang, err: JSON.stringify(out?.error || out).slice(0, 300) });
    throw Object.assign(new Error("WhatsApp par nahi bhej paye. Apne WhatsApp se bhejiye."), { status: 502 });
  }
  return { id: out?.messages?.[0]?.id || "" };
}

/** The shop's payment reminder to a customer, in the customer's language when that template exists. */
export function reminderMessage({ name, shop, amount, due, lang, ref }) {
  const l = REMINDER_LANGS.includes(lang) ? lang : REMINDER_LANGS.includes("en") ? "en" : REMINDER_LANGS[0];
  const soon = l === "hi" ? "जल्द से जल्द" : "as soon as possible";
  return { template: REMINDER_TEMPLATE, lang: l, body: [name, shop, amount, due || soon], url: ref };
}
