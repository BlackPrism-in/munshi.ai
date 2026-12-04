/* Munshi cloud: server config, Google login, session token, cloud backup (sync), account deletion.
   The khata stays usable offline on the device; when logged in it is backed up to the server after each change
   and restored on a new device. */
(() => {
  "use strict";
  const TOKEN = "munshi.token", USER = "munshi.user", REV = "munshi.rev", CONSENT = "munshi.consent";
  const get = (k) => { try { return localStorage.getItem(k); } catch { return null; } };
  const set = (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch { /* ignore */ } };
  const tr = (s) => (window.I18N ? I18N.tr(s) : s);

  let config = { login: {}, voice_audio: false, sync: false, auth_required: false };
  window.MunshiConfig = config;

  const headers = () => {
    const t = get(TOKEN);
    return { "Content-Type": "application/json", ...(t ? { Authorization: `Bearer ${t}` } : {}) };
  };
  const user = () => { try { return JSON.parse(get(USER) || "null"); } catch { return null; } };

  // ---------- Sync ----------
  function merge(local, remote) {
    if (!remote) return local;
    const deleted = new Set([...(local.deleted || []), ...(remote.deleted || [])]);
    const out = { ...remote, ...local };
    out.deleted = [...deleted].slice(-5000);
    out.shop = local.shop?.name ? local.shop : remote.shop || local.shop;
    out.parties = {};
    for (const src of [remote.parties || {}, local.parties || {}]) {
      for (const [k, p] of Object.entries(src)) {
        const into = out.parties[k] || (out.parties[k] = { ...p, entries: [] });
        if (p.phone) into.phone = p.phone;
        const ids = new Set(into.entries.map((e) => e.id));
        for (const e of p.entries || []) if (!ids.has(e.id) && !deleted.has(e.id)) into.entries.push(e);
      }
    }
    for (const p of Object.values(out.parties)) {
      p.entries = p.entries.filter((e) => !deleted.has(e.id)).sort((a, b) => a.t - b.t);
      p.balance = Math.round(p.entries.reduce((s, e) => s + (e.delta || 0), 0) * 100) / 100;
    }
    // Stock totals are not mergeable entry by entry; the more recently changed copy wins.
    out.items = (remote.updatedAt || 0) > (local.updatedAt || 0) ? remote.items || {} : local.items || {};
    const logIds = new Set();
    out.log = [...(local.log || []), ...(remote.log || [])].filter((l) => !deleted.has(l.id) && !logIds.has(l.id) && logIds.add(l.id))
      .sort((a, b) => b.t - a.t).slice(0, 2000);
    // Bills, cashbook and recycle bin: union by id, the newer copy's version first (e.g. a cancelled bill wins).
    const localNewer = (local.updatedAt || 0) >= (remote.updatedAt || 0);
    const union = (key) => {
      const seen = new Set();
      return [...((localNewer ? local : remote)[key] || []), ...((localNewer ? remote : local)[key] || [])]
        .filter((x) => { const id = String(x.id ?? x.no ?? x.at); return !deleted.has(id) && !seen.has(id) && seen.add(id); });
    };
    out.bills = union("bills").sort((a, b) => b.t - a.t);
    out.cash = union("cash").sort((a, b) => b.t - a.t);
    out.bin = union("bin").slice(0, 200);
    // Invoice numbers must never repeat: keep the highest counter from either side.
    const seq = { ...(remote.shop?.seq || {}) };
    for (const [k, v] of Object.entries(local.shop?.seq || {})) seq[k] = Math.max(seq[k] || 0, v);
    out.shop = { ...out.shop, seq };
    out.bench = local.bench || [];
    out.updatedAt = Math.max(local.updatedAt || 0, remote.updatedAt || 0);
    return out;
  }

  let pushTimer = null, pushing = false, dirty = false;
  function schedulePush() {
    if (!config.sync || !get(TOKEN)) return;
    dirty = true;
    clearTimeout(pushTimer);
    pushTimer = setTimeout(push, 2500);
  }
  async function push() {
    if (pushing || !dirty || !config.sync || !get(TOKEN) || !navigator.onLine) return;
    pushing = true; dirty = false;
    try {
      const data = Munshi.db;
      const r = await fetch("api/sync", { method: "PUT", headers: headers(), body: JSON.stringify({ data, rev: Number(get(REV)) || 0 }) });
      const out = await r.json().catch(() => ({}));
      if (r.ok) { set(REV, String(out.rev)); setSyncState("ok"); }
      else if (r.status === 409) {
        Munshi.replace(merge(Munshi.db, out.data));
        set(REV, String(out.rev));
        dirty = true;
        setTimeout(push, 300);
      } else if (r.status === 401) { logout(true); }
      else { dirty = true; setSyncState("error"); }
    } catch { dirty = true; setSyncState("offline"); }
    finally { pushing = false; }
  }
  async function pull() {
    if (!config.sync || !get(TOKEN)) return;
    try {
      const r = await fetch("api/sync", { headers: headers() });
      if (r.status === 401) return logout(true);
      const out = await r.json();
      if (out.data) Munshi.replace(merge(Munshi.db, out.data));
      set(REV, String(out.rev || 0));
      dirty = true; // upload anything only this device had
      push();
      setSyncState("ok");
    } catch { setSyncState("offline"); }
  }
  window.addEventListener("online", () => { dirty = true; push(); });

  function setSyncState(s) {
    const el = document.getElementById("sync-state");
    if (!el) return;
    el.textContent = { ok: tr("Backup ho gaya ✓"), error: tr("Backup nahi hua — dobara koshish hogi"), offline: tr("Offline — net aate hi backup hoga") }[s] || "";
  }

  // ---------- Login: WhatsApp OTP (same flow as PrismGo) ----------
  let otp = { phone: "", challenge: "" };
  function showLogin(reason) {
    const el = document.getElementById("login");
    if (!el) return;
    el.hidden = false;
    document.getElementById("login-reason").textContent = reason ? tr(reason) : "";
    document.getElementById("consent").checked = !!get(CONSENT); // ticked only if this person agreed before
    const can =config.login?.whatsapp || config.login?.dev_otp;
    document.getElementById("otp-form").hidden = !can;
    document.getElementById("login-unavailable").hidden = !!can;
    step("phone");
  }
  function step(which) {
    document.getElementById("otp-step-phone").hidden = which !== "phone";
    document.getElementById("otp-step-code").hidden = which !== "code";
    document.getElementById("otp-error").textContent = "";
    (which === "phone" ? document.getElementById("otp-phone") : document.getElementById("otp-code")).focus();
  }
  async function sendCode() {
    const err = document.getElementById("otp-error");
    if (!document.getElementById("consent").checked) { err.textContent = tr("Aage badhne ke liye sehmati par tick karein."); return; }
    const phone = document.getElementById("otp-phone").value.replace(/\D/g, "");
    if (phone.length !== 10) { err.textContent = tr("10 digit mobile number daaliye"); return; }
    try {
      const r = await fetch("api/auth/otp/request", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ phone }) });
      const out = await r.json();
      if (!r.ok) throw new Error(out.error);
      otp = { phone: out.phone, challenge: out.challenge };
      document.getElementById("otp-sent-to").textContent = out.phone;
      const dev = document.getElementById("otp-dev");
      dev.hidden = !out.devCode;
      dev.textContent = out.devCode ? `${tr("Test code")}: ${out.devCode}` : "";
      document.getElementById("otp-code").value = "";
      step("code");
    } catch (e) { err.textContent = e.message || tr("Server se connect nahi ho paya."); }
  }
  async function verifyCode() {
    const err = document.getElementById("otp-error");
    const code = document.getElementById("otp-code").value.replace(/\D/g, "");
    if (code.length !== 6) return;
    try {
      const r = await fetch("api/auth/otp/verify", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ phone: otp.phone, code, challenge: otp.challenge }) });
      const out = await r.json();
      if (!r.ok) throw new Error(out.error);
      set(TOKEN, out.token); set(USER, JSON.stringify({ name: "", email: "", phone: out.phone })); set(CONSENT, new Date().toISOString());
      Munshi.update((db) => { db.shop = { ...db.shop, phone: db.shop?.phone || out.phone.replace("+91", "") }; });
      document.getElementById("login").hidden = true;
      renderAccount();
      await pull();
    } catch (e) { err.textContent = e.message; }
  }
  function logout(expired) {
    set(TOKEN, null); set(USER, null); set(REV, null);
    renderAccount();
    if (config.auth_required) showLogin(expired ? "Session khatam. Dobara login karein." : "");
  }
  async function deleteAccount() {
    if (!confirm(tr("Account aur cloud backup hamesha ke liye mit jayega. Is phone ka khata bhi mitega. Pakka?"))) return;
    try {
      const r = await fetch("api/account", { method: "DELETE", headers: headers() });
      if (!r.ok) throw new Error((await r.json().catch(() => ({}))).error || "Failed");
      Munshi.reset();
      logout();
      alert(tr("Account mita diya gaya."));
    } catch (err) { alert(err.message); }
  }
  function renderAccount() {
    const u = user(), box = document.getElementById("account-box");
    if (!box) return;
    document.getElementById("account-name").textContent = u ? (u.name || u.phone || u.email || tr("Logged in")) : tr("Login nahi kiya");
    document.getElementById("account-email").textContent = u?.email || "";
    document.getElementById("btn-login").hidden = !!u;
    document.getElementById("btn-logout").hidden = !u;
    document.getElementById("btn-delete-account").hidden = !u;
  }

  window.MunshiCloud = {
    headers, schedulePush, pull, showLogin, logout,
    loggedIn: () => !!get(TOKEN),
    /** Call after an API 401: asks the user to log in. */
    needLogin: () => showLogin("Login karein, phir dobara koshish karein."),
  };

  document.addEventListener("DOMContentLoaded", () => {});
  fetch("api/config").then((r) => r.json()).then((c) => {
    Object.assign(config, c);
    document.getElementById("btn-login")?.addEventListener("click", () => showLogin());
    document.getElementById("btn-logout")?.addEventListener("click", () => logout());
    document.getElementById("btn-delete-account")?.addEventListener("click", deleteAccount);
    document.getElementById("login-skip")?.addEventListener("click", () => { document.getElementById("login").hidden = true; });
    document.getElementById("otp-form")?.addEventListener("submit", (e) => { e.preventDefault(); document.getElementById("otp-step-code").hidden ? sendCode() : verifyCode(); });
    document.getElementById("otp-code")?.addEventListener("input", (e) => { if (e.target.value.replace(/\D/g, "").length === 6) verifyCode(); });
    document.getElementById("otp-change")?.addEventListener("click", () => step("phone"));
    document.getElementById("otp-resend")?.addEventListener("click", sendCode);
    document.getElementById("login-skip").hidden = !!config.auth_required;
    renderAccount();
    if (get(TOKEN)) pull();
    else if (config.auth_required) {
      // Wait for onboarding to finish before asking to log in.
      const ask = () => (document.querySelector(".onboard") ? setTimeout(ask, 800) : showLogin());
      ask();
    }
  }).catch(() => { /* offline: the khata still works on this device */ });
})();
