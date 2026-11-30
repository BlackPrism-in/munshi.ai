/* Printable tax invoice / estimate, read from the khata on this device (same origin). */
(() => {
  "use strict";
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const inr = (n) => "₹" + (Number(n) || 0).toLocaleString("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const el = document.getElementById("bill");
  let db = {};
  try { db = JSON.parse(localStorage.getItem("munshi.v2") || "{}"); } catch { /* ignore */ }
  const id = new URLSearchParams(location.search).get("id");
  const b = (db.bills || []).find((x) => x.id === id);
  const shop = db.shop || {};
  document.getElementById("print").addEventListener("click", () => window.print());
  if (!b) { el.innerHTML = "<p>Bill nahi mila. Isi phone/browser se kholein jahan bill banaya tha.</p>"; return; }

  // Amount in words, Indian system (lakh, crore).
  const ones = ["", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve", "Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen"];
  const tens = ["", "", "Twenty", "Thirty", "Forty", "Fifty", "Sixty", "Seventy", "Eighty", "Ninety"];
  const two = (n) => (n < 20 ? ones[n] : tens[Math.floor(n / 10)] + (n % 10 ? " " + ones[n % 10] : ""));
  const three = (n) => (n >= 100 ? ones[Math.floor(n / 100)] + " Hundred" + (n % 100 ? " " + two(n % 100) : "") : two(n));
  function words(n) {
    n = Math.round(n);
    if (n === 0) return "Zero";
    const parts = [];
    const crore = Math.floor(n / 1e7); n %= 1e7;
    const lakh = Math.floor(n / 1e5); n %= 1e5;
    const thousand = Math.floor(n / 1e3); n %= 1e3;
    if (crore) parts.push(words(crore) + " Crore");
    if (lakh) parts.push(two(lakh) + " Lakh");
    if (thousand) parts.push(two(thousand) + " Thousand");
    if (n) parts.push(three(n));
    return parts.join(" ");
  }

  const STATES = { "01": "Jammu & Kashmir", "02": "Himachal Pradesh", "03": "Punjab", "04": "Chandigarh", "05": "Uttarakhand", "06": "Haryana", "07": "Delhi", "08": "Rajasthan", "09": "Uttar Pradesh", "10": "Bihar", "11": "Sikkim", "12": "Arunachal Pradesh", "13": "Nagaland", "14": "Manipur", "15": "Mizoram", "16": "Tripura", "17": "Meghalaya", "18": "Assam", "19": "West Bengal", "20": "Jharkhand", "21": "Odisha", "22": "Chhattisgarh", "23": "Madhya Pradesh", "24": "Gujarat", "26": "Dadra & Nagar Haveli and Daman & Diu", "27": "Maharashtra", "29": "Karnataka", "30": "Goa", "31": "Lakshadweep", "32": "Kerala", "33": "Tamil Nadu", "34": "Puducherry", "35": "Andaman & Nicobar", "36": "Telangana", "37": "Andhra Pradesh", "38": "Ladakh" };
  const isInvoice = b.kind === "invoice";
  const title = !isInvoice ? "ESTIMATE" : b.gstOn ? "TAX INVOICE" : "BILL OF SUPPLY";
  const pos = (b.partyGstin || shop.gstin || "").slice(0, 2);
  const upi = shop.upi && isInvoice && b.mode !== "cash" && b.mode !== "upi"
    ? `upi://pay?${new URLSearchParams({ pa: shop.upi, pn: shop.name || "Shop", am: String(Math.round(b.total)), cu: "INR", tn: b.no }).toString()}` : "";
  let qrSvg = "";
  if (upi && window.qrcode) { const q = qrcode(0, "M"); q.addData(upi); q.make(); qrSvg = q.createSvgTag({ cellSize: 3, margin: 2 }); }

  el.innerHTML = `
    <header class="head">
      <div><h1>${esc(shop.name || "Munshi")}</h1>
        <div>${esc(shop.owner || "")}${shop.phone ? " · " + esc(shop.phone) : ""}</div>
        ${shop.gstin ? `<div>GSTIN: <b>${esc(shop.gstin)}</b>${shop.state ? " · " + esc(shop.state) : ""}</div>` : ""}</div>
      <div class="meta"><h2>${title}</h2>
        <div>No: <b>${esc(b.no)}</b></div>
        <div>Date: ${new Date(b.t).toLocaleDateString("en-IN")}</div>
        ${b.status === "cancelled" ? '<div class="void">CANCELLED</div>' : ""}</div>
    </header>
    <section class="party">
      <div class="lbl">Bill to</div>
      <div><b>${esc(b.party || "Cash customer")}</b></div>
      ${b.partyGstin ? `<div>GSTIN: ${esc(b.partyGstin)}</div>` : ""}
      ${b.gstOn ? `<div>Place of supply: ${esc(pos)}${STATES[pos] ? "-" + esc(STATES[pos]) : ""}</div>` : ""}
    </section>
    <table class="lines">
      <thead><tr><th>#</th><th>Item</th>${b.gstOn ? "<th>HSN</th>" : ""}<th class="r">Qty</th><th class="r">Rate</th>${b.gstOn ? '<th class="r">GST %</th>' : ""}<th class="r">Taxable</th>${b.gstOn ? '<th class="r">Tax</th>' : ""}</tr></thead>
      <tbody>${b.lines.map((l, i) => `<tr><td>${i + 1}</td><td>${esc(l.name)}</td>${b.gstOn ? `<td>${esc(l.hsn || "")}</td>` : ""}<td class="r">${esc(l.qty)} ${esc(l.unit || "")}</td><td class="r">${inr(l.rate)}</td>${b.gstOn ? `<td class="r">${esc(l.gstRate)}%</td>` : ""}<td class="r">${inr(l.amount)}</td>${b.gstOn ? `<td class="r">${inr(l.tax)}</td>` : ""}</tr>`).join("")}</tbody>
    </table>
    <section class="totals">
      <div><span>Taxable value</span><b>${inr(b.taxable)}</b></div>
      ${b.gstOn ? (b.inter ? `<div><span>IGST</span><b>${inr(b.igst)}</b></div>` : `<div><span>CGST</span><b>${inr(b.cgst)}</b></div><div><span>SGST</span><b>${inr(b.sgst)}</b></div>`) : ""}
      ${b.roundOff ? `<div><span>Round off</span><b>${inr(b.roundOff)}</b></div>` : ""}
      <div class="grand"><span>Total</span><b>${inr(b.total)}</b></div>
      <div class="words">Rupees ${words(b.total)} Only</div>
    </section>
    <footer class="foot">
      ${qrSvg ? `<div class="qr">${qrSvg}<div>UPI: ${esc(shop.upi)}<br>Scan to pay ${inr(b.total)}</div></div>` : ""}
      <div class="sign">${b.note ? `<p>${esc(b.note)}</p>` : ""}${b.gstOn && !b.partyGstin ? "" : ""}<p class="muted">Computer-generated ${isInvoice ? "invoice" : "estimate"} · Munshi</p><p>For ${esc(shop.name || "")}<br><br>Authorised signatory</p></div>
    </footer>`;
  document.title = `${b.no} — ${shop.name || "Munshi"}`;
})();
