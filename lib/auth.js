// Sessions (signed tokens) + Google Sign-In (free) + optional WhatsApp OTP (paid per message, off by default).
import crypto from "node:crypto";
import { OAuth2Client } from "google-auth-library";
import { log, IS_PROD } from "./util.js";

const SECRET = process.env.AUTH_SECRET || crypto.randomBytes(32).toString("hex");
if (!process.env.AUTH_SECRET) log("warn", "AUTH_SECRET not set: sessions reset on restart");
if (IS_PROD && !process.env.AUTH_SECRET) log("error", "AUTH_SECRET must be set in production");

// Google OAuth client IDs that may sign users in: the web client (also used by Android as serverClientId)
// and, optionally, others. Comma-separated.
export const GOOGLE_CLIENT_IDS = (process.env.GOOGLE_CLIENT_IDS || "").split(",").map((s) => s.trim()).filter(Boolean);
export const GOOGLE_WEB_CLIENT_ID = GOOGLE_CLIENT_IDS[0] || "";
const google = GOOGLE_CLIENT_IDS.length ? new OAuth2Client() : null;

// WhatsApp OTP: only when Meta credentials are set. Showing the code on screen is for local development only.
const WA_ID = process.env.WHATSAPP_PHONE_NUMBER_ID, WA_TOKEN = process.env.WHATSAPP_ACCESS_TOKEN;
const WA_TEMPLATE = process.env.WHATSAPP_OTP_TEMPLATE || "login_code";
export const OTP_DEV = !IS_PROD && process.env.OTP_DEV !== "0";
export const WHATSAPP_ENABLED = !!(WA_ID && WA_TOKEN);
const OTP_TTL_MS = Number(process.env.OTP_TTL_SECONDS || 300) * 1000;

export const hmac = (s) => crypto.createHmac("sha256", SECRET).update(s).digest("hex");
const b64u = (s) => Buffer.from(s).toString("base64url");
export function sign(payload) {
  const body = b64u(JSON.stringify(payload));
  return `${body}.${hmac(body)}`;
}
export function unsign(tok) {
  const [body, sig] = String(tok || "").split(".");
  if (!body || !sig || sig.length !== 64) return null;
  if (!crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(hmac(body)))) return null;
  try { const p = JSON.parse(Buffer.from(body, "base64url").toString()); return p.exp > Date.now() ? p : null; } catch { return null; }
}
export const SESSION_TTL_MS = 30 * 864e5;
export const sessionToken = (user) => {
  const iat = Date.now();
  return sign({ t: "session", sub: user.id, name: user.name || "", email: user.email || "", iat, exp: iat + SESSION_TTL_MS });
};
export const readSession = (tok) => { const p = unsign(tok); return p?.t === "session" ? p : null; };

/** Verifies a Google ID token from the web or Android app. Returns { id, name, email }. */
export async function verifyGoogle(idToken) {
  if (!google) throw Object.assign(new Error("Google login is not configured"), { status: 503 });
  const ticket = await google.verifyIdToken({ idToken, audience: GOOGLE_CLIENT_IDS });
  const p = ticket.getPayload();
  if (!p?.sub || p.email_verified === false) throw Object.assign(new Error("Google account not verified"), { status: 401 });
  return { id: `g:${p.sub}`, name: p.name || "", email: p.email || "" };
}

// ---------- WhatsApp OTP (stateless: the code hash travels in a signed challenge) ----------
export const normPhone = (p) => { const d = String(p || "").replace(/\D/g, ""); return d.length === 10 ? "+91" + d : d.length === 12 && d.startsWith("91") ? "+" + d : null; };
const issuedAt = new Map();
const tries = new Map();
setInterval(() => { issuedAt.clear(); tries.clear(); }, 600000).unref();

// Caps that don't trust the caller's IP (a forged X-Forwarded-For gets past per-IP limits). Every code is a paid
// WhatsApp message and Meta's daily tier is limited, so these bound the cost of abuse. Per server instance, in memory.
const OTP_HOURLY_CAP = Number(process.env.OTP_HOURLY_CAP || 60);
const OTP_DAILY_CAP = Number(process.env.OTP_DAILY_CAP || 200);
const OTP_PHONE_DAILY_CAP = Number(process.env.OTP_PHONE_DAILY_CAP || 8);
let sentHour = [], sentDay = [];
const phoneDay = new Map();
setInterval(() => phoneDay.clear(), 864e5).unref();
const busy = (msg) => Object.assign(new Error(msg), { status: 429 });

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
    signal: AbortSignal.timeout(15000),
  });
  if (!r.ok) throw new Error(`WhatsApp send failed: ${r.status} ${(await r.text()).slice(0, 200)}`);
}

export async function requestOtp(rawPhone) {
  if (!WHATSAPP_ENABLED && !OTP_DEV) throw Object.assign(new Error("WhatsApp login abhi chalu nahi hai. Thodi der baad try karein."), { status: 503 });
  const phone = normPhone(rawPhone);
  if (!phone) throw Object.assign(new Error("10 digit mobile number daaliye."), { status: 400 });
  const now = Date.now();
  const issued = (issuedAt.get(phone) || []).filter((t) => now - t < 600000);
  if (issued.length >= 3) throw busy("Bahut zyada code maange. Thodi der baad try karein.");
  if ((phoneDay.get(phone) || 0) >= OTP_PHONE_DAILY_CAP) throw busy("Aaj ke liye bahut code maange. Kal try karein.");
  sentHour = sentHour.filter((t) => now - t < 36e5);
  sentDay = sentDay.filter((t) => now - t < 864e5);
  if (sentHour.length >= OTP_HOURLY_CAP || sentDay.length >= OTP_DAILY_CAP) {
    log("warn", "otp cap reached", { hour: sentHour.length, day: sentDay.length });
    throw busy("Abhi login code nahi bhej pa rahe. Thodi der baad try karein.");
  }
  issuedAt.set(phone, [...issued, now]);
  phoneDay.set(phone, (phoneDay.get(phone) || 0) + 1);
  sentHour.push(now); sentDay.push(now);
  const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, "0");
  const challenge = sign({ t: "otp", p: phone, h: hmac(phone + ":" + code), exp: now + OTP_TTL_MS });
  if (WHATSAPP_ENABLED) {
    await sendWhatsAppCode(phone, code);
    return { sent: "whatsapp", phone, challenge };
  }
  log("info", "otp (dev)", { phone: phone.slice(0, 5) + "*****" });
  return { sent: "dev", phone, challenge, devCode: code };
}

export function verifyOtp(rawPhone, rawCode, challenge) {
  const phone = normPhone(rawPhone);
  const code = String(rawCode || "").replace(/\D/g, "");
  const ch = String(challenge || "");
  const o = unsign(ch);
  const n = tries.get(ch) || 0;
  if (!phone || !o || o.t !== "otp" || o.p !== phone || n >= 5) throw Object.assign(new Error("Code expire ho gaya. Naya code maangiye."), { status: 401 });
  const ok = code.length === 6 && crypto.timingSafeEqual(Buffer.from(o.h), Buffer.from(hmac(phone + ":" + code)));
  if (!ok) { tries.set(ch, n + 1); throw Object.assign(new Error(`Galat code. ${4 - n} try bache.`), { status: 401 }); }
  tries.set(ch, 5);
  return { id: `p:${phone}`, name: "", email: "", phone };
}
