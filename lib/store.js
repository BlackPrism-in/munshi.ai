// Cloud backup and usage limits in Supabase (Postgres via its REST API, service-role key, server-side only).
import { log } from "./util.js";

const URL_ = (process.env.SUPABASE_URL || "").replace(/\/$/, "");
const KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || "";
export const SYNC_ENABLED = !!(URL_ && KEY);

async function rest(path, { method = "GET", body, prefer } = {}) {
  const r = await fetch(`${URL_}/rest/v1/${path}`, {
    method,
    headers: {
      apikey: KEY,
      Authorization: `Bearer ${KEY}`,
      "Content-Type": "application/json",
      ...(prefer ? { Prefer: prefer } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(15000),
  });
  const text = await r.text();
  const json = text ? JSON.parse(text) : null;
  if (!r.ok) throw Object.assign(new Error(`Supabase ${r.status}: ${text.slice(0, 200)}`), { status: 502 });
  return json;
}

const enc = encodeURIComponent;

export async function getLedger(userId) {
  const rows = await rest(`ledgers?user_id=eq.${enc(userId)}&select=data,rev,updated_at`);
  return rows?.[0] || null;
}

/**
 * Saves the whole ledger if the client's base revision matches (optimistic concurrency).
 * Returns { ok: true, rev } or { ok: false, current } when another device saved in between.
 */
export async function putLedger(userId, data, baseRev) {
  if (!baseRev) {
    try {
      const rows = await rest("ledgers", { method: "POST", body: { user_id: userId, data, rev: 1 }, prefer: "return=representation" });
      return { ok: true, rev: rows[0].rev };
    } catch (err) {
      if (!/409|23505|duplicate/.test(err.message)) throw err;
      return { ok: false, current: await getLedger(userId) };
    }
  }
  const rows = await rest(`ledgers?user_id=eq.${enc(userId)}&rev=eq.${Number(baseRev)}`, {
    method: "PATCH",
    body: { data, rev: Number(baseRev) + 1, updated_at: new Date().toISOString() },
    prefer: "return=representation",
  });
  if (rows?.length) return { ok: true, rev: rows[0].rev };
  return { ok: false, current: await getLedger(userId) };
}

/** When the login's users row was created (ms), or null if there is none (the account was deleted). */
export async function userCreatedAt(userId) {
  const rows = await rest(`users?id=eq.${enc(userId)}&select=created_at`);
  return rows?.length ? Date.parse(rows[0].created_at) : null;
}

export async function deleteUser(userId) {
  // Everything hangs off users: deleting the row cascades to the ledger (and its khata tables), usage and reminders.
  await rest(`users?id=eq.${enc(userId)}`, { method: "DELETE" });
}

// ---------- Accounts and reminders (see docs/database.md) ----------
/**
 * Records a login; `referredBy` (a shop's ref code from /get?ref=) counts only on the first login.
 * Login fails if this fails: a session is only accepted while its users row exists (server.js, sessionValid).
 */
export async function recordLogin(userId, phone, refCode, referredBy = null) {
  if (!SYNC_ENABLED) return;
  try {
    await rest("rpc/record_login", { method: "POST", body: { p_user: userId, p_phone: phone || null, p_ref_code: refCode, p_referred_by: referredBy || null } });
  } catch (err) {
    log("error", "record login failed", { err: err.message.slice(0, 200) });
    throw Object.assign(new Error("Login abhi nahi ho paya. Thodi der baad try karein."), { status: 503 });
  }
}

// Best effort: never blocks a reminder.

/** Logs a reminder sent from Munshi's WhatsApp number. `toHash` is an HMAC of the customer's number, never the number. */
export async function logReminder(userId, { toHash, template, lang, messageId }) {
  if (!SYNC_ENABLED) return;
  try {
    await rest("reminders", { method: "POST", body: { user_id: userId, to_hash: toHash, template, lang, wa_message_id: messageId || null } });
  } catch (err) { log("warn", "reminder log failed", { err: err.message.slice(0, 200) }); }
}

// ---------- Fair-use limits ----------
const memory = new Map(); // fallback when Supabase is not configured: per-instance, resets daily
setInterval(() => memory.clear(), 864e5).unref();

/** Adds `amount` to today's usage of `kind` and returns the new total. */
export async function bumpUsage(userId, kind, amount) {
  // Logged-out callers ("ip:…", development only) are not users, so their counts stay in memory.
  if (SYNC_ENABLED && !userId.startsWith("ip:")) {
    try {
      const total = await rest("rpc/bump_usage", { method: "POST", body: { p_user: userId, p_kind: kind, p_amount: amount } });
      return Number(total);
    } catch (err) {
      log("warn", "usage counter failed, using memory", { err: err.message.slice(0, 200) });
    }
  }
  const k = `${userId}|${kind}`;
  const v = (memory.get(k) || 0) + amount;
  memory.set(k, v);
  return v;
}
