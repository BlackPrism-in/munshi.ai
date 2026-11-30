/* Munshi PWA: voice + photo + text -> confirmed ledger entries.
   Ledger is local-first (on the device). The server only runs the AI step. */
(() => {
  "use strict";
  const $ = (s) => document.querySelector(s);
  const $$ = (s) => [...document.querySelectorAll(s)];
  const STORE_KEY = "munshi.v1";
  const fmt = (n) => "₹" + Math.round(Math.abs(Number(n) || 0)).toLocaleString("en-IN");
  const keyOf = (name) => String(name || "").trim().toLowerCase().replace(/\s+/g, " ");
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  // ---------- Store ----------
  const blank = () => ({ parties: {}, items: {}, log: [], bench: [] });
  let db = load();
  function load() {
    try { return { ...blank(), ...JSON.parse(localStorage.getItem(STORE_KEY) || "{}") }; }
    catch { return blank(); }
  }
  function save() {
    try { localStorage.setItem(STORE_KEY, JSON.stringify(db)); }
    catch { toast("Phone storage full — export your khata."); }
  }

  const LABEL = {
    add_credit: "Udhaar", record_payment: "Payment mila", make_payment: "Supplier ko diya",
    add_purchase: "Kharida (bill)", update_stock: "Stock", import_khata: "Purana khata", query_balance: "Sawaal",
  };

  function party(name) {
    const k = keyOf(name);
    if (!k) return null;
    if (!db.parties[k]) db.parties[k] = { name: String(name).trim(), phone: "", balance: 0, entries: [] };
    return db.parties[k];
  }
  function stock(item, unit, delta) {
    const k = keyOf(item);
    if (!k || !delta) return;
    const it = db.items[k] || (db.items[k] = { name: String(item).trim(), unit: unit || "", qty: 0 });
    if (unit && !it.unit) it.unit = unit;
    it.qty = Math.round((it.qty + delta) * 1000) / 1000;
  }

  function apply(a, source) {
    const amt = Math.abs(Number(a.amount) || 0);
    const qty = Number(a.qty) || 0;
    const p = a.party ? party(a.party) : null;
    let delta = 0;
    switch (a.type) {
      case "add_credit": delta = amt; if (a.item && qty) stock(a.item, a.unit, -Math.abs(qty)); break;
      case "record_payment": delta = -amt; break;
      case "make_payment": delta = amt; break;
      case "add_purchase": delta = -amt; break;
      case "import_khata": delta = Number(a.amount) || 0; break;
      case "update_stock": stock(a.item, a.unit, qty); break;
      default: return;
    }
    const t = Date.now();
    if (p && (delta || a.type === "update_stock" || a.type === "add_purchase")) {
      p.balance = Math.round((p.balance + delta) * 100) / 100;
      p.entries.unshift({ t, type: a.type, amount: amt, item: a.item || "", qty, unit: a.unit || "", due: a.due_date || "", note: a.note || "" });
    }
    db.log.unshift({ t, ...a, source });
    db.log = db.log.slice(0, 1000);
  }

  // ---------- Render ----------
  function render() {
    let recv = 0, pay = 0;
    for (const p of Object.values(db.parties)) { if (p.balance > 0) recv += p.balance; else pay -= p.balance; }
    $("#tot-recv").textContent = fmt(recv);
    $("#tot-pay").textContent = fmt(pay);

    const q = keyOf($("#search").value);
    const parties = Object.entries(db.parties)
      .filter(([k]) => !q || k.includes(q))
      .sort((a, b) => Math.abs(b[1].balance) - Math.abs(a[1].balance));
    $("#party-list").innerHTML = parties.map(([k, p]) => {
      const cls = p.balance > 0 ? "recv" : p.balance < 0 ? "pay" : "";
      const what = p.balance > 0 ? "lene hain" : p.balance < 0 ? "dene hain" : "hisaab saaf";
      const last = p.entries[0];
      const due = p.entries.find((e) => e.due && e.type === "add_credit")?.due;
      return `<li data-k="${esc(k)}">
        <div class="party-head">
          <div><div class="party-name">${esc(p.name)}</div>
            <div class="party-sub">${last ? esc(LABEL[last.type]) + " · " + new Date(last.t).toLocaleDateString("en-IN") : ""}${due ? " · due " + esc(due) : ""}</div></div>
          <div class="amt ${cls}">${fmt(p.balance)} <span class="party-sub">${what}</span></div>
        </div>
        <div class="party-body">
          ${p.entries.slice(0, 12).map((e) => `<div class="entry"><span>${esc(LABEL[e.type] || e.type)}${e.item ? " · " + esc(e.item) + (e.qty ? " " + esc(Math.abs(e.qty)) + " " + esc(e.unit) : "") : ""}</span><span>${e.amount ? fmt(e.amount) : ""}</span></div>`).join("")}
          <div class="row gap party-actions">
            <input class="phone" inputmode="tel" placeholder="WhatsApp number" value="${esc(p.phone)}" aria-label="Phone for ${esc(p.name)}">
            ${p.balance > 0 ? `<a class="wa" target="_blank" rel="noopener" href="${waLink(p)}">WhatsApp reminder</a>` : ""}
          </div>
        </div>
      </li>`;
    }).join("");
    $("#empty-khata").hidden = parties.length > 0 || !!q;

    const items = Object.values(db.items).sort((a, b) => a.name.localeCompare(b.name));
    $("#stock-list").innerHTML = items.map((i) =>
      `<li><div class="party-head"><span class="party-name">${esc(i.name)}</span><span class="amt ${i.qty < 5 ? "recv" : ""}">${esc(i.qty)} ${esc(i.unit)}${i.qty < 5 ? " · kam hai" : ""}</span></div></li>`).join("");
    $("#empty-stock").hidden = items.length > 0;

    $("#log-list").innerHTML = db.log.slice(0, 100).map((l) =>
      `<li><b>${esc(LABEL[l.type] || l.type)}</b> · ${esc(l.party || "")} ${l.amount ? fmt(l.amount) : ""} ${l.item ? "· " + esc(l.item) + " " + esc(l.qty || "") + " " + esc(l.unit || "") : ""}
       <div class="party-sub">${new Date(l.t).toLocaleString("en-IN")} · via ${esc(l.source)}</div></li>`).join("");
    renderBench();
  }

  function waLink(p) {
    const msg = `Namaste ${p.name}, aapka ${fmt(p.balance)} baaki hai. Kripya jaldi jama karein. Dhanyavaad! — sent via Munshi`;
    const num = String(p.phone || "").replace(/\D/g, "");
    const to = num.length === 10 ? "91" + num : num;
    return `https://wa.me/${to}?text=${encodeURIComponent(msg)}`;
  }

  $("#party-list").addEventListener("click", (e) => {
    const li = e.target.closest("li");
    if (!li || e.target.closest(".party-body")) return;
    li.classList.toggle("open");
  });
  $("#party-list").addEventListener("change", (e) => {
    if (!e.target.classList.contains("phone")) return;
    const k = e.target.closest("li").dataset.k;
    db.parties[k].phone = e.target.value.trim();
    save(); render();
    $(`#party-list li[data-k="${CSS.escape(k)}"]`)?.classList.add("open");
  });
  $("#search").addEventListener("input", render);
  $$(".tabs button").forEach((b) => b.addEventListener("click", () => {
    $$(".tabs button").forEach((x) => x.classList.toggle("active", x === b));
    $$(".tab").forEach((t) => t.classList.toggle("active", t.id === "tab-" + b.dataset.tab));
  }));

  // ---------- UI helpers ----------
  let toastTimer;
  function toast(msg) {
    const t = $("#toast"); t.textContent = msg; t.hidden = false;
    clearTimeout(toastTimer); toastTimer = setTimeout(() => (t.hidden = true), 3200);
  }
  const status = (s) => ($("#status").textContent = s);
  function speak(text) {
    if (!("speechSynthesis" in window) || !text) return;
    speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    const voices = speechSynthesis.getVoices();
    u.voice = voices.find((v) => v.lang === "hi-IN") || voices.find((v) => v.lang.startsWith("en-IN")) || null;
    u.lang = u.voice?.lang || "hi-IN";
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
  mic.addEventListener("click", async () => {
    if (mic.classList.contains("rec")) {
      mic.classList.remove("rec");
      const audio = await stopRec();
      if (audio) submit({ audio });
      return;
    }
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
    return {
      parties: Object.values(db.parties).slice(0, 200).map((p) => ({ name: p.name, balance: p.balance })),
      items: Object.values(db.items).slice(0, 200).map((i) => ({ name: i.name, unit: i.unit, qty: i.qty })),
    };
  }
  async function submit({ audio, text = "" }) {
    mic.classList.add("busy");
    status("Munshi samajh raha hai…");
    const source = [audio && "voice", photos.length && "photo", text && "text"].filter(Boolean).join("+");
    try {
      const r = await fetch("api/parse", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ audio, text, images: photos.map(({ mimeType, data }) => ({ mimeType, data })), context: context() }),
      });
      const out = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(out.error || "Server error");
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

  const FIELDS = [["party", "Naam", "text"], ["amount", "₹", "number"], ["item", "Item", "text"], ["qty", "Qty", "number"], ["unit", "Unit", "text"], ["due_date", "Due", "date"]];
  function openSheet() {
    const p = pending;
    $("#sheet-transcript").textContent = p.transcript ? `“${p.transcript}”` : "";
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
    speak(p.answer || p.readback);
  }
  $("#sheet-actions").addEventListener("input", () => { corrections++; });
  function closeSheet() { $("#sheet").hidden = true; pending = null; speechSynthesis?.cancel?.(); }
  $("#sheet-cancel").addEventListener("click", closeSheet);
  $("#sheet-retry").addEventListener("click", () => { corrections++; closeSheet(); mic.click(); });
  $("#sheet-ok").addEventListener("click", () => {
    if (!pending) return;
    let n = 0;
    $$("#sheet-actions li[data-i]").forEach((li) => {
      if (!li.querySelector("input[type=checkbox]").checked) return;
      const a = { ...pending.actions[li.dataset.i] };
      if (a.type === "query_balance") return;
      li.querySelectorAll("input[data-f]").forEach((inp) => { a[inp.dataset.f] = inp.type === "number" ? Number(inp.value) : inp.value; });
      apply(a, pending.source); n++;
    });
    save();
    photos = []; renderPhotos();
    $("#text-input").value = "";
    closeSheet(); render();
    toast(`${n} entry save ho gayi ✓`);
    benchOnSaved("munshi");
  });

  // ---------- Export / sample / reset ----------
  function download(name, rows) {
    const csv = rows.map((r) => r.map((c) => `"${String(c ?? "").replace(/"/g, '""')}"`).join(",")).join("\n");
    const a = document.createElement("a");
    a.href = URL.createObjectURL(new Blob([csv], { type: "text/csv" }));
    a.download = name; a.click();
  }
  $("#btn-export-ledger").addEventListener("click", () =>
    download("munshi-khata.csv", [["time", "type", "party", "amount", "item", "qty", "unit", "due", "source"],
      ...db.log.map((l) => [new Date(l.t).toISOString(), l.type, l.party, l.amount, l.item, l.qty, l.unit, l.due_date, l.source])]));
  $("#btn-reset").addEventListener("click", () => {
    if (!confirm("Saara khata, stock aur test results mit jayenge. Pakka?")) return;
    db = blank(); save(); render();
  });
  $("#btn-sample").addEventListener("click", () => {
    const tomorrow = new Date(Date.now() + 864e5).toISOString().slice(0, 10);
    [
      { type: "import_khata", party: "Sharma ji", amount: 2340 },
      { type: "import_khata", party: "Rekha didi", amount: 780 },
      { type: "import_khata", party: "Thapa ji", amount: 1520 },
      { type: "add_purchase", party: "Gupta Traders", amount: 4860 },
      { type: "update_stock", item: "atta", qty: 50, unit: "kg" },
      { type: "update_stock", item: "chawal", qty: 40, unit: "kg" },
      { type: "update_stock", item: "Parle-G", qty: 24, unit: "packet" },
      { type: "update_stock", item: "sarson tel", qty: 3, unit: "litre" },
      { type: "add_credit", party: "Ramesh", amount: 210, item: "Parle-G", qty: 2, unit: "packet", due_date: tomorrow },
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
  benchShow(); render();
})();
