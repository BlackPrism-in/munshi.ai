/* Munshi business features (Khatabook parity): items catalogue, GST bills & estimates, cashbook,
   date-range reports with Excel/PDF export, contacts picker, CSV import, UPI pay links.
   Works on the shared khata (window.Munshi.db) so everything is backed up and synced. */
(() => {
  "use strict";
  const $ = (s) => document.querySelector(s);
  const tr = (s) => (window.I18N ? I18N.tr(s) : s);
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const keyOf = (n) => String(n || "").trim().toLowerCase().replace(/\s+/g, " ");
  const r2 = (n) => Math.round((Number(n) || 0) * 100) / 100;
  const inr = (n) => "₹" + (Number(n) || 0).toLocaleString("en-IN", { minimumFractionDigits: 0, maximumFractionDigits: 2 });
  const DAY = 864e5;
  const iso = (t) => { const d = new Date(t); return new Date(d - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 10); };
  const dayStart = (isoDate) => new Date(isoDate + "T00:00:00").getTime();
  const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
  const db = () => Munshi.db;
  const toast = (m) => window.MunshiApp?.toast(m);
  // GST slabs after the September 2025 rationalisation, plus older slabs some goods still use. Any rate can be typed.
  const GST_RATES = [0, 0.25, 3, 5, 12, 18, 28, 40];

  // ---------- Indian financial year + invoice numbers (Rule 46: unique, consecutive, max 16 chars) ----------
  function fy(t = Date.now()) {
    const d = new Date(t); const y = d.getMonth() >= 3 ? d.getFullYear() : d.getFullYear() - 1;
    return `${String(y).slice(2)}-${String(y + 1).slice(2)}`;
  }
  function nextNo(kind, t) {
    const shop = db().shop; const f = fy(t);
    shop.seq = shop.seq || {};
    const k = `${kind}:${f}`;
    shop.seq[k] = (shop.seq[k] || 0) + 1;
    return `${kind === "estimate" ? "EST" : "INV"}/${f}/${String(shop.seq[k]).padStart(4, "0")}`;
  }

  // ---------- GST maths ----------
  const stateOf = (gstin) => (/^\d{2}/.test(gstin || "") ? gstin.slice(0, 2) : "");
  function computeBill(b) {
    const shopState = stateOf(db().shop.gstin);
    const partyState = stateOf(b.partyGstin) || b.posCode || shopState;
    const inter = !!(shopState && partyState && shopState !== partyState);
    const gstOn = !!db().shop.gst;
    let taxable = 0, tax = 0;
    const lines = b.lines.map((l) => {
      const amt = r2(l.qty * l.rate);
      const t = gstOn ? r2((amt * (Number(l.gstRate) || 0)) / 100) : 0;
      taxable += amt; tax += t;
      return { ...l, amount: amt, tax: t };
    });
    taxable = r2(taxable); tax = r2(tax);
    const exact = taxable + tax, total = Math.round(exact);
    return { lines, taxable, cgst: inter ? 0 : r2(tax / 2), sgst: inter ? 0 : r2(tax / 2), igst: inter ? tax : 0, roundOff: r2(total - exact), total, inter, gstOn };
  }

  // ---------- Items catalogue ----------
  function editItem(key) {
    const it = key ? db().items[key] : { name: "", unit: "", qty: 0 };
    const d = $("#item-dialog");
    d.dataset.key = key || "";
    $("#it-name").value = it.name || ""; $("#it-name").disabled = !!key;
    $("#it-unit").value = it.unit || ""; $("#it-price").value = it.price ?? "";
    $("#it-cost").value = it.cost ?? ""; $("#it-gst").value = it.gstRate ?? "";
    $("#it-hsn").value = it.hsn || ""; $("#it-low").value = it.lowAt ?? 5;
    $("#it-qty").value = it.qty ?? 0;
    d.hidden = false;
  }
  function saveItem(e) {
    e.preventDefault();
    const d = $("#item-dialog"), name = $("#it-name").value.trim();
    if (!name) return;
    const key = d.dataset.key || keyOf(name);
    Munshi.update((x) => {
      const it = x.items[key] || (x.items[key] = { name, unit: "", qty: 0 });
      it.unit = $("#it-unit").value.trim();
      it.price = $("#it-price").value === "" ? undefined : Number($("#it-price").value);
      it.cost = $("#it-cost").value === "" ? undefined : Number($("#it-cost").value);
      it.gstRate = $("#it-gst").value === "" ? undefined : Number($("#it-gst").value);
      it.hsn = $("#it-hsn").value.trim().replace(/\D/g, "").slice(0, 8);
      it.lowAt = Number($("#it-low").value) || 0;
      const newQty = Number($("#it-qty").value);
      if (!Number.isNaN(newQty) && newQty !== it.qty) {
        const diff = r2(newQty - (it.qty || 0));
        window.MunshiApp.apply({ type: "update_stock", item: it.name, qty: diff, unit: it.unit, note: "Stock adjust" }, "manual");
      }
    });
    d.hidden = true;
    toast(tr("Item save ho gaya ✓"));
  }

  // ---------- Bills & estimates ----------
  let draft = null;
  function newBill(kind = "invoice", from) {
    draft = from ? JSON.parse(JSON.stringify(from)) : { id: uid(), kind, date: iso(Date.now()), party: "", partyGstin: "", mode: "credit", lines: [blankLine()], note: "" };
    draft.kind = kind;
    $("#bill-title").textContent = tr(kind === "estimate" ? "Naya estimate" : "Naya bill");
    $("#bl-party").value = draft.party; $("#bl-gstin").value = draft.partyGstin; $("#bl-date").value = draft.date;
    $("#bl-mode").value = draft.mode; $("#bl-note").value = draft.note || "";
    $("#bl-mode-row").hidden = kind === "estimate";
    $("#bl-parties").innerHTML = Object.values(db().parties).filter((p) => p.kind !== "supplier").map((p) => `<option value="${esc(p.name)}">`).join("");
    $("#bl-items").innerHTML = Object.values(db().items).map((i) => `<option value="${esc(i.name)}">`).join("");
    renderLines();
    $("#bill-dialog").hidden = false;
  }
  const blankLine = () => ({ name: "", hsn: "", qty: 1, unit: "", rate: 0, gstRate: db().shop.gst ? 5 : 0 });
  function renderLines() {
    const gstOn = !!db().shop.gst;
    $("#bl-lines").innerHTML = draft.lines.map((l, i) => `
      <tr data-i="${i}">
        <td><input data-f="name" list="bl-items" value="${esc(l.name)}" placeholder="${esc(tr("Item"))}"></td>
        <td><input data-f="qty" type="number" step="any" min="0" value="${esc(l.qty)}"></td>
        <td><input data-f="unit" value="${esc(l.unit)}" placeholder="kg"></td>
        <td><input data-f="rate" type="number" step="any" min="0" value="${esc(l.rate)}"></td>
        ${gstOn ? `<td><input data-f="gstRate" type="number" step="any" min="0" list="gst-rates" value="${esc(l.gstRate)}"></td><td><input data-f="hsn" value="${esc(l.hsn)}" maxlength="8" inputmode="numeric"></td>` : ""}
        <td class="r">${inr(r2(l.qty * l.rate))}</td>
        <td><button type="button" class="icon-btn del" data-del="${i}" aria-label="Remove">✕</button></td>
      </tr>`).join("");
    $("#bl-head-gst").hidden = $("#bl-head-hsn").hidden = !gstOn;
    const c = computeBill(draft);
    $("#bl-totals").innerHTML = `
      <div><span>${esc(tr("Taxable"))}</span><b>${inr(c.taxable)}</b></div>
      ${c.gstOn ? (c.inter ? `<div><span>IGST</span><b>${inr(c.igst)}</b></div>` : `<div><span>CGST</span><b>${inr(c.cgst)}</b></div><div><span>SGST</span><b>${inr(c.sgst)}</b></div>`) : ""}
      ${c.roundOff ? `<div><span>${esc(tr("Round off"))}</span><b>${inr(c.roundOff)}</b></div>` : ""}
      <div class="grand"><span>${esc(tr("Kul"))}</span><b>${inr(c.total)}</b></div>`;
  }
  function onLineInput(e) {
    const tr_ = e.target.closest("tr[data-i]"); if (!tr_) return;
    const l = draft.lines[tr_.dataset.i], f = e.target.dataset.f;
    l[f] = ["qty", "rate", "gstRate"].includes(f) ? Number(e.target.value) || 0 : e.target.value;
    if (f === "name") {
      const it = db().items[keyOf(l.name)];
      if (it) { l.unit = it.unit || l.unit; l.rate = it.price ?? l.rate; l.gstRate = it.gstRate ?? l.gstRate; l.hsn = it.hsn || l.hsn; renderLines(); return; }
    }
    const c = computeBill(draft);
    tr_.querySelector(".r").textContent = inr(r2(l.qty * l.rate));
    $("#bl-totals .grand b").textContent = inr(c.total);
    clearTimeout(onLineInput.t); onLineInput.t = setTimeout(renderTotalsOnly, 250);
  }
  function renderTotalsOnly() { const focus = document.activeElement; const sel = focus?.dataset?.f; const row = focus?.closest?.("tr[data-i]")?.dataset.i; renderLines(); if (sel && row != null) $(`#bl-lines tr[data-i="${row}"] [data-f="${sel}"]`)?.focus(); }

  function saveBill(e) {
    e.preventDefault();
    draft.party = $("#bl-party").value.trim();
    draft.partyGstin = $("#bl-gstin").value.trim().toUpperCase();
    draft.date = $("#bl-date").value || iso(Date.now());
    draft.mode = $("#bl-mode").value; draft.note = $("#bl-note").value.trim();
    draft.lines = draft.lines.filter((l) => l.name.trim() && l.qty > 0);
    if (!draft.lines.length) return toast(tr("Kam se kam ek item jodiye"));
    if (draft.kind === "invoice" && draft.mode === "credit" && !draft.party) return toast(tr("Udhaar bill ke liye grahak ka naam chahiye"));
    if (draft.partyGstin && window.MunshiProfile && !MunshiProfile.gstinValid(draft.partyGstin)) return toast(tr("GSTIN sahi nahi lag raha. 15 akshar check karein."));
    const t = dayStart(draft.date) + (draft.date === iso(Date.now()) ? Date.now() - dayStart(draft.date) : 12 * 3600e3);
    const c = computeBill(draft);
    Munshi.update((x) => {
      x.bills = x.bills || [];
      const bill = { ...draft, t, ...c, no: draft.no || nextNo(draft.kind, t), status: "active" };
      if (draft.kind === "invoice") {
        const A = window.MunshiApp.apply;
        if (draft.mode === "credit") {
          const e1 = A({ type: "add_credit", party: draft.party, amount: c.total, note: `Bill ${bill.no}`, t }, "bill");
          bill.entryId = e1?.id;
        } else {
          x.cash = x.cash || [];
          x.cash.push({ id: uid(), t, dir: "in", amount: c.total, note: `Bill ${bill.no}${draft.party ? " · " + draft.party : ""} (${draft.mode === "upi" ? "UPI" : "Cash"})`, ref: bill.id, mode: draft.mode });
        }
        bill.stock = [];
        for (const l of c.lines) {
          if (!x.items[keyOf(l.name)]) continue; // only track stock for catalogue items
          A({ type: "update_stock", item: l.name, qty: -Math.abs(l.qty), unit: l.unit, note: `Bill ${bill.no}`, t }, "bill");
          bill.stock.push({ name: l.name, qty: l.qty, unit: l.unit });
        }
        if (draft.party && draft.partyGstin) { const p = x.parties[keyOf(draft.party)]; if (p) p.gstin = draft.partyGstin; }
      }
      x.bills = x.bills.filter((b) => b.id !== bill.id);
      x.bills.unshift(bill);
    });
    $("#bill-dialog").hidden = true;
    toast(`${tr(draft.kind === "estimate" ? "Estimate" : "Bill")} ${db().bills[0].no} ✓`);
    renderBills();
  }

  function cancelBill(id) {
    const b = (db().bills || []).find((x) => x.id === id);
    if (!b || b.status === "cancelled") return;
    if (!confirm(tr("Yeh bill cancel karein? Udhaar aur stock wapas ho jayega."))) return;
    Munshi.update((x) => {
      const A = window.MunshiApp.apply;
      if (b.kind === "invoice") {
        if (b.entryId) {
          const p = x.parties[keyOf(b.party)];
          if (p) { p.entries = p.entries.filter((e) => e.id !== b.entryId); p.balance = r2(p.entries.reduce((s, e) => s + (e.delta || 0), 0)); x.deleted = [...(x.deleted || []), b.entryId]; }
        } else {
          x.cash = (x.cash || []).filter((c) => c.ref !== b.id);
        }
        for (const s of b.stock || []) A({ type: "update_stock", item: s.name, qty: Math.abs(s.qty), unit: s.unit, note: `Cancel ${b.no}` }, "bill");
      }
      const bb = x.bills.find((y) => y.id === id); bb.status = "cancelled";
    });
    renderBills();
  }

  function shareBill(b) {
    const shop = db().shop;
    const lines = b.lines.map((l) => `• ${l.name} ${l.qty}${l.unit ? " " + l.unit : ""} × ${inr(l.rate)} = ${inr(l.amount)}`).join("\n");
    const upi = upiLink(b.total, b.no);
    const text = `*${shop.name || "Munshi"}* — ${b.kind === "estimate" ? "Estimate" : "Bill"} ${b.no}\n${b.party ? b.party + "\n" : ""}${lines}\n` +
      `${b.gstOn ? (b.inter ? `IGST ${inr(b.igst)}\n` : `CGST ${inr(b.cgst)} · SGST ${inr(b.sgst)}\n`) : ""}*${tr("Kul")}: ${inr(b.total)}*` +
      `${upi && b.kind === "invoice" ? `\n${tr("UPI se pay karein")}: ${upi}` : ""}`;
    const p = db().parties[keyOf(b.party)];
    const num = String(p?.phone || "").replace(/\D/g, "");
    window.open(`https://wa.me/${num.length === 10 ? "91" + num : num}?text=${encodeURIComponent(text)}`, "_blank", "noopener");
  }

  function renderBills() {
    const list = $("#bill-list"); if (!list) return;
    const q = keyOf($("#bill-search")?.value);
    const bills = (db().bills || []).filter((b) => !q || keyOf(b.party).includes(q) || b.no.toLowerCase().includes(q));
    list.innerHTML = bills.map((b) => `
      <li class="party-row bill-row ${b.status === "cancelled" ? "cancelled" : ""}" data-bill="${esc(b.id)}">
        <span class="avatar">${b.kind === "estimate" ? "E" : "₹"}</span>
        <div class="grow"><div class="party-name">${esc(b.no)} · ${esc(b.party || tr("Cash grahak"))}</div>
          <div class="party-sub">${esc(new Date(b.t).toLocaleDateString("en-IN"))} · ${esc(tr(b.kind === "estimate" ? "Estimate" : b.mode === "credit" ? "Udhaar" : b.mode === "upi" ? "UPI" : "Cash"))}${b.status === "cancelled" ? " · " + esc(tr("Cancelled")) : ""}</div></div>
        <span class="amt">${inr(b.total)}</span>
        <div class="bill-actions">
          <a class="ghost small-btn" href="bill.html?id=${encodeURIComponent(b.id)}" target="_blank" rel="noopener">PDF</a>
          <button class="ghost small-btn" data-act="share">WhatsApp</button>
          ${b.kind === "estimate" && b.status !== "cancelled" ? `<button class="ghost small-btn" data-act="convert">${esc(tr("Bill banao"))}</button>` : ""}
          ${b.status !== "cancelled" ? `<button class="ghost small-btn danger" data-act="cancel">${esc(tr("Cancel"))}</button>` : ""}
        </div>
      </li>`).join("") || `<li class="muted">${esc(tr("Abhi koi bill nahi."))}</li>`;
    const month = (db().bills || []).filter((b) => b.kind === "invoice" && b.status !== "cancelled" && b.t >= new Date(new Date().getFullYear(), new Date().getMonth(), 1).getTime());
    $("#bill-kpi").innerHTML = `<div class="kpi"><span class="lbl">${esc(tr("Is mahine ki bikri"))}</span><strong>${inr(month.reduce((s, b) => s + b.total, 0))}</strong></div>
      <div class="kpi"><span class="lbl">${esc(tr("Is mahine GST"))}</span><strong>${inr(month.reduce((s, b) => s + b.cgst + b.sgst + b.igst, 0))}</strong></div>
      <div class="kpi"><span class="lbl">${esc(tr("Bills"))}</span><strong>${month.length}</strong></div>`;
  }

  // ---------- UPI ----------
  function upiLink(amount, note) {
    const u = db().shop.upi; if (!u) return "";
    const p = new URLSearchParams({ pa: u, pn: db().shop.name || "Shop", am: String(Math.max(0, Math.round(amount))), cu: "INR", tn: String(note || "").slice(0, 40) });
    return `upi://pay?${p.toString()}`;
  }

  // ---------- Cashbook ----------
  let cashDay = iso(Date.now());
  function renderCash() {
    const el = $("#cash-list"); if (!el) return;
    const all = (db().cash || []).slice().sort((a, b) => a.t - b.t);
    const d0 = dayStart(cashDay), d1 = d0 + DAY;
    const signed = (c) => (c.dir === "in" ? c.amount : -c.amount);
    const opening = all.filter((c) => c.t < d0).reduce((s, c) => s + signed(c), 0);
    const today = all.filter((c) => c.t >= d0 && c.t < d1);
    const cin = today.filter((c) => c.dir === "in").reduce((s, c) => s + c.amount, 0);
    const cout = today.filter((c) => c.dir === "out").reduce((s, c) => s + c.amount, 0);
    $("#cash-day").value = cashDay;
    $("#cash-kpi").innerHTML = [["Opening", opening, ""], ["Aaya (In)", cin, "pay"], ["Gaya (Out)", cout, "recv"], ["Closing", opening + cin - cout, ""]]
      .map(([l, v, c]) => `<div class="kpi"><span class="lbl">${esc(tr(l))}</span><strong class="${c}">${inr(r2(v))}</strong></div>`).join("");
    el.innerHTML = today.slice().reverse().map((c) => `
      <li class="party-row"><span class="avatar">${c.dir === "in" ? "↓" : "↑"}</span>
        <div class="grow"><div class="party-name">${esc(c.note || tr(c.dir === "in" ? "Cash aaya" : "Cash gaya"))}</div>
        <div class="party-sub">${new Date(c.t).toLocaleTimeString("en-IN", { hour: "2-digit", minute: "2-digit" })}${c.mode === "upi" ? " · UPI" : ""}${c.category ? " · " + esc(tr("Kharcha")) + ": " + esc(c.category) : ""}</div></div>
        <span class="amt ${c.dir === "in" ? "pay" : "recv"}">${c.dir === "in" ? "+" : "−"}${inr(c.amount)}</span>
        ${c.ref ? "" : `<button class="icon-btn del" data-cash="${esc(c.id)}" aria-label="Delete">✕</button>`}
      </li>`).join("") || `<li class="muted">${esc(tr("Is din koi entry nahi."))}</li>`;
  }
  function addCash(dir) {
    const amount = Number($("#cf-amt").value);
    if (!(amount > 0)) return toast(tr("Rakam likho"));
    const now = Date.now();
    const t = cashDay === iso(now) ? now : dayStart(cashDay) + 12 * 3600e3;
    const category = dir === "out" ? $("#cf-cat").value : "";
    Munshi.update((x) => { x.cash = x.cash || []; x.cash.push({ id: uid(), t, dir, amount, note: $("#cf-note").value.trim() || category, mode: $("#cf-mode").value, category }); });
    $("#cf-amt").value = ""; $("#cf-note").value = ""; $("#cf-cat").value = "";
    renderCash();
  }

  // ---------- Reports for any date range ----------
  function setRange(kind) {
    const now = new Date(); let a, b = iso(now);
    if (kind === "today") a = b;
    else if (kind === "week") a = iso(now.getTime() - ((now.getDay() + 6) % 7) * DAY);
    else if (kind === "month") a = iso(new Date(now.getFullYear(), now.getMonth(), 1).getTime());
    else if (kind === "lastmonth") { a = iso(new Date(now.getFullYear(), now.getMonth() - 1, 1).getTime()); b = iso(new Date(now.getFullYear(), now.getMonth(), 0).getTime()); }
    else if (kind === "fy") { const y = now.getMonth() >= 3 ? now.getFullYear() : now.getFullYear() - 1; a = `${y}-04-01`; }
    $("#rr-from").value = a; $("#rr-to").value = b; renderRange();
  }
  function rangeRows() {
    const a = dayStart($("#rr-from").value || iso(Date.now())), b = dayStart($("#rr-to").value || iso(Date.now())) + DAY;
    const rows = [];
    const only = $("#rr-party")?.value || "";
    for (const [k, p] of Object.entries(db().parties)) { if (only && k !== only) continue; for (const e of p.entries) if (e.t >= a && e.t < b) rows.push({ ...e, party: p.name, kind: p.kind }); }
    rows.sort((x, y) => x.t - y.t);
    const bills = (db().bills || []).filter((x) => x.kind === "invoice" && x.status !== "cancelled" && x.t >= a && x.t < b && (!only || keyOf(x.party) === only));
    const cash = only ? [] : (db().cash || []).filter((c) => c.t >= a && c.t < b);
    return { rows, bills, cash, a, b };
  }
  function renderRange() {
    const el = $("#rr-summary"); if (!el) return;
    const { rows, bills, cash } = rangeRows();
    const sel = $("#rr-party");
    if (sel && sel.options.length - 1 !== Object.keys(db().parties).length) {
      const cur = sel.value;
      sel.innerHTML = `<option value="">${esc(tr("Sab grahak, sab entries"))}</option>` + Object.entries(db().parties).sort((x, y) => x[1].name.localeCompare(y[1].name))
        .map(([k, p]) => `<option value="${esc(k)}">${esc(p.name)}${p.kind === "supplier" ? " (supplier)" : ""}</option>`).join("");
      sel.value = cur;
    }
    const s = (f) => rows.filter(f).reduce((t, e) => t + e.amount, 0);
    const cust = (e) => e.kind !== "supplier";
    const items = [
      ["Udhaar diya", s((e) => cust(e) && e.delta > 0 && e.type !== "import_khata"), "recv"],
      ["Paise mile", s((e) => cust(e) && e.delta < 0), "pay"],
      ["Maal liya", s((e) => e.type === "add_purchase"), ""],
      ["Supplier ko diya", s((e) => e.type === "make_payment" || (e.kind === "supplier" && e.type === "gave")), ""],
      ["Bikri (bills)", bills.reduce((t, x) => t + x.total, 0), ""],
      ["GST (bills)", bills.reduce((t, x) => t + x.cgst + x.sgst + x.igst, 0), ""],
      ["Kharcha", cash.filter((c) => c.dir === "out" && c.category).reduce((t, c) => t + c.amount, 0), "recv"],
    ];
    el.innerHTML = items.map(([l, v, c]) => `<div class="kpi"><span class="lbl">${esc(tr(l))}</span><strong class="${c}">${inr(r2(v))}</strong></div>`).join("");
    $("#rr-table tbody").innerHTML = rows.slice(-200).reverse().map((e) => `<tr><td>${new Date(e.t).toLocaleDateString("en-IN")}</td><td>${esc(e.party)}</td><td>${esc(tr(window.MunshiApp.LABEL[e.type] || e.type))}</td><td class="r recv">${e.delta > 0 ? inr(e.delta) : ""}</td><td class="r pay">${e.delta < 0 ? inr(-e.delta) : ""}</td></tr>`).join("")
      || `<tr><td colspan="5" class="muted">${esc(tr("Is samay mein koi entry nahi."))}</td></tr>`;
  }
  function csv(name, rows) {
    const body = rows.map((r) => r.map((c) => `"${String(c ?? "").replace(/"/g, '""')}"`).join(",")).join("\n");
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob(["﻿" + body], { type: "text/csv" }));
    a.download = name; a.click();
  }
  function exportRange() {
    const { rows, bills } = rangeRows(), from = $("#rr-from").value, to = $("#rr-to").value;
    csv(`munshi-report-${from}-to-${to}.csv`, [["Date", "Party", "Type", "Entry", "Gave (₹)", "Got (₹)", "Item", "Qty", "Note"],
      ...rows.map((e) => [iso(e.t), e.party, e.kind, window.MunshiApp.LABEL[e.type] || e.type, e.delta > 0 ? e.delta : "", e.delta < 0 ? -e.delta : "", e.item, e.qty || "", e.note])]);
    if (bills.length) {
      // GSTR-1 style sales register for the CA.
      csv(`munshi-sales-register-${from}-to-${to}.csv`, [["Invoice no", "Date", "Buyer", "Buyer GSTIN", "Place of supply", "Taxable value", "CGST", "SGST", "IGST", "Invoice value"],
        ...bills.map((b) => [b.no, iso(b.t), b.party, b.partyGstin, (stateOf(b.partyGstin) || stateOf(db().shop.gstin)), b.taxable, b.cgst, b.sgst, b.igst, b.total])]);
    }
  }

  // ---------- Contacts picker (Chrome on Android) ----------
  async function pickContact() {
    try {
      const [c] = await navigator.contacts.select(["name", "tel"], { multiple: false });
      if (!c) return;
      $("#ap-name").value = (c.name && c.name[0]) || $("#ap-name").value;
      const tel = (c.tel && c.tel[0]) || "";
      $("#ap-phone").value = tel.replace(/[^\d]/g, "").slice(-10);
    } catch { /* cancelled */ }
  }

  // ---------- CSV import (from Excel: Save As → CSV) ----------
  function parseCsv(text) {
    const rows = []; let row = [], cell = "", q = false;
    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      if (q) { if (ch === '"') { if (text[i + 1] === '"') { cell += '"'; i++; } else q = false; } else cell += ch; }
      else if (ch === '"') q = true;
      else if (ch === "," || ch === ";" || ch === "\t") { row.push(cell); cell = ""; }
      else if (ch === "\n" || ch === "\r") { if (ch === "\r" && text[i + 1] === "\n") i++; row.push(cell); rows.push(row); row = []; cell = ""; }
      else cell += ch;
    }
    if (cell || row.length) { row.push(cell); rows.push(row); }
    return rows.filter((r) => r.some((c) => c.trim()));
  }
  async function importCsv(file) {
    const rows = parseCsv((await file.text()).replace(/^﻿/, ""));
    if (!rows.length) return toast(tr("File khaali hai"));
    const head = rows[0].map((h) => h.toLowerCase());
    const hasHead = head.some((h) => /name|naam|phone|mobile|balance|baaki/.test(h));
    const col = (re, d) => { const i = head.findIndex((h) => re.test(h)); return hasHead && i >= 0 ? i : d; };
    const ci = { name: col(/name|naam/, 0), phone: col(/phone|mobile/, 1), bal: col(/balance|baaki|amount|due/, 2), kind: col(/type|kind/, -1) };
    let added = 0, skipped = 0;
    Munshi.update((x) => {
      for (const r of rows.slice(hasHead ? 1 : 0)) {
        const name = (r[ci.name] || "").trim(); if (!name) { skipped++; continue; }
        const k = keyOf(name);
        if (x.parties[k]) { skipped++; continue; }
        const supplier = ci.kind >= 0 && /supp/i.test(r[ci.kind] || "");
        const bal = Number(String(r[ci.bal] || "").replace(/[^\d.-]/g, "")) || 0;
        x.parties[k] = { name, phone: String(r[ci.phone] || "").replace(/\D/g, "").slice(-10), kind: supplier ? "supplier" : "customer", balance: 0, entries: [], created: Date.now() };
        if (bal) window.MunshiApp.apply({ type: "import_khata", party: name, amount: supplier ? -Math.abs(bal) : bal, note: "Import" }, "import");
        added++;
      }
    });
    toast(`${added} ${tr("jode gaye")}${skipped ? `, ${skipped} ${tr("chhode (pehle se ya khaali)")}` : ""}`);
  }

  // ---------- Wire up ----------
  function init() {
    $("#item-form")?.addEventListener("submit", saveItem);
    $("#it-cancel")?.addEventListener("click", () => ($("#item-dialog").hidden = true));
    $("#btn-new-item")?.addEventListener("click", () => editItem(""));
    $("#btn-new-bill")?.addEventListener("click", () => newBill("invoice"));
    $("#btn-new-estimate")?.addEventListener("click", () => newBill("estimate"));
    $("#bill-form")?.addEventListener("submit", saveBill);
    $("#bl-cancel")?.addEventListener("click", () => ($("#bill-dialog").hidden = true));
    $("#bl-add-line")?.addEventListener("click", () => { draft.lines.push(blankLine()); renderLines(); });
    $("#bl-lines")?.addEventListener("input", onLineInput);
    $("#bl-lines")?.addEventListener("click", (e) => { const i = e.target.dataset.del; if (i != null) { draft.lines.splice(Number(i), 1); if (!draft.lines.length) draft.lines.push(blankLine()); renderLines(); } });
    $("#bl-party")?.addEventListener("change", () => { const p = db().parties[keyOf($("#bl-party").value)]; if (p?.gstin) $("#bl-gstin").value = p.gstin; });
    $("#bill-search")?.addEventListener("input", renderBills);
    $("#bill-list")?.addEventListener("click", (e) => {
      const li = e.target.closest("[data-bill]"), act = e.target.dataset.act; if (!li || !act) return;
      const b = db().bills.find((x) => x.id === li.dataset.bill);
      if (act === "share") shareBill(b);
      if (act === "cancel") cancelBill(b.id);
      if (act === "convert") { const copy = { ...b, id: uid(), no: undefined, mode: "credit" }; delete copy.no; newBill("invoice", copy); }
    });
    $("#cash-day")?.addEventListener("change", (e) => { cashDay = e.target.value || iso(Date.now()); renderCash(); });
    $("#cf-in")?.addEventListener("click", () => addCash("in"));
    $("#cf-out")?.addEventListener("click", () => addCash("out"));
    $("#cash-list")?.addEventListener("click", (e) => {
      const id = e.target.dataset.cash; if (!id || !confirm(tr("Yeh entry delete karein?"))) return;
      Munshi.update((x) => { x.cash = x.cash.filter((c) => c.id !== id); }); renderCash();
    });
    document.querySelectorAll("[data-range]").forEach((b) => b.addEventListener("click", () => setRange(b.dataset.range)));
    $("#rr-from")?.addEventListener("change", renderRange); $("#rr-to")?.addEventListener("change", renderRange);
    $("#rr-excel")?.addEventListener("click", exportRange);
    $("#rr-party")?.addEventListener("change", renderRange);
    $("#rr-cash")?.addEventListener("click", () => {
      const all = (db().cash || []).slice().sort((x, y) => x.t - y.t);
      const a = dayStart($("#rr-from").value), b = dayStart($("#rr-to").value) + DAY;
      let bal = all.filter((c) => c.t < a).reduce((s, c) => s + (c.dir === "in" ? c.amount : -c.amount), 0);
      csv(`munshi-cashbook-${$("#rr-from").value}-to-${$("#rr-to").value}.csv`, [["Date", "Time", "In (₹)", "Out (₹)", "Mode", "Category", "Note", "Balance (₹)"], ["", "", "", "", "", "", "Opening", r2(bal)],
        ...all.filter((c) => c.t >= a && c.t < b).map((c) => { bal += c.dir === "in" ? c.amount : -c.amount; return [iso(c.t), new Date(c.t).toLocaleTimeString("en-IN"), c.dir === "in" ? c.amount : "", c.dir === "out" ? c.amount : "", c.mode || "cash", c.category || "", c.note, r2(bal)]; })]);
    });
    $("#bin-list")?.addEventListener("click", (e) => {
      const i = e.target.dataset.restore; if (i == null) return;
      Munshi.update((x) => {
        const it = x.bin[Number(i)]; if (!it) return;
        const p = x.parties[it.pk] || (x.parties[it.pk] = { name: it.party, phone: "", kind: "customer", balance: 0, entries: [], created: Date.now() });
        const e2 = { ...it.entry, id: uid() }; // new id: the old one stays deleted on every device
        p.entries.push(e2); p.entries.sort((m, n) => m.t - n.t);
        p.balance = r2(p.entries.reduce((s2, z) => s2 + (z.delta || 0), 0));
        if (e2.stock && x.items[e2.stock.key]) x.items[e2.stock.key].qty = r2(x.items[e2.stock.key].qty + e2.stock.delta);
        x.bin.splice(Number(i), 1);
      });
      toast(tr("Entry wapas aa gayi ✓"));
    });
    $("#rr-pdf")?.addEventListener("click", () => { document.body.classList.add("print-report"); window.print(); setTimeout(() => document.body.classList.remove("print-report"), 500); });
    if ("contacts" in navigator && "ContactsManager" in window) { const b = $("#ap-contacts"); if (b) { b.hidden = false; b.addEventListener("click", pickContact); } }
    $("#import-file")?.addEventListener("change", async (e) => { const f = e.target.files[0]; e.target.value = ""; if (f) await importCsv(f); });
    $("#gst-rates") && ($("#gst-rates").innerHTML = GST_RATES.map((r) => `<option value="${r}">`).join(""));
    setRange("month");
    document.addEventListener("munshi:render", () => { renderBills(); renderCash(); renderRange(); renderBin(); });
    renderBills(); renderCash();
  }

  function renderBin() {
    const el = $("#bin-list"); if (!el) return;
    const bin = db().bin || [];
    el.innerHTML = bin.slice(0, 30).map((b, i) => `<li class="party-row"><div class="grow"><div class="party-name">${esc(b.party)} · ${esc(tr(window.MunshiApp.LABEL[b.entry.type] || b.entry.type))} ${inr(Math.abs(b.entry.delta || b.entry.amount))}</div>
      <div class="party-sub">${esc(tr("Delete kiya"))}: ${new Date(b.at).toLocaleString("en-IN")}</div></div><button class="ghost small-btn" data-restore="${i}">${esc(tr("Wapas lao"))}</button></li>`).join("")
      || `<li class="muted">${esc(tr("Recycle bin khaali hai."))}</li>`;
  }

  window.MunshiBiz = { editItem, upiLink, computeBill, fy, nextNo };
  init();
})();
