/* Munshi PWA: voice + photo + text -> confirmed ledger entries.
   Ledger is local-first (on the device). The server only runs the AI step.
   Every entry stores the exact balance and stock change it made, so deleting it reverses it exactly. */
(() => {
  "use strict";
  const $ = (s) => document.querySelector(s);
  const $$ = (s) => [...document.querySelectorAll(s)];
  const STORE_KEY = "munshi.v2";
  const DAY = 864e5;
  const fmt = (n) => "₹" + Math.round(Math.abs(Number(n) || 0)).toLocaleString("en-IN");
  const keyOf = (name) => String(name || "").trim().toLowerCase().replace(/\s+/g, " ");
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
  const todayISO = () => new Date(Date.now() - new Date().getTimezoneOffset() * 6e4).toISOString().slice(0, 10);
  const dateStr = (t) => new Date(t).toLocaleDateString("en-IN", { day: "2-digit", month: "short" });
  const fmtDue = (d) => d ? new Date(d + "T12:00:00").toLocaleDateString("en-IN", { day: "numeric", month: "short" }) : "";
  const startOfDay = (t = Date.now()) => { const d = new Date(t); d.setHours(0, 0, 0, 0); return d.getTime(); };

  // ---------- Store ----------
  const blank = () => ({ v: 2, shop: { name: "", owner: "", phone: "" }, parties: {}, items: {}, log: [], bench: [] });
  let db = load();
  function load() {
    try { return { ...blank(), ...JSON.parse(localStorage.getItem(STORE_KEY) || "{}") }; }
    catch { return blank(); }
  }
  function save() {
    db.updatedAt = Date.now();
    try { localStorage.setItem(STORE_KEY, JSON.stringify(db)); }
    catch { toast("Phone storage full — export your khata."); }
    window.MunshiCloud?.schedulePush();
  }

  const LABEL = {
    add_credit: "Udhaar diya", record_payment: "Payment mila", make_payment: "Supplier ko diya",
    add_purchase: "Maal liya", update_stock: "Stock", import_khata: "Purana baaki", query_balance: "Sawaal", add_order: "Order",
    gave: "Diye", got: "Mile",
  };
  const SUPPLIER_TYPES = new Set(["add_purchase", "make_payment"]);

  function party(name, kind = "customer") {
    const k = keyOf(name);
    if (!k) return null;
    if (!db.parties[k]) db.parties[k] = { name: String(name).trim(), phone: "", kind, balance: 0, entries: [], created: Date.now() };
    return db.parties[k];
  }
  function recompute(p) { p.balance = Math.round(p.entries.reduce((s, e) => s + (e.delta || 0), 0) * 100) / 100; }
  function stockMove(item, unit, delta) {
    const k = keyOf(item);
    if (!k || !delta) return null;
    const it = db.items[k] || (db.items[k] = { name: String(item).trim(), unit: unit || "", qty: 0 });
    if (unit && !it.unit) it.unit = unit;
    it.qty = Math.round((it.qty + delta) * 1000) / 1000;
    return { key: k, delta };
  }

  // Apply one action. Returns the entry written (or null).
  function apply(a, source) {
    const amt = Math.abs(Number(a.amount) || 0);
    const qty = Number(a.qty) || 0;
    let delta = 0, stock = null;
    switch (a.type) {
      case "add_credit": delta = amt; if (a.item && qty) stock = stockMove(a.item, a.unit, -Math.abs(qty)); break;
      case "record_payment": delta = -amt; break;
      case "make_payment": delta = amt; break;
      case "add_purchase": delta = -amt; break;
      case "import_khata": delta = Number(a.amount) || 0; break;
      case "update_stock": stock = stockMove(a.item, a.unit, qty); break;
      case "gave": delta = amt; break;   // manual "You gave"
      case "got": delta = -amt; break;   // manual "You got"
      default: return null;
    }
    const t = a.t || Date.now();
    const entry = { id: uid(), t, type: a.type, amount: amt, delta, item: a.item || "", qty, unit: a.unit || "", due: a.due_date || "", note: a.note || "", source, stock };
    if (a.type === "add_purchase" && (a.gstin || a.tax || a.invoice_no)) {
      // Kept for the purchase-GST (input tax credit) register.
      Object.assign(entry, { gstin: String(a.gstin || "").toUpperCase(), invoice_no: a.invoice_no || "", taxable: Number(a.taxable) || 0, tax: Number(a.tax) || 0 });
    }
    const p = a.party ? party(a.party, SUPPLIER_TYPES.has(a.type) ? "supplier" : "customer") : null;
    if (p) { p.entries.push(entry); recompute(p); entry.party = p.name; }
    db.log.unshift({ ...entry, party: p?.name || "" });
    db.log = db.log.slice(0, 2000);
    return entry;
  }

  function deleteEntry(pk, id) {
    const p = db.parties[pk];
    const e = p?.entries.find((x) => x.id === id);
    if (!e) return;
    if (e.stock && db.items[e.stock.key]) db.items[e.stock.key].qty = Math.round((db.items[e.stock.key].qty - e.stock.delta) * 1000) / 1000;
    p.entries = p.entries.filter((x) => x.id !== id);
    db.log = db.log.filter((x) => x.id !== id);
    db.bin = [{ pk, party: p.name, entry: e, at: Date.now() }, ...(db.bin || [])].slice(0, 200);
    db.deleted = [...(db.deleted || []), id].slice(-5000); // so the deletion also reaches the cloud backup
    recompute(p); save(); render();
  }

  // ---------- Derived ----------
  const dueOf = (p) => p.balance > 0 ? p.entries.filter((e) => e.due && e.delta > 0).map((e) => e.due).sort().at(-1) || "" : "";
  const isOverdue = (p) => { const d = dueOf(p); return !!d && d < todayISO() && p.balance > 0; };
  function balanceWords(p) {
    if (p.kind === "supplier") return p.balance < 0 ? ["dene hain", "pay"] : p.balance > 0 ? ["advance diya", "recv"] : ["hisaab saaf", ""];
    return p.balance > 0 ? ["lene hain", "recv"] : p.balance < 0 ? ["advance mila", "pay"] : ["hisaab saaf", ""];
  }
  // Every reminder and statement ends with this line: the customer sees how the shop keeps its khata (ref=wa counts the visits)
  const SHARE_URL = "https://munshi.blackprism.in/get?ref=wa";
  const sentWith = (L) => I18N.tr("sent_with_munshi", L).replace("{url}", SHARE_URL);
  function waText(p) {
    const L = p.lang || undefined; // the customer's own language, if set on their page
    const shop = db.shop.name || I18N.tr("Munshi", L);
    const d = dueOf(p);
    return I18N.tr("reminder_msg", L).replace("{name}", p.name).replace("{shop}", shop).replace("{amount}", fmt(p.balance))
      .replace("{due}", d ? ` (${I18N.tr("due", L)} ${fmtDue(d)})` : "")
      .replace(new RegExp(`(${p.name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")})\\s+(ji|जी)(?=[\\s,।.!]|$)`, "i"), (m, n) => (/(\bji|जी)$/i.test(n) ? n : m))
      + (db.shop.phone ? " — " + db.shop.phone : "")
      + (db.shop.upi && window.MunshiBiz ? `\n${I18N.tr("UPI se pay karein", L)}: ${MunshiBiz.upiLink(p.balance, db.shop.name)}` : "")
      + `\n\n${sentWith(L)}`;
  }
  function waLink(p, text) {
    const num = String(p.phone || "").replace(/\D/g, "");
    const to = num.length === 10 ? "91" + num : num;
    return `https://wa.me/${to}?text=${encodeURIComponent(text)}`;
  }

  // ---------- Render ----------
  let kind = "customer";
  let openParty = null;

  function render() {
    let recv = 0, pay = 0;
    for (const p of Object.values(db.parties)) { if (p.balance > 0) recv += p.balance; else pay -= p.balance; }
    $("#tot-recv").textContent = fmt(recv);
    $("#tot-pay").textContent = fmt(pay);
    $("#shop-title").textContent = db.shop.name || "Munshi";
    $("#shop-sub").textContent = I18N.tr("Aapki awaaz, aapka hisaab");
    const scName = db.shop.name || "Munshi";
    $("#sc-initial").textContent = scName.slice(0, 1).toUpperCase();
    $("#sc-name").textContent = scName;
    // Owner is user data (left untranslated); with no owner, invite the user to fill in the shop details
    $("#sc-owner").toggleAttribute("data-no-i18n", !!db.shop.owner);
    $("#sc-owner").textContent = db.shop.owner || I18N.tr("Dukaan ki jaankari");

    const all = Object.entries(db.parties);
    $("#n-customer").textContent = all.filter(([, p]) => p.kind !== "supplier").length;
    $("#n-supplier").textContent = all.filter(([, p]) => p.kind === "supplier").length;
    $("#btn-add-party").textContent = kind === "supplier" ? "+ Naya supplier jodo" : "+ Naya grahak jodo";

    const q = keyOf($("#search").value), f = $("#filter").value;
    const parties = all
      .filter(([, p]) => (p.kind === "supplier") === (kind === "supplier"))
      .filter(([k]) => !q || k.includes(q))
      .filter(([, p]) => f === "all" || (f === "get" ? p.balance > 0 : f === "give" ? p.balance < 0 : f === "settled" ? Math.abs(p.balance) < 0.01 : f === "due" ? Math.abs(p.balance) > 0 : isOverdue(p)))
      .sort(({ 1: a }, { 1: b }) => {
        const last = (p) => p.entries.at(-1)?.t || p.created;
        switch ($("#sort")?.value) {
          case "high": return Math.abs(b.balance) - Math.abs(a.balance);
          case "low": return Math.abs(a.balance) - Math.abs(b.balance);
          case "name": return a.name.localeCompare(b.name);
          case "oldest": return last(a) - last(b);
          default: return last(b) - last(a);
        }
      });
    $("#party-list").innerHTML = parties.map(([k, p]) => {
      const [what, cls] = balanceWords(p);
      const last = p.entries.at(-1);
      const od = isOverdue(p);
      return `<li class="party-row" data-k="${esc(k)}" tabindex="0">
        <span class="avatar">${esc(p.name.slice(0, 1).toUpperCase())}</span>
        <div class="grow"><div class="party-name">${esc(p.name)}</div>
          <div class="party-sub">${last ? esc(LABEL[last.type] || last.type) + " · " + dateStr(last.t) : "Nayi entry nahi"}${od ? ' · <span class="chip warn">due nikal gaya</span>' : dueOf(p) ? " · due " + esc(fmtDue(dueOf(p))) : ""}</div></div>
        <div class="amt ${cls}">${fmt(p.balance)}<div class="party-sub">${what}</div></div>
      </li>`;
    }).join("");
    $("#empty-khata").hidden = all.length > 0;

    const items = Object.entries(db.items).sort((a, b) => a[1].name.localeCompare(b[1].name));
    $("#stock-list").innerHTML = items.map(([k, i]) => {
      const low = i.qty <= (i.lowAt ?? 5);
      const meta = [i.price != null ? `₹${i.price}/${i.unit || "pc"}` : "", i.gstRate != null ? `GST ${i.gstRate}%` : "", i.hsn ? `HSN ${i.hsn}` : ""].filter(Boolean).join(" · ");
      return `<li class="party-row" data-item="${esc(k)}"><span class="avatar">${esc(i.name.slice(0, 1).toUpperCase())}</span><div class="grow"><div class="party-name">${esc(i.name)}</div><div class="party-sub">${esc(meta) || esc(I18N.tr("Price aur GST jodne ke liye dabayein"))}</div></div>
       <span class="amt ${low ? "recv" : ""}">${esc(i.qty)} ${esc(i.unit)}${low ? '<div class="party-sub">kam hai</div>' : ""}</span></li>`;
    }).join("");
    $("#empty-stock").hidden = items.length > 0;

    $("#log-list").innerHTML = db.log.slice(0, 100).map((l) =>
      `<li><b>${esc(LABEL[l.type] || l.type)}</b> · ${esc(l.party || "")} ${l.amount ? fmt(l.amount) : ""} ${l.item ? "· " + esc(l.item) + " " + esc(l.qty || "") + " " + esc(l.unit || "") : ""}
       <div class="party-sub">${new Date(l.t).toLocaleString("en-IN")} · via ${esc(l.source)}</div></li>`).join("") || '<li class="muted">Abhi koi entry nahi.</li>';

    $("#s-name").value = db.shop.name || ""; $("#s-owner").value = db.shop.owner || ""; $("#s-phone").value = db.shop.phone || ""; $("#s-upi").value = db.shop.upi || "";
    renderReports();
    renderDashboard();
    renderBench();
    if (openParty) renderParty();
    document.dispatchEvent(new CustomEvent("munshi:render"));
  }

  function renderDashboard() {
    const entries = Object.values(db.parties).flatMap((p) => p.entries.map((e) => ({ ...e, kind: p.kind, party: p.name })));
    const cust = entries.filter((e) => e.kind !== "supplier");
    const sum = (arr) => arr.reduce((s, e) => s + e.amount, 0);
    let recv = 0, pay = 0;
    for (const p of Object.values(db.parties)) { if (p.balance > 0) recv += p.balance; else pay -= p.balance; }
    $("#d-recv").textContent = fmt(recv);
    $("#d-pay").textContent = fmt(pay);
    // Get-vs-give bar: the red share is what customers owe, the green rest is what the shop owes
    const ratio = $("#d-ratio"), total = recv + pay;
    ratio.classList.toggle("is-empty", !total); // not "empty": that class is the empty-state message style
    $("#d-ratio-get").style.width = total ? (recv / total) * 100 + "%" : "0";
    ratio.setAttribute("aria-label", `${I18N.tr("Aapko milenge")} ${fmt(recv)}, ${I18N.tr("Aapko dene hain")} ${fmt(pay)}`);
    const t0 = startOfDay(), m0 = new Date(new Date().getFullYear(), new Date().getMonth(), 1).getTime();
    const overdue = Object.values(db.parties).filter(isOverdue);
    const kp = [
      ["Aaj udhaar diya", fmt(sum(cust.filter((e) => e.t >= t0 && e.delta > 0 && e.type !== "import_khata"))), "recv"],
      ["Aaj paise mile", fmt(sum(cust.filter((e) => e.t >= t0 && e.delta < 0))), "pay"],
      ["Is mahine mile", fmt(sum(cust.filter((e) => e.t >= m0 && e.delta < 0))), "pay"],
      ["Overdue grahak", String(overdue.length), overdue.length ? "recv" : ""],
    ];
    $("#d-kpis").innerHTML = kp.map(([l, v, c]) => `<div class="kpi"><span class="lbl">${l}</span><strong class="${c}">${v}</strong></div>`).join("");
    const days = [];
    for (let i = 6; i >= 0; i--) {
      const a = t0 - i * DAY, b = a + DAY, d = cust.filter((e) => e.t >= a && e.t < b);
      days.push({ label: i === 0 ? "Aaj" : dateStr(a), gave: sum(d.filter((e) => e.delta > 0 && e.type !== "import_khata")), got: sum(d.filter((e) => e.delta < 0)) });
    }
    const max = Math.max(1, ...days.map((d) => Math.max(d.gave, d.got)));
    const bars = $("#d-bars");
    bars.innerHTML = days.map((d) => `<div class="bar-day"><div class="bar-pair"><div class="bar gave" title="${fmt(d.gave)}"></div><div class="bar got" title="${fmt(d.got)}"></div></div><span class="bar-lbl">${d.label}</span></div>`).join("");
    [...bars.querySelectorAll(".bar-day")].forEach((el, i) => {
      el.querySelector(".gave").style.height = Math.max(2, (days[i].gave / max) * 120) + "px";
      el.querySelector(".got").style.height = Math.max(2, (days[i].got / max) * 120) + "px";
    });
    $("#d-overdue").innerHTML = overdue.slice(0, 6).map((p) => `<li class="party-row" data-k="${esc(keyOf(p.name))}"><span class="avatar">${esc(p.name.slice(0, 1).toUpperCase())}</span><div class="grow"><div class="party-name">${esc(p.name)}</div><div class="party-sub">${esc(I18N.tr("due"))} ${esc(fmtDue(dueOf(p)))}</div></div><span class="amt recv">${fmt(p.balance)}</span><a class="wa" target="_blank" rel="noopener" href="${waLink(p, waText(p))}">Remind</a></li>`).join("");
    $("#d-overdue-empty").hidden = overdue.length > 0;
    const recent = [...entries].sort((a, b) => b.t - a.t).slice(0, 6);
    $("#d-recent").innerHTML = recent.map((e) => `<li class="party-row" data-k="${esc(keyOf(e.party))}"><div class="grow"><div class="party-name">${esc(e.party)}</div><div class="party-sub">${esc(LABEL[e.type] || e.type)} · ${dateStr(e.t)} · ${esc(e.source)}</div></div><span class="amt ${e.delta > 0 ? "recv" : "pay"}">${fmt(e.delta)}</span></li>`).join("");
    $("#d-recent-empty").hidden = recent.length > 0;
    const top = Object.entries(db.parties).filter(([, p]) => p.balance > 0).sort((a, b) => b[1].balance - a[1].balance).slice(0, 5);
    $("#d-top").innerHTML = top.map(([k, p]) => `<li class="party-row" data-k="${esc(k)}"><span class="avatar">${esc(p.name.slice(0, 1).toUpperCase())}</span><div class="grow party-name">${esc(p.name)}</div><span class="amt recv">${fmt(p.balance)}</span></li>`).join("") || '<li class="muted">Koi baaki nahi.</li>';
  }

  function renderReports() {
    const entries = Object.values(db.parties).flatMap((p) => p.entries.map((e) => ({ ...e, kind: p.kind })));
    const cust = entries.filter((e) => e.kind !== "supplier");
    const sum = (arr) => arr.reduce((s, e) => s + e.amount, 0);
    const t0 = startOfDay(), m0 = new Date(new Date().getFullYear(), new Date().getMonth(), 1).getTime();
    const gave = (from) => sum(cust.filter((e) => e.t >= from && e.delta > 0 && e.type !== "import_khata"));
    const got = (from) => sum(cust.filter((e) => e.t >= from && e.delta < 0));
    const recv = Object.values(db.parties).reduce((s, p) => s + Math.max(0, p.balance), 0);
    const overdue = Object.values(db.parties).filter(isOverdue);
    const kpis = [
      ["Aaj udhaar diya", fmt(gave(t0)), "recv"], ["Aaj paise mile", fmt(got(t0)), "pay"],
      ["Is mahine mile", fmt(got(m0)), "pay"], ["Kul lene hain", fmt(recv), "recv"],
      ["Overdue grahak", String(overdue.length), overdue.length ? "recv" : ""],
      ["Overdue rakam", fmt(overdue.reduce((s, p) => s + p.balance, 0)), "recv"],
    ];
    $("#kpis").innerHTML = kpis.map(([l, v, c]) => `<div class="kpi"><span class="lbl">${l}</span><strong class="${c}">${v}</strong></div>`).join("");

    const rows = [];
    for (let i = 6; i >= 0; i--) {
      const a = startOfDay() - i * DAY, b = a + DAY;
      const inDay = cust.filter((e) => e.t >= a && e.t < b);
      rows.push(`<tr><td>${i === 0 ? "Aaj" : dateStr(a)}</td><td class="recv">${fmt(sum(inDay.filter((e) => e.delta > 0 && e.type !== "import_khata")))}</td><td class="pay">${fmt(sum(inDay.filter((e) => e.delta < 0)))}</td></tr>`);
    }
    $("#week-table tbody").innerHTML = rows.join("");

    const top = Object.entries(db.parties).filter(([, p]) => p.balance > 0).sort((a, b) => b[1].balance - a[1].balance).slice(0, 5);
    $("#top-dues").innerHTML = top.map(([k, p]) => `<li class="party-row" data-k="${esc(k)}"><div class="grow party-name">${esc(p.name)}</div><span class="amt recv">${fmt(p.balance)}</span></li>`).join("") || '<li class="muted">Koi baaki nahi.</li>';
    $("#overdue-list").innerHTML = overdue.map((p) =>
      `<li class="party-row" data-k="${esc(keyOf(p.name))}"><div class="grow"><div class="party-name">${esc(p.name)}</div><div class="party-sub">due ${esc(fmtDue(dueOf(p)))}</div></div>
       <span class="amt recv">${fmt(p.balance)}</span><a class="wa" target="_blank" rel="noopener" href="${waLink(p, waText(p))}">Remind</a></li>`).join("");
    $("#empty-overdue").hidden = overdue.length > 0;
  }

  // ---------- Party detail ----------
  function showParty(k) {
    if (!db.parties[k]) return;
    openParty = k;
    $("#party-view").hidden = false;
    document.body.classList.add("pv-open");
    $("#pv-date").value = todayISO();
    renderParty();
    window.scrollTo(0, 0);
  }
  function closeParty() { openParty = null; $("#party-view").hidden = true; document.body.classList.remove("pv-open"); render(); }
  function renderParty() {
    const p = db.parties[openParty];
    if (!p) return closeParty();
    const [what, cls] = balanceWords(p);
    $("#pv-name").textContent = p.name;
    $("#pv-meta").textContent = `${p.kind === "supplier" ? "Supplier" : "Grahak"} · ${p.entries.length} entries${dueOf(p) ? " · due " + fmtDue(dueOf(p)) : ""}`;
    $("#pv-bal-label").textContent = what;
    const bal = $("#pv-bal"); bal.textContent = fmt(p.balance); bal.className = "amt big " + cls;
    $("#pv-phone").value = p.phone || "";
    $("#pv-lang").value = p.lang || "";
    $("#pv-limit").value = p.limit || "";
    $("#pv-limit-row").hidden = p.kind === "supplier";
    const call = $("#pv-call");
    call.hidden = !p.phone; if (p.phone) call.href = "tel:" + String(p.phone).replace(/[^\d+]/g, "");
    const remind = $("#pv-remind");
    remind.hidden = !(p.balance > 0 && p.kind !== "supplier");
    remind.href = waLink(p, waText(p));
    $("#pv-gave").textContent = p.kind === "supplier" ? "Paise diye (You gave)" : "Udhaar diya (You gave)";
    $("#pv-got").textContent = p.kind === "supplier" ? "Maal liya (You got)" : "Paise mile (You got)";

    let run = 0;
    const withRun = [...p.entries].sort((a, b) => a.t - b.t).map((e) => ({ e, run: (run = Math.round((run + e.delta) * 100) / 100) }));
    $("#pv-entries").innerHTML = withRun.reverse().map(({ e, run }) => `
      <tr>
        <td><div>${dateStr(e.t)} · <span class="muted">${esc(LABEL[e.type] || e.type)}</span></div>
          <div class="party-sub">${[e.item && `${e.item}${e.qty ? " " + Math.abs(e.qty) + " " + e.unit : ""}`, e.note, e.due && "due " + fmtDue(e.due), "via " + e.source].filter(Boolean).map(esc).join(" · ")}</div></td>
        <td class="r recv">${e.delta > 0 ? fmt(e.delta) : ""}</td>
        <td class="r pay">${e.delta < 0 ? fmt(e.delta) : ""}</td>
        <td class="r">${fmt(run)}</td>
        <td><button class="icon-btn del" data-id="${esc(e.id)}" aria-label="Delete entry">✕</button></td>
      </tr>`).join("");
    $("#pv-empty").hidden = p.entries.length > 0;
  }
  function statementText(p) {
    const lines = [...p.entries].sort((a, b) => b.t - a.t).slice(0, 15).map((e) =>
      `${dateStr(e.t)}  ${e.delta > 0 ? "Diye" : "Mile"} ${fmt(e.delta)}${e.item ? " (" + e.item + ")" : ""}`);
    return `*${db.shop.name || "Khata"} — ${p.name}*\n${lines.join("\n")}\n\n*Baaki: ${fmt(p.balance)}* (${balanceWords(p)[0]})\n\n${sentWith(p.lang || undefined)}`;
  }

  $("#pv-back").addEventListener("click", closeParty);
  $("#pv-entries").addEventListener("click", (e) => {
    const b = e.target.closest(".del");
    if (b && confirm(I18N.tr("Entry delete karein?") + " " + I18N.tr("Balance aur stock wapas ho jayega."))) { deleteEntry(openParty, b.dataset.id); toast("Entry delete ho gayi"); }
  });
  $("#pv-phone").addEventListener("change", (e) => { db.parties[openParty].phone = e.target.value.trim(); save(); renderParty(); });
  $("#pv-lang").addEventListener("change", (e) => { db.parties[openParty].lang = e.target.value; save(); renderParty(); });
  $("#pv-limit").addEventListener("change", (e) => { db.parties[openParty].limit = Math.max(0, Number(e.target.value) || 0); save(); renderParty(); });
  $("#pv-remind").addEventListener("click", () => window.MunshiC?.markReminded(openParty));

  // Remind buttons: when the server can send from Munshi's WhatsApp number (approved template whose "Get Munshi"
  // button is the growth loop), send from there; otherwise, or if it fails, open the shop's own WhatsApp (the link).
  document.addEventListener("click", async (e) => {
    const a = e.target.closest("a.wa, #pv-remind");
    if (!a || !window.MunshiConfig?.reminders || !window.MunshiCloud?.loggedIn()) return;
    const k = a.dataset.remind || a.closest("[data-k]")?.dataset.k || (a.id === "pv-remind" ? openParty : null);
    const p = k && db.parties[k];
    if (!p || String(p.phone || "").replace(/\D/g, "").length < 10) return; // no number: let the link ask in WhatsApp
    e.preventDefault();
    try {
      const d = dueOf(p);
      const r = await fetch("api/remind", { method: "POST", headers: MunshiCloud.headers(), body: JSON.stringify({
        phone: p.phone, name: p.name, shop: db.shop.name || "Munshi", amount: fmt(p.balance), due: d ? fmtDue(d) : "", lang: p.lang || I18N.lang }) });
      if (!r.ok) throw new Error((await r.json().catch(() => ({}))).error || "failed");
      window.MunshiC?.markReminded(k);
      toast(I18N.tr("Munshi ne WhatsApp par reminder bhej diya"));
    } catch { window.open(a.href, "_blank", "noopener"); }
  });
  $("#pv-share").addEventListener("click", async () => {
    const p = db.parties[openParty]; const text = statementText(p);
    if (navigator.share) { try { await navigator.share({ text }); return; } catch { /* fall through */ } }
    window.open(waLink(p, text), "_blank", "noopener");
  });
  $("#pv-print").addEventListener("click", () => window.print());
  let pvDir = "gave";
  $("#pv-gave").addEventListener("click", () => (pvDir = "gave"));
  $("#pv-got").addEventListener("click", () => (pvDir = "got"));
  $("#pv-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const p = db.parties[openParty];
    const amt = Number($("#pv-amt").value);
    if (!(amt > 0)) return toast("Rakam likho");
    const d = $("#pv-date").value;
    const t = d && d !== todayISO() ? new Date(d + "T12:00:00").getTime() : Date.now();
    apply({ type: pvDir, party: p.name, amount: amt, note: $("#pv-note").value.trim(), t }, "manual");
    save();
    $("#pv-amt").value = ""; $("#pv-note").value = "";
    render(); toast(`${pvDir === "gave" ? "Diye" : "Mile"} ${fmt(amt)} ✓`);
    if (pvDir === "gave" && window.MunshiC) MunshiC.askApproval(MunshiC.overLimit([p.name]));
  });

  // ---------- Khata list events ----------
  const openFromList = (e) => { const li = e.target.closest("[data-k]"); if (li && !e.target.closest("a")) showParty(li.dataset.k); };
  $("#party-list").addEventListener("click", openFromList);
  $("#party-list").addEventListener("keydown", (e) => { if (e.key === "Enter") openFromList(e); });
  $("#top-dues").addEventListener("click", openFromList);
  $("#d-collect")?.addEventListener("click", openFromList);
  ["#d-overdue", "#d-recent", "#d-top"].forEach((id) => $(id).addEventListener("click", openFromList));
  $("#shop-card").addEventListener("click", () => $$(".tabs button").find((b) => b.dataset.tab === "more").click());
  $("#d-report").addEventListener("click", () => $$(".tabs button").find((b) => b.dataset.tab === "reports").click());
  let photoHint = "";
  $(".quick").addEventListener("click", (e) => {
    const q = e.target.closest("[data-q]")?.dataset.q;
    if (q === "voice") $("#mic").click();
    else if (q === "type") { $("#text-form").hidden = false; $("#text-input").focus(); }
    else if (q) { photoHint = q; $("#photo-input").click(); }
  });
  window.__munshiHint = () => { const h = photoHint; photoHint = ""; return h; };
  $("#overdue-list").addEventListener("click", openFromList);
  $("#search").addEventListener("input", render);
  $("#filter").addEventListener("change", render);
  $("#sort").addEventListener("change", render);
  $$(".seg button").forEach((b) => b.addEventListener("click", () => {
    kind = b.dataset.kind;
    $$(".seg button").forEach((x) => x.classList.toggle("active", x === b));
    render();
  }));
  $("#btn-add-party").addEventListener("click", () => {
    $("#add-party").hidden = false;
    const r = document.querySelector(`input[name="ap-kind"][value="${kind}"]`); if (r) r.checked = true;
    $("#ap-name").focus();
  });
  $("#ap-cancel").addEventListener("click", () => { $("#add-party").hidden = true; });
  $("#add-party").addEventListener("submit", (e) => {
    e.preventDefault();
    const name = $("#ap-name").value.trim();
    if (!name) return;
    if (db.parties[keyOf(name)]) { toast("Yeh naam pehle se hai"); return showParty(keyOf(name)); }
    const who = document.querySelector('input[name="ap-kind"]:checked')?.value || kind;
    const p = party(name, who);
    p.phone = $("#ap-phone").value.trim();
    const g = $("#ap-gstin").value.trim().toUpperCase();
    if (g) p.gstin = g;
    if ($("#ap-address").value.trim()) p.address = $("#ap-address").value.trim();
    const open = Math.abs(Number($("#ap-open").value) || 0);
    // "You gave" = they owe you (+); "You got" = you owe them (−), same as Khatabook.
    if (open) apply({ type: "import_khata", party: name, amount: $("#ap-open-dir").value === "got" ? -open : open, note: "Opening balance" }, "manual");
    save();
    $("#add-party").reset(); $("#add-party").hidden = true;
    render(); showParty(keyOf(name));
  });
  $$(".tabs button").forEach((b) => b.addEventListener("click", () => {
    if (openParty) closeParty();
    $$(".tabs button").forEach((x) => x.classList.toggle("active", x === b));
    $$(".tab").forEach((t) => t.classList.toggle("active", t.id === "tab-" + b.dataset.tab));
  }));

  // ---------- Stock (manual) ----------
  let stockDir = "in";
  $$("#stock-form button").forEach((b) => b.addEventListener("click", () => (stockDir = b.dataset.dir)));
  $("#stock-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const qty = Math.abs(Number($("#sf-qty").value) || 0);
    if (!qty) return;
    apply({ type: "update_stock", item: $("#sf-item").value.trim(), qty: stockDir === "in" ? qty : -qty, unit: $("#sf-unit").value.trim() }, "manual");
    save(); $("#stock-form").reset(); render(); toast("Stock update ho gaya ✓");
  });
  $("#stock-list").addEventListener("click", (e) => {
    const li = e.target.closest("[data-item]"); if (!li) return;
    if (window.MunshiBiz) return MunshiBiz.editItem(li.dataset.item);
    const it = db.items[li.dataset.item];
    $("#sf-item").value = it.name; $("#sf-unit").value = it.unit; $("#sf-qty").focus();
  });

  // ---------- Settings ----------
  $("#shop-form").addEventListener("submit", (e) => {
    e.preventDefault();
    db.shop = { ...db.shop, name: $("#s-name").value.trim(), owner: $("#s-owner").value.trim(), phone: $("#s-phone").value.trim(), upi: $("#s-upi").value.trim() };
    save(); render(); toast("Dukaan ki jaankari save ho gayi ✓");
  });

  // ---------- UI helpers ----------
  let toastTimer;
  function toast(msg) {
    const t = $("#toast"); t.textContent = I18N.tr(msg); t.hidden = false;
    clearTimeout(toastTimer); toastTimer = setTimeout(() => (t.hidden = true), 3200);
  }
  const status = (s) => ($("#status").textContent = I18N.tr(s));
  function speak(text) {
    if (!("speechSynthesis" in window) || !text) return;
    speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    const voices = speechSynthesis.getVoices();
    const want = I18N.tts;
    u.voice = voices.find((v) => v.lang === want) || voices.find((v) => v.lang.startsWith(want.slice(0, 2))) || voices.find((v) => v.lang === "hi-IN") || null;
    u.lang = u.voice?.lang || want;
    u.rate = 1.05;
    speechSynthesis.speak(u);
  }

  // ---------- Audio capture -> 16 kHz mono WAV ----------
  let rec = null, chunks = [], recStream = null;
  async function startRec() {
    if (!navigator.mediaDevices?.getUserMedia) { toast("Is browser mein mic nahi chalta. Type karo."); return false; }
    try {
      recStream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } });
    } catch { toast("Mic ki permission chahiye."); return false; }
    chunks = [];
    rec = new MediaRecorder(recStream);
    rec.ondataavailable = (e) => e.data.size && chunks.push(e.data);
    rec.start();
    return true;
  }
  function stopRec() {
    return new Promise((resolve) => {
      if (!rec) return resolve(null);
      rec.onstop = async () => {
        recStream.getTracks().forEach((t) => t.stop());
        const blob = new Blob(chunks, { type: rec.mimeType || "audio/webm" });
        rec = null;
        try { resolve(await toWav(blob)); } catch { resolve({ mimeType: blob.type.split(";")[0], data: await b64(blob) }); }
      };
      rec.stop();
    });
  }
  async function toWav(blob) {
    const buf = await blob.arrayBuffer();
    const Ctx = window.AudioContext || window.webkitAudioContext;
    const ctx = new Ctx();
    const decoded = await ctx.decodeAudioData(buf);
    ctx.close();
    const rate = 16000;
    const off = new OfflineAudioContext(1, Math.ceil(decoded.duration * rate), rate);
    const src = off.createBufferSource(); src.buffer = decoded; src.connect(off.destination); src.start();
    const pcm = (await off.startRendering()).getChannelData(0);
    const out = new DataView(new ArrayBuffer(44 + pcm.length * 2));
    const w = (o, s) => [...s].forEach((c, i) => out.setUint8(o + i, c.charCodeAt(0)));
    w(0, "RIFF"); out.setUint32(4, 36 + pcm.length * 2, true); w(8, "WAVE"); w(12, "fmt ");
    out.setUint32(16, 16, true); out.setUint16(20, 1, true); out.setUint16(22, 1, true);
    out.setUint32(24, rate, true); out.setUint32(28, rate * 2, true); out.setUint16(32, 2, true); out.setUint16(34, 16, true);
    w(36, "data"); out.setUint32(40, pcm.length * 2, true);
    for (let i = 0; i < pcm.length; i++) { const s = Math.max(-1, Math.min(1, pcm[i])); out.setInt16(44 + i * 2, s < 0 ? s * 0x8000 : s * 0x7fff, true); }
    return { mimeType: "audio/wav", data: await b64(new Blob([out.buffer])) };
  }
  function b64(blob) {
    return new Promise((res, rej) => { const r = new FileReader(); r.onload = () => res(String(r.result).split(",")[1]); r.onerror = rej; r.readAsDataURL(blob); });
  }

  // ---------- Photos (resized on device) ----------
  let photos = [];
  async function resize(file, max = 1600) {
    const img = await createImageBitmap(file);
    const s = Math.min(1, max / Math.max(img.width, img.height));
    const c = document.createElement("canvas");
    c.width = Math.round(img.width * s); c.height = Math.round(img.height * s);
    c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
    const blob = await new Promise((r) => c.toBlob(r, "image/jpeg", 0.85));
    return { mimeType: "image/jpeg", data: await b64(blob), url: URL.createObjectURL(blob) };
  }
  $("#photo-input").addEventListener("change", async (e) => {
    const files = [...e.target.files].slice(0, 6 - photos.length);
    e.target.value = "";
    if (!files.length) return;
    status("Photo taiyaar ho rahi hai…");
    for (const f of files) { try { photos.push(await resize(f)); } catch { toast("Photo nahi khul payi."); } }
    renderPhotos();
    status("Ab mic dabao aur bolo (jaise “aadha cash diya”), ya seedha bhejo.");
  });
  function renderPhotos() {
    const s = $("#photo-strip");
    s.hidden = !photos.length;
    s.innerHTML = photos.map((p) => `<img src="${p.url}" alt="photo">`).join("") +
      (photos.length ? `<button class="primary" id="send-photos">Sirf photo bhejo</button><button class="ghost" id="clear-photos">Hatao</button>` : "");
  }
  $("#photo-strip").addEventListener("click", (e) => {
    if (e.target.id === "send-photos") submit({});
    if (e.target.id === "clear-photos") { photos = []; renderPhotos(); status("Mic dabao aur bolo"); }
  });

  // ---------- Mic / text ----------
  const mic = $("#mic");
  // Voice: the browser's own speech recognition (in the chosen language) turns speech into text, then the
  // server's AI (Claude) does the bookkeeping. Falls back to uploading audio only if recognition is missing.
  const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
  let recog = null, heard = "";
  function startRecognition() {
    recog = new SR();
    recog.lang = I18N.tts;
    recog.interimResults = true;
    recog.continuous = true;
    recog.maxAlternatives = 1;
    heard = "";
    recog.onresult = (e) => {
      heard = [...e.results].map((r) => r[0].transcript).join(" ").trim();
      $("#status").textContent = "“" + heard + "”";
    };
    recog.onerror = (e) => {
      mic.classList.remove("rec");
      if (e.error === "not-allowed") toast("Mic ki permission chahiye.");
      else if (e.error !== "aborted" && e.error !== "no-speech") toast("Awaaz samajh nahi aayi. Dobara bolo.");
    };
    recog.onend = () => {
      const wasOn = mic.classList.contains("rec");
      mic.classList.remove("rec");
      if (wasOn || heard) {
        const text = heard;
        heard = "";
        if (text) submit({ text, voice: true, history: convo });
        else status("Mic dabao aur bolo");
      }
    };
    recog.start();
  }
  let convo = []; // talk-back: earlier turns of the same entry [{said, asked}]
  mic.addEventListener("click", async () => {
    if (mic.classList.contains("rec")) {
      if (recog) { recog.stop(); return; }
      mic.classList.remove("rec");
      const audio = await stopRec();
      if (audio) submit({ audio, voice: true, history: convo });
      return;
    }
    if (window.MunshiConfig?.voice_audio && navigator.mediaDevices?.getUserMedia) {
      recog = null;
      if (await startRec()) { mic.classList.add("rec"); status("Sun raha hoon… bolne ke baad dobara dabao"); }
      return;
    }
    if (SR) {
      try { startRecognition(); mic.classList.add("rec"); status("Sun raha hoon… bolne ke baad dobara dabao"); }
      catch { toast("Mic shuru nahi ho paya."); }
      return;
    }
    recog = null;
    if (await startRec()) { mic.classList.add("rec"); status("Sun raha hoon… bolne ke baad dobara dabao"); }
  });
  $("#kbd").addEventListener("click", () => { const f = $("#text-form"); f.hidden = !f.hidden; if (!f.hidden) $("#text-input").focus(); });
  $("#text-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const text = $("#text-input").value.trim();
    if (text || photos.length) submit({ text });
  });

  // ---------- AI call + confirmation ----------
  let pending = null;
  let corrections = 0; // re-records / edits within one benchmark entry
  function context() {
    const ctx = {
      parties: Object.values(db.parties).slice(0, 200).map((p) => ({ name: p.name, kind: p.kind, balance: p.balance })),
      items: Object.values(db.items).slice(0, 200).map((i) => ({ name: i.name, unit: i.unit, qty: i.qty })),
      stats: window.MunshiC?.stats(),
    };
    if (openParty) ctx.current_party = db.parties[openParty]?.name;
    return ctx;
  }
  async function submit({ audio, text = "", voice = false, history = [] }) {
    mic.classList.add("busy");
    status("Munshi samajh raha hai…");
    const hint = window.__munshiHint ? window.__munshiHint() : "";
    if (!text && photos.length && hint) text = hint === "khata" ? "Yeh purane paper khate ka panna hai: har grahak ka baaki import karo." : "Yeh supplier ka bill hai.";
    const source = [(audio || voice) && "voice", photos.length && "photo", text && !voice && !hint && "text"].filter(Boolean).join("+");
    try {
      const r = await fetch("api/parse", {
        method: "POST", headers: window.MunshiCloud ? MunshiCloud.headers() : { "Content-Type": "application/json" },
        body: JSON.stringify({ lang: I18N.lang, source: voice || audio ? "voice" : "text", audio, text, history, images: photos.map(({ mimeType, data }) => ({ mimeType, data })), context: context() }),
      });
      const out = await r.json().catch(() => ({}));
      if (r.status === 401) { window.MunshiCloud?.needLogin(); throw new Error(out.error || "Login karein."); }
      if (!r.ok) throw new Error(out.error || "Server error");
      // Talk-back: remember this turn so the answer to Munshi's question completes the same entry.
      convo = out.follow_up ? [...history, { said: out.transcript || text, asked: out.follow_up }].slice(-3) : [];
      // Inside a party's page, an entry with no name belongs to that party.
      if (openParty) for (const a of out.actions || []) if (!a.party && a.type !== "update_stock") a.party = db.parties[openParty].name;
      pending = { ...out, source };
      openSheet();
      status("Mic dabao aur bolo");
    } catch (err) {
      toast(err.message || "Network nahi hai. Dobara try karo.");
      status("Mic dabao aur bolo");
    } finally {
      mic.classList.remove("busy");
    }
  }

  const FIELDS = [["party", "Naam", "text"], ["amount", "₹", "number"], ["item", "Item", "text"], ["qty", "Qty", "number"], ["unit", "Unit", "text"], ["rate", "Rate ₹", "number"], ["due_date", "Due", "date"],
    ["gstin", "GSTIN", "text"], ["invoice_no", "Bill no", "text"], ["taxable", "Taxable ₹", "number"], ["tax", "GST ₹", "number"]];
  function openSheet() {
    const p = pending;
    $("#sheet-transcript").textContent = p.transcript ? `“${p.transcript}”` : "";
    $("#sheet-followup").hidden = !p.follow_up;
    $("#sheet-question").textContent = p.follow_up || "";
    $("#sheet-readback").textContent = p.answer || p.readback || "";
    const acts = p.actions || [];
    $("#sheet-actions").innerHTML = acts.map((a, i) => `
      <li class="${a.needs_review || a.confidence < 0.7 ? "review" : ""}" data-i="${i}">
        <input type="checkbox" checked aria-label="Include" ${a.type === "query_balance" ? "disabled" : ""}>
        <div>
          <span class="badge ${a.needs_review ? "warn" : ""}">${esc(LABEL[a.type] || a.type)}${a.needs_review ? " · check karo" : ""}</span>
          ${a.type === "query_balance" ? "" : `<div class="fields">${FIELDS.filter(([f]) => f === "party" || f === "amount" || a[f]).map(([f, l, t]) =>
            `<label>${l}<input data-f="${f}" type="${t}" value="${esc(a[f] ?? "")}"></label>`).join("")}</div>`}
          ${a.note ? `<div class="party-sub">${esc(a.note)}</div>` : ""}
        </div>
      </li>`).join("") || `<li><div></div><div>Kuch samajh nahi aaya. Dobara bolo.</div></li>`;
    $("#sheet-meta").textContent = p.latency_ms ? `AI ${(p.latency_ms / 1000).toFixed(1)} s · ${p.model}` : "";
    $("#sheet-ok").hidden = !acts.some((a) => a.type !== "query_balance");
    $("#sheet").hidden = false;
    speak(p.follow_up || p.answer || p.readback);
  }
  $("#sheet-actions").addEventListener("input", () => { corrections++; });
  function closeSheet() { $("#sheet").hidden = true; pending = null; speechSynthesis?.cancel?.(); }
  $("#sheet-answer").addEventListener("click", () => { $("#sheet").hidden = true; speechSynthesis?.cancel?.(); mic.click(); });
  $("#sheet-cancel").addEventListener("click", () => { convo = []; closeSheet(); });
  $("#sheet-retry").addEventListener("click", () => { corrections++; closeSheet(); mic.click(); });
  $("#sheet-ok").addEventListener("click", () => {
    if (!pending) return;
    let n = 0;
    const orders = [], credited = [];
    $$("#sheet-actions li[data-i]").forEach((li) => {
      if (!li.querySelector("input[type=checkbox]").checked) return;
      const a = { ...pending.actions[li.dataset.i] };
      if (a.type === "query_balance") return;
      li.querySelectorAll("input[data-f]").forEach((inp) => { a[inp.dataset.f] = inp.type === "number" ? Number(inp.value) : inp.value; });
      if (a.type === "add_order") { orders.push(a); return; }
      if (apply(a, pending.source)) { n++; if (a.type === "add_credit") credited.push(a.party); }
    });
    save();
    if (orders.length && window.MunshiC) { const made = MunshiC.saveOrders(orders); n += orders.length; setTimeout(() => toast(`${I18N.tr("Order estimate bana")}: ${made.map((b) => b.no).join(", ")}`), 1800); }
    if (credited.length && window.MunshiC) setTimeout(() => MunshiC.askApproval(MunshiC.overLimit(credited)), 300);
    photos = []; renderPhotos();
    $("#text-input").value = "";
    closeSheet(); render();
    convo = [];
    toast(`${n} entry save ho gayi ✓`);
    benchOnSaved("munshi");
  });

  // ---------- Export / sample / reset ----------
  function download(name, rows) {
    const csv = rows.map((r) => r.map((c) => `"${String(c ?? "").replace(/"/g, '""')}"`).join(",")).join("\n");
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob(["﻿" + csv], { type: "text/csv" }));
    a.download = name; a.click();
  }
  $("#btn-export-ledger").addEventListener("click", () =>
    download("munshi-khata.csv", [["date", "party", "kind", "entry", "gave", "got", "item", "qty", "unit", "due", "note", "source"],
      ...Object.values(db.parties).flatMap((p) => p.entries.map((e) => [new Date(e.t).toISOString().slice(0, 10), p.name, p.kind, LABEL[e.type] || e.type,
        e.delta > 0 ? e.delta : "", e.delta < 0 ? -e.delta : "", e.item, e.qty || "", e.unit, e.due, e.note, e.source]))]));
  $("#btn-reset").addEventListener("click", () => {
    if (!confirm("Saara khata, stock aur test results mit jayenge. Pakka?")) return;
    db = blank(); save(); render();
  });
  $("#btn-sample").addEventListener("click", () => {
    const iso = (d) => new Date(Date.now() + d * DAY).toISOString().slice(0, 10);
    const ago = (d) => Date.now() - d * DAY;
    db.shop = db.shop.name ? db.shop : { name: "Sharma Kirana Store", owner: "Rakesh Sharma", phone: "" };
    [
      { type: "import_khata", party: "Sharma ji", amount: 2340, t: ago(9), note: "Purana khata" },
      { type: "add_credit", party: "Sharma ji", amount: 1150, item: "atta", qty: 20, unit: "kg", due_date: iso(-2), t: ago(5) },
      { type: "record_payment", party: "Sharma ji", amount: 1000, t: ago(1) },
      { type: "import_khata", party: "Rekha didi", amount: 780, t: ago(9) },
      { type: "record_payment", party: "Rekha didi", amount: 500, t: ago(0) },
      { type: "add_credit", party: "Thapa ji", amount: 1520, item: "chawal", qty: 25, unit: "kg", due_date: iso(-1), t: ago(6) },
      { type: "add_credit", party: "Ramesh", amount: 210, item: "Parle-G", qty: 2, unit: "packet", due_date: iso(3), t: ago(0) },
      { type: "add_credit", party: "Ali bhai", amount: 900, item: "aloo", qty: 1, unit: "bori", t: ago(3) },
      { type: "update_stock", item: "atta", qty: 70, unit: "kg", t: ago(8) },
      { type: "update_stock", item: "chawal", qty: 60, unit: "kg", t: ago(8) },
      { type: "update_stock", item: "Parle-G", qty: 24, unit: "packet", t: ago(8) },
      { type: "update_stock", item: "sarson tel", qty: 3, unit: "litre", t: ago(8) },
      { type: "update_stock", item: "aloo", qty: 6, unit: "bori", t: ago(8) },
      { type: "add_purchase", party: "Gupta Traders", amount: 4860, note: "Bill #2231", t: ago(8) },
      { type: "make_payment", party: "Gupta Traders", amount: 3000, t: ago(2) },
    ].forEach((a) => apply(a, "sample"));
    save(); render(); toast("Sample shop loaded");
  });

  // ---------- Benchmark ----------
  const S = window.BENCH_SCRIPT || [];
  let bIdx = 0, bStart = 0, bTick = null, bAwaitJudge = null;
  function benchShow() {
    const e = S[bIdx % S.length];
    $("#b-pos").textContent = `Entry ${(bIdx % S.length) + 1} / ${S.length}`;
    $("#b-line").textContent = e ? `“${e.say}”` : "";
    $("#b-expect").textContent = e ? "Sahi entry: " + e.expect : "";
    $("#b-saved").hidden = $("#b-app").value === "munshi" || !bStart;
  }
  function benchStop() { clearInterval(bTick); bTick = null; }
  $("#b-app").addEventListener("change", benchShow);
  $("#b-start").addEventListener("click", () => {
    if (!$("#b-tester").value.trim()) { toast("Pehle tester ka naam likho"); $("#b-tester").focus(); return; }
    bStart = performance.now(); corrections = 0; $("#b-judge").hidden = true;
    benchStop();
    bTick = setInterval(() => ($("#b-timer").textContent = ((performance.now() - bStart) / 1000).toFixed(1) + " s"), 100);
    benchShow();
    if ($("#b-app").value === "munshi") status("Timer chalu — ab mic dabao aur line bolo");
  });
  function benchOnSaved(app) {
    if (!bStart || $("#b-app").value !== app) return;
    const secs = (performance.now() - bStart) / 1000;
    benchStop(); bStart = 0;
    $("#b-timer").textContent = secs.toFixed(1) + " s";
    bAwaitJudge = { tester: $("#b-tester").value.trim(), app, entry: (bIdx % S.length) + 1, seconds: Math.round(secs * 10) / 10, corrections };
    $("#b-judge").hidden = false; $("#b-saved").hidden = true;
    $$(".tabs button").find((b) => b.dataset.tab === "test").click();
  }
  $("#b-saved").addEventListener("click", () => benchOnSaved("khatabook"));
  function judge(correct) {
    if (!bAwaitJudge) return;
    db.bench.push({ ...bAwaitJudge, correct, t: Date.now() });
    bAwaitJudge = null; save();
    $("#b-judge").hidden = true; bIdx++; $("#b-timer").textContent = "0.0 s";
    benchShow(); renderBench();
  }
  $("#b-ok").addEventListener("click", () => judge(true));
  $("#b-bad").addEventListener("click", () => judge(false));
  $("#b-skip").addEventListener("click", () => { benchStop(); bStart = 0; bIdx++; $("#b-timer").textContent = "0.0 s"; $("#b-judge").hidden = true; benchShow(); });
  $("#b-clear").addEventListener("click", () => { if (confirm("Saare test results mitayein?")) { db.bench = []; save(); renderBench(); } });
  $("#b-export").addEventListener("click", () =>
    download("munshi-benchmark.csv", [["tester", "app", "entry", "seconds", "corrections", "correct", "time"],
      ...db.bench.map((r) => [r.tester, r.app, r.entry, r.seconds, r.corrections, r.correct ? 1 : 0, new Date(r.t).toISOString()])]));
  function stats(app) {
    const rows = db.bench.filter((r) => r.app === app);
    const n = rows.length;
    return { n, avg: n ? rows.reduce((s, r) => s + r.seconds, 0) / n : 0, errors: rows.filter((r) => !r.correct).length, corr: rows.reduce((s, r) => s + (r.corrections || 0), 0) };
  }
  function renderBench() {
    const m = stats("munshi"), k = stats("khatabook");
    $("#b-summary").innerHTML = [["Munshi", m], ["Khatabook", k]].map(([name, s]) =>
      `<tr><td>${name}</td><td>${s.n}</td><td>${s.n ? s.avg.toFixed(1) : "—"}</td><td>${s.n ? s.errors : "—"}</td><td>${s.n ? s.corr : "—"}</td></tr>`).join("");
    const testers = new Set(db.bench.map((r) => r.tester)).size;
    $("#b-verdict").textContent = m.n && k.n
      ? (m.avg < k.avg
        ? `Munshi ${(((k.avg - m.avg) / k.avg) * 100).toFixed(0)}% faster per entry (${m.avg.toFixed(1)} s vs ${k.avg.toFixed(1)} s; n = ${testers} testers, ${m.n + k.n} entries). Errors ${m.errors} vs ${k.errors}.`
        : `Munshi is ${(((m.avg - k.avg) / k.avg) * 100).toFixed(0)}% slower so far (${m.avg.toFixed(1)} s vs ${k.avg.toFixed(1)} s).`)
      : "Run both apps to see the comparison.";
  }

  // ---------- Boot ----------
  if ("speechSynthesis" in window) speechSynthesis.onvoiceschanged = () => {};
  if ("serviceWorker" in navigator && location.protocol === "https:") navigator.serviceWorker.register("sw.js").catch(() => {});
  document.addEventListener("munshi:lang", render);
  window.MunshiApp = { apply: (a, src) => apply(a, src), toast: (m) => toast(m), LABEL, waText, waLink };
  window.Munshi = {
    get db() { return db; },
    replace(next) { db = { ...blank(), ...next }; try { localStorage.setItem(STORE_KEY, JSON.stringify(db)); } catch { /* ignore */ } render(); },
    update(fn) { fn(db); save(); render(); },
    reset() { db = blank(); try { localStorage.setItem(STORE_KEY, JSON.stringify(db)); } catch { /* ignore */ } render(); },
  };
  benchShow(); render();
})();
