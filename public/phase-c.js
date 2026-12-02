/* Munshi Phase C — what Khatabook doesn't do:
   shop figures for voice questions, smart collections (who to remind today, when, in their language),
   voice orders -> estimates, credit limits with owner approval on WhatsApp, GSTR-1 and purchase-GST (ITC) exports. */
(() => {
  "use strict";
  const $ = (s) => document.querySelector(s);
  const tr = (s, l) => (window.I18N ? I18N.tr(s, l) : s);
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const keyOf = (n) => String(n || "").trim().toLowerCase().replace(/\s+/g, " ");
  const r2 = (n) => Math.round((Number(n) || 0) * 100) / 100;
  const inr = (n) => "₹" + (Number(n) || 0).toLocaleString("en-IN", { maximumFractionDigits: 2 });
  const iso = (t) => { const d = new Date(t); return new Date(d - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 10); };
  const DAY = 864e5;
  const db = () => Munshi.db;
  const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
  const stateOf = (g) => (/^\d{2}/.test(g || "") ? String(g).slice(0, 2) : "");

  // ---------- Shop figures (sent with every AI call so voice questions get real answers) ----------
  function periods(now = new Date()) {
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const week = today - ((now.getDay() + 6) % 7) * DAY;
    const month = new Date(now.getFullYear(), now.getMonth(), 1).getTime();
    const lastMonth = new Date(now.getFullYear(), now.getMonth() - 1, 1).getTime();
    return { today: [today, Infinity], week: [week, Infinity], month: [month, Infinity], last_month: [lastMonth, month] };
  }
  function stats() {
    const d = db(), out = {};
    const entries = Object.values(d.parties).flatMap((p) => p.entries.map((e) => ({ ...e, kind: p.kind })));
    for (const [name, [a, b]] of Object.entries(periods())) {
      const inP = (t) => t >= a && t < b;
      const es = entries.filter((e) => inP(e.t));
      const bills = (d.bills || []).filter((x) => x.kind === "invoice" && x.status !== "cancelled" && inP(x.t));
      const cash = (d.cash || []).filter((c) => inP(c.t));
      out[name] = {
        received: r2(es.filter((e) => e.kind !== "supplier" && e.delta < 0).reduce((s, e) => s + e.amount, 0)),
        credit: r2(es.filter((e) => e.kind !== "supplier" && e.delta > 0 && e.type !== "import_khata").reduce((s, e) => s + e.amount, 0)),
        sales_bills: r2(bills.reduce((s, x) => s + x.total, 0)),
        gst_collected: r2(bills.reduce((s, x) => s + x.cgst + x.sgst + x.igst, 0)),
        purchases: r2(es.filter((e) => e.type === "add_purchase").reduce((s, e) => s + e.amount, 0)),
        expenses: r2(cash.filter((c) => c.dir === "out" && c.category).reduce((s, c) => s + c.amount, 0)),
        cash_in: r2(cash.filter((c) => c.dir === "in").reduce((s, c) => s + c.amount, 0)),
      };
    }
    const ps = Object.values(d.parties);
    out.to_collect = r2(ps.filter((p) => p.kind !== "supplier" && p.balance > 0).reduce((s, p) => s + p.balance, 0));
    out.to_pay = r2(ps.filter((p) => p.balance < 0).reduce((s, p) => s - p.balance, 0));
    out.top_dues = ps.filter((p) => p.kind !== "supplier" && p.balance > 0).sort((a, b) => b.balance - a.balance).slice(0, 5).map((p) => ({ name: p.name, balance: p.balance }));
    out.low_stock = Object.values(d.items).filter((i) => i.qty <= (i.lowAt ?? 5)).slice(0, 10).map((i) => ({ name: i.name, qty: i.qty, unit: i.unit }));
    out.open_orders = (d.bills || []).filter((x) => x.order && x.status === "active").length;
    return out;
  }

  // ---------- Smart collections ----------
  const lastPay = (p) => Math.max(0, ...p.entries.filter((e) => e.delta < 0).map((e) => e.t));
  const dueOf = (p) => p.entries.filter((e) => e.due && e.delta > 0).map((e) => e.due).sort().at(-1) || "";
  function bestHour(p) {
    // The hour this customer usually pays; else the hour most customers pay at this shop.
    const mode = (list) => { const c = {}; for (const e of list) { const h = new Date(e.t).getHours(); c[h] = (c[h] || 0) + 1; } const top = Object.entries(c).sort((a, b) => b[1] - a[1])[0]; return top && top[1] >= 2 ? Number(top[0]) : null; };
    return mode(p.entries.filter((e) => e.delta < 0)) ?? mode(Object.values(db().parties).flatMap((x) => x.entries.filter((e) => e.delta < 0)));
  }
  const hourText = (h) => (h == null ? tr("10–12 baje") : `${h % 12 || 12}${h < 12 ? " AM" : " PM"} ${tr("ke aaspaas")}`);
  function collections(limit = 6) {
    const now = Date.now(), today = iso(now);
    return Object.entries(db().parties)
      .filter(([, p]) => p.kind !== "supplier" && p.balance > 0 && !(p.reminded && now - p.reminded < 2 * DAY))
      .map(([k, p]) => {
        const due = dueOf(p), overdue = !!due && due < today;
        const last = lastPay(p), idle = Math.round((now - (last || p.created || now)) / DAY);
        const over = p.limit > 0 && p.balance > p.limit;
        const score = p.balance * (overdue ? 2 : 1) * (1 + Math.min(idle, 60) / 30) * (over ? 1.5 : 1);
        const why = overdue ? `${tr("due")} ${due}` : over ? tr("Limit se upar") : last && idle < 3 ? tr("Haal hi mein kuch payment aaya") : last ? `${idle} ${tr("din se payment nahi")}` : tr("Abhi tak koi payment nahi");
        return { k, p, score, why, hour: bestHour(p) };
      })
      .sort((a, b) => b.score - a.score).slice(0, limit);
  }
  function renderCollections() {
    const el = $("#d-collect"); if (!el) return;
    const list = collections();
    el.innerHTML = list.map(({ k, p, why, hour }) => `<li class="party-row" data-k="${esc(k)}"><span class="avatar">${esc(p.name.slice(0, 1).toUpperCase())}</span><div class="grow"><div class="party-name">${esc(p.name)}</div>
      <div class="party-sub">${esc(why)} · ⏰ ${esc(hourText(hour))}${p.lang ? ` · ${esc((I18N.langs || {})[p.lang] || p.lang)}` : ""}</div></div>
      <span class="amt recv">${inr(p.balance)}</span><a class="wa" target="_blank" rel="noopener" data-remind="${esc(k)}" href="${esc(window.MunshiApp.waLink(p, window.MunshiApp.waText(p)))}">${esc(tr("Remind"))}</a></li>`).join("");
    $("#d-collect-empty").hidden = list.length > 0;
  }
  function markReminded(k) { Munshi.update((x) => { if (x.parties[k]) x.parties[k].reminded = Date.now(); }); }

  // ---------- Credit limits + owner approval ----------
  function overLimit(names) {
    const seen = new Set();
    return names.map(keyOf).filter((k) => k && !seen.has(k) && seen.add(k)).map((k) => db().parties[k])
      .filter((p) => p && p.limit > 0 && p.balance > p.limit);
  }
  function askApproval(list) {
    if (!list.length) return;
    const lines = list.map((p) => `${p.name}: ${inr(p.balance)} (${tr("limit")} ${inr(p.limit)})`).join("\n");
    if (!confirm(`${tr("Credit limit se upar")}:\n${lines}\n\n${tr("Owner se WhatsApp par approval maangein?")}`)) return;
    const owner = String(db().shop.ownerPhone || db().shop.phone || "").replace(/\D/g, "");
    const text = `${tr("Approval chahiye")} — ${db().shop.name || "Munshi"}\n${lines}\n${tr("Kya udhaar aage dein?")}`;
    window.open(`https://wa.me/${owner.length === 10 ? "91" + owner : owner}?text=${encodeURIComponent(text)}`, "_blank", "noopener");
  }

  // ---------- Voice orders -> estimates (bill later with one tap) ----------
  function saveOrders(actions) {
    const byParty = {};
    for (const a of actions) (byParty[keyOf(a.party)] ||= { party: String(a.party || "").trim(), lines: [] }).lines.push(a);
    const made = [];
    Munshi.update((x) => {
      x.bills = x.bills || [];
      for (const { party, lines } of Object.values(byParty)) {
        const draftLines = lines.map((a) => {
          const it = x.items[keyOf(a.item)] || {};
          const qty = Number(a.qty) || 1;
          const rate = Number(a.rate) || (a.amount && qty ? r2(a.amount / qty) : 0) || Number(it.price) || 0;
          return { name: a.item || "", hsn: it.hsn || "", qty, unit: a.unit || it.unit || "", rate, gstRate: x.shop.gst ? (it.gstRate ?? 5) : 0 };
        });
        const t = Date.now();
        const draft = { id: uid(), kind: "estimate", party, partyGstin: x.parties[keyOf(party)]?.gstin || "", date: iso(t), mode: "credit", note: tr("Order (awaaz se)"), lines: draftLines };
        const bill = { ...draft, t, ...MunshiBiz.computeBill(draft), no: MunshiBiz.nextNo("estimate", t), status: "active", order: true };
        x.bills.unshift(bill);
        made.push(bill);
      }
    });
    return made;
  }

  // ---------- GST exports for the CA ----------
  function range() {
    const a = new Date(($("#rr-from")?.value || iso(Date.now())) + "T00:00:00").getTime();
    const b = new Date(($("#rr-to")?.value || iso(Date.now())) + "T00:00:00").getTime() + DAY;
    return { a, b, from: $("#rr-from")?.value, to: $("#rr-to")?.value };
  }
  const csv = (name, rows) => {
    const body = rows.map((r) => r.map((c) => `"${String(c ?? "").replace(/"/g, '""')}"`).join(",")).join("\n");
    const el = document.createElement("a");
    el.href = URL.createObjectURL(new Blob(["﻿" + body], { type: "text/csv" }));
    el.download = name; el.click();
  };
  const STATE = () => (window.MunshiProfile?.STATES || {});
  const pos = (code) => (code ? `${code}-${STATE()[code] || ""}` : "");

  /** GSTR-1 tables (as in the GST offline tool): B2B invoices, B2CS summary, HSN summary. */
  function gstr1Rows(a, b) {
    const shopState = stateOf(db().shop.gstin);
    const bills = (db().bills || []).filter((x) => x.kind === "invoice" && x.status !== "cancelled" && x.t >= a && x.t < b);
    const b2b = [["GSTIN/UIN of Recipient", "Receiver Name", "Invoice Number", "Invoice date", "Invoice Value", "Place Of Supply", "Reverse Charge", "Invoice Type", "Rate", "Taxable Value", "Integrated Tax", "Central Tax", "State/UT Tax"]];
    const b2cs = {}, hsn = {};
    for (const x of bills) {
      const ps = stateOf(x.partyGstin) || shopState;
      const byRate = {};
      for (const l of x.lines) {
        const r = Number(l.gstRate) || 0;
        const g = (byRate[r] ||= { taxable: 0, tax: 0 });
        g.taxable += l.amount; g.tax += l.tax || 0;
        const hk = `${l.hsn || ""}|${r}`;
        const h = (hsn[hk] ||= { hsn: l.hsn || "", desc: l.name, uqc: (l.unit || "OTH").toUpperCase(), qty: 0, value: 0, taxable: 0, igst: 0, cgst: 0, sgst: 0, rate: r });
        h.qty += Number(l.qty) || 0; h.taxable += l.amount; h.value += l.amount + (l.tax || 0);
        if (x.inter) h.igst += l.tax || 0; else { h.cgst += (l.tax || 0) / 2; h.sgst += (l.tax || 0) / 2; }
      }
      for (const [rate, g] of Object.entries(byRate)) {
        const igst = x.inter ? g.tax : 0, half = x.inter ? 0 : g.tax / 2;
        if (x.partyGstin) {
          b2b.push([x.partyGstin, x.party, x.no, new Date(x.t).toLocaleDateString("en-GB").replace(/\//g, "-"), x.total, pos(ps), "N", "Regular B2B", rate, r2(g.taxable), r2(igst), r2(half), r2(half)]);
        } else {
          const k = `${ps}|${rate}`;
          const s = (b2cs[k] ||= { type: "OE", pos: pos(ps), rate, taxable: 0, igst: 0, cgst: 0, sgst: 0 });
          s.taxable += g.taxable; s.igst += igst; s.cgst += half; s.sgst += half;
        }
      }
    }
    return {
      bills,
      b2b,
      b2cs: [["Type", "Place Of Supply", "Rate", "Taxable Value", "Integrated Tax", "Central Tax", "State/UT Tax"],
        ...Object.values(b2cs).map((s) => [s.type, s.pos, s.rate, r2(s.taxable), r2(s.igst), r2(s.cgst), r2(s.sgst)])],
      hsn: [["HSN", "Description", "UQC", "Total Quantity", "Total Value", "Rate", "Taxable Value", "Integrated Tax", "Central Tax", "State/UT Tax"],
        ...Object.values(hsn).map((h) => [h.hsn, h.desc, h.uqc, h.qty, r2(h.value), h.rate, r2(h.taxable), r2(h.igst), r2(h.cgst), r2(h.sgst)])],
    };
  }
  function exportGstr1() {
    const { a, b, from, to } = range();
    const g = gstr1Rows(a, b);
    if (!g.bills.length) return window.MunshiApp.toast(tr("Is samay mein koi GST bill nahi."));
    csv(`gstr1-b2b-${from}-to-${to}.csv`, g.b2b);
    csv(`gstr1-b2cs-${from}-to-${to}.csv`, g.b2cs);
    csv(`gstr1-hsn-${from}-to-${to}.csv`, g.hsn);
    window.MunshiApp.toast(tr("GSTR-1 ki 3 files download hui (B2B, B2CS, HSN)"));
  }
  /** Purchase register with GST from supplier-bill photos: input tax credit the CA claims in GSTR-3B. */
  function itcRows(a, b) {
    const shopState = stateOf(db().shop.gstin);
    const rows = [["Supplier", "Supplier GSTIN", "Invoice no", "Date", "Invoice value", "Taxable value", "IGST", "CGST", "SGST", "Place of supply"]];
    for (const p of Object.values(db().parties)) for (const e of p.entries) {
      if (e.type !== "add_purchase" || e.t < a || e.t >= b) continue;
      const tax = Number(e.tax) || 0, inter = !!(shopState && stateOf(e.gstin) && stateOf(e.gstin) !== shopState);
      rows.push([p.name, e.gstin || "", e.invoice_no || "", iso(e.t), e.amount, e.taxable || (tax ? r2(e.amount - tax) : ""), inter ? tax : 0, inter ? 0 : r2(tax / 2), inter ? 0 : r2(tax / 2), pos(stateOf(e.gstin) || shopState)]);
    }
    return rows;
  }
  function exportItc() {
    const { a, b, from, to } = range();
    const rows = itcRows(a, b);
    if (rows.length < 2) return window.MunshiApp.toast(tr("Is samay mein koi kharid bill nahi."));
    csv(`munshi-purchase-gst-${from}-to-${to}.csv`, rows);
  }

  function init() {
    $("#rr-gstr1")?.addEventListener("click", exportGstr1);
    $("#rr-itc")?.addEventListener("click", exportItc);
    $("#d-collect")?.addEventListener("click", (e) => {
      const a = e.target.closest("[data-remind]");
      if (a) return markReminded(a.dataset.remind);
    });
    document.addEventListener("munshi:render", renderCollections);
    renderCollections();
  }
  window.MunshiC = { stats, collections, overLimit, askApproval, saveOrders, gstr1Rows, itcRows, markReminded };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init); else init();
})();
