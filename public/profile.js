/* Business setup as a short conversation (same questions as the Android app): Munshi asks one question at a
   time, mostly answered with one tap. Shown after onboarding/login when the profile is incomplete, from the
   dashboard banner and from More -> Business profile. Answers live in db.shop, so they sync and back up.
   The tools picked (features) decide whether Bills and Cashbook show up. */
(() => {
  "use strict";
  const tr = (s) => (window.I18N ? I18N.tr(s) : s);
  const $ = (s) => document.querySelector(s);
  const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const TYPES = [
    ["retailer", "🛒", "Retailer", "Main grahakon ko saaman bechta hoon"],
    ["wholesaler", "📦", "Wholesaler", "Main dukaanon aur grahakon ko bechta hoon"],
    ["manufacturer", "🏭", "Manufacturer", "Main saaman banata aur bechta hoon"],
    ["distributor", "🚚", "Distributor", "Main dukaanon ko maal supply karta hoon"],
    ["services", "🛠️", "Services", "Main grahakon ya businesses ko seva deta hoon"],
    ["others", "🏪", "Others", "Mera business type yahan nahi hai"],
  ];
  const SIZES = [
    ["micro", "🧍", "Sirf main", "Akela chalata hoon"],
    ["small", "👥", "2–10 log", "Chhoti dukaan ya team"],
    ["medium", "🏬", "11–50 log", "Kai counter, godown ya salesman"],
    ["large", "🏢", "50+ log / kai branch", "Distributor, chain ya factory"],
  ];
  const TURNOVER = [["lt40l", "₹40 lakh se kam"], ["40l-1.5cr", "₹40 lakh – 1.5 crore"], ["1.5-5cr", "₹1.5 – 5 crore"], ["gt5cr", "₹5 crore se zyada"], ["", "Pata nahi"]];
  const FEATURES = [["khata", "📒", "Udhaar khata"], ["bills", "🧾", "GST bill banana"], ["stock", "📦", "Stock / maal"], ["cash", "👛", "Cashbook / kharcha"], ["orders", "🚚", "Orders aur credit limit"]];
  const START = [
    ["photo", "📷", "Purane khate ki photo se", "Munshi saare baaki khud padh lega"],
    ["csv", "📄", "Excel / CSV se", "Name, Phone, Balance"],
    ["demo", "🗂️", "Demo dukaan dekho", "Sample data ke saath ghoom kar dekhiye"],
    ["empty", "▶️", "Khali shuru karo", "Pehli entry bolkar karein"],
  ];
  // GSTIN: 2-digit state code, 10-char PAN, entity number, Z, checksum.
  const GSTIN_RE = /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/;
  const STATES = { "01": "Jammu & Kashmir", "02": "Himachal Pradesh", "03": "Punjab", "04": "Chandigarh", "05": "Uttarakhand", "06": "Haryana", "07": "Delhi", "08": "Rajasthan", "09": "Uttar Pradesh", "10": "Bihar", "11": "Sikkim", "12": "Arunachal Pradesh", "13": "Nagaland", "14": "Manipur", "15": "Mizoram", "16": "Tripura", "17": "Meghalaya", "18": "Assam", "19": "West Bengal", "20": "Jharkhand", "21": "Odisha", "22": "Chhattisgarh", "23": "Madhya Pradesh", "24": "Gujarat", "26": "Dadra & Nagar Haveli and Daman & Diu", "27": "Maharashtra", "29": "Karnataka", "30": "Goa", "31": "Lakshadweep", "32": "Kerala", "33": "Tamil Nadu", "34": "Puducherry", "35": "Andaman & Nicobar", "36": "Telangana", "37": "Andhra Pradesh", "38": "Ladakh" };

  // GSTIN check digit (mod-36 algorithm used by GSTN).
  function gstinValid(g) {
    if (!GSTIN_RE.test(g)) return false;
    const cs = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ";
    let sum = 0;
    for (let i = 0; i < 14; i++) {
      const v = cs.indexOf(g[i]) * (i % 2 ? 2 : 1);
      sum += Math.floor(v / 36) + (v % 36);
    }
    return cs[(36 - (sum % 36)) % 36] === g[14];
  }

  const complete = (shop) => !!(shop?.name && shop?.type && (shop.gst === false || (shop.gst && shop.gstin)));
  // Shops set up before the tools question keep everything on.
  const has = (f) => { const fs = Munshi.db.shop?.features; return !Array.isArray(fs) || !fs.length || fs.includes(f); };

  /** Same defaults as the Android app: grow with the business type and size. */
  function defaultFeatures(type, size, gst) {
    const f = ["khata"];
    if (gst || size !== "micro" || ["wholesaler", "distributor", "manufacturer"].includes(type)) f.push("bills");
    if (type !== "services") f.push("stock");
    if (size !== "micro") f.push("cash");
    if (["distributor", "wholesaler"].includes(type) || ["large", "medium"].includes(size)) f.push("orders");
    return f;
  }

  // ---- conversation state ----
  let a = {}, step = 0, editing = false, featsTouched = false, error = "";
  const steps = () => ["name", "shop", "type", "size", "turnover", "gst", ...(a.gst === true ? ["gstin"] : []), "features", "upi", ...(editing ? [] : ["start"]), "done"];
  const cur = () => steps()[step];

  function question(s) {
    switch (s) {
      case "name": return tr("Namaste! Main Munshi hoon, aapka hisaab-kitaab sambhalunga. Aapka naam kya hai?");
      case "shop": return `${a.name ? `${a.name.split(/\s+/)[0]} ${tr("ji")}, ` : ""}${tr("aapke business ka naam kya hai?")}`;
      case "type": return tr("Aap kya kaam karte hain?");
      case "size": return tr("Business mein kitne log kaam karte hain?");
      case "turnover": return tr("Saal ki bikri (turnover) lagbhag kitni hai?");
      case "gst": return tr("Kya aapka business GST registered hai?");
      case "gstin": return tr("Apna 15 akshar ka GSTIN likhiye. State main khud samajh lunga.");
      case "features": return tr("Munshi se kya-kya kaam lena hai? Jitne chahein chuniye.");
      case "upi": return tr("Payment ke liye UPI ID? Reminder aur bill par pay-link lagega.");
      case "start": return tr("Aakhri sawaal: shuruaat kaise karein?");
      default: return tr("Ho gaya! Aapka Munshi taiyaar hai.");
    }
  }
  function tip(s) {
    if (s === "gst" && a.turnover === "lt40l") return tr("40 lakh se kam bikri par saaman bechne walon ke liye GST zaroori nahi (services: 20 lakh).");
    if (s === "gst" && a.turnover === "gt5cr") return tr("5 crore se upar e-invoice (IRN) zaroori hai. Munshi bill banata hai; IRN ke liye apne CA se baat karein.");
    if (s === "features") return tr("Baad mein More → Business setup se badal sakte hain.");
    return "";
  }
  const pick = (list, k) => list.find((x) => x[0] === k);
  function answer(s) {
    switch (s) {
      case "name": return a.name;
      case "shop": return a.shop;
      case "type": { const t = pick(TYPES, a.type); return t ? `${t[1]} ${tr(t[2])}` : ""; }
      case "size": { const t = pick(SIZES, a.size); return t ? `${t[1]} ${tr(t[2])}` : ""; }
      case "turnover": return tr(pick(TURNOVER, a.turnover)?.[1] || "Pata nahi");
      case "gst": return a.gst == null ? "" : tr(a.gst ? "Haan" : "Nahi");
      case "gstin": return a.gstin + (STATES[a.gstin.slice(0, 2)] ? ` · ${STATES[a.gstin.slice(0, 2)]}` : "");
      case "features": return FEATURES.filter((f) => a.features.includes(f[0])).map((f) => tr(f[2])).join(", ");
      case "upi": return a.upi || tr("Baad mein");
      case "start": return tr(pick(START, a.start)?.[2] || "");
      default: return "";
    }
  }

  function go(i) {
    step = Math.max(0, Math.min(i, steps().length - 1));
    error = "";
    if (cur() === "features" && !featsTouched && (!a.features.length || !editing)) a.features = defaultFeatures(a.type, a.size, a.gst === true);
    render();
    say();
  }
  const next = () => go(step + 1);

  // ---- voice: Munshi reads each question aloud; the mic answers it. After the first spoken answer it listens
  // again after every question, so the whole setup can be done hands-free. ----
  const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
  let speakOn = true, handsFree = false, listening = false, heard = "", misses = 0, turn = 0, recog = null;
  try { speakOn = localStorage.getItem("munshi.setupVoice") !== "0"; } catch { /* ignore */ }
  const shown = () => !$("#profile").hidden;

  /** Speak `text` (default: the question and its tip), then listen if the conversation is hands-free. */
  function say(text) {
    const my = ++turn;
    hush();
    const after = () => { if (my === turn && handsFree && shown()) listen(); };
    if (!speakOn || !("speechSynthesis" in window)) return after();
    const u = new SpeechSynthesisUtterance(text ?? [question(cur()), tip(cur())].filter(Boolean).join(" "));
    const want = I18N.tts, voices = speechSynthesis.getVoices();
    u.voice = voices.find((v) => v.lang === want) || voices.find((v) => v.lang.startsWith(want.slice(0, 2))) || voices.find((v) => v.lang === "hi-IN") || null;
    u.lang = u.voice?.lang || want;
    u.onend = after;
    u.onerror = (e) => { if (e.error !== "interrupted" && e.error !== "canceled") after(); };
    speechSynthesis.speak(u);
  }
  /** Stop talking and listening (a new question, a tap, or the sheet closing). */
  function hush() {
    try { speechSynthesis.cancel(); } catch { /* ignore */ }
    const r = recog;
    recog = null;
    if (r) { r.onresult = r.onerror = r.onend = null; try { r.abort(); } catch { /* ignore */ } }
    if (listening) { listening = false; drawVoice(); }
  }
  function listen() {
    if (!SR || listening) return;
    try { speechSynthesis.cancel(); } catch { /* ignore */ }
    const my = turn, r = new SR();
    recog = r;
    r.lang = I18N.tts;
    r.interimResults = true;
    r.continuous = false;
    heard = "";
    r.onresult = (e) => {
      if (my !== turn) return;
      heard = [...e.results].map((x) => x[0].transcript).join(" ").trim();
      drawVoice();
      if (e.results[e.results.length - 1].isFinal) { const said = heard; hush(); onHeard(said); }
    };
    r.onerror = (e) => {
      handsFree = false; // silence or no permission: wait for a tap
      if (e.error === "not-allowed" || e.error === "service-not-allowed") { error = tr("Mic ki permission chahiye."); $("#su-error").textContent = error; }
    };
    r.onend = () => { if (recog === r) recog = null; listening = false; drawVoice(); };
    try { r.start(); listening = true; } catch { listening = false; }
    drawVoice();
  }
  function drawVoice() {
    const mic = $("#su-mic"), line = $("#su-heard"), spk = $("#su-speak");
    if (!mic) return;
    mic.classList.toggle("on", listening);
    mic.textContent = listening ? "■" : "🎤";
    mic.setAttribute("aria-label", tr(listening ? "Bas" : "Bolkar jawab do"));
    line.textContent = listening ? (heard ? `“${heard}”` : tr("Sun raha hoon… boliye")) : tr("Mic dabaiye aur bolkar jawab dijiye");
    line.classList.toggle("on", listening);
    spk.textContent = speakOn ? "🔊" : "🔇";
    spk.title = tr(speakOn ? "Awaaz band karein" : "Sawaal bolkar sunaye");
    spk.setAttribute("aria-label", spk.title);
  }
  function tapMic() {
    if (listening && recog) { try { recog.stop(); } catch { /* ignore */ } return; } // the final words still arrive
    handsFree = true;
    misses = 0;
    listen();
  }
  function toggleSpeak() {
    speakOn = !speakOn;
    try { localStorage.setItem("munshi.setupVoice", speakOn ? "1" : "0"); } catch { /* ignore */ }
    if (!speakOn) { try { speechSynthesis.cancel(); } catch { /* ignore */ } }
    drawVoice();
  }

  /** A spoken reply to the current question. */
  function onHeard(said) {
    const s = cur(), h = MunshiSetupVoice.parse(s, said, I18N.voice);
    if (!h.understood) return missed();
    misses = 0;
    if (s === "name" || s === "shop" || s === "gstin") { $("#su-input").value = h.text; return submitText(); }
    if (s === "upi") { if (h.later) { a.upi = ""; return next(); } $("#su-input").value = h.text || ""; return submitText(); }
    if (["type", "size", "turnover", "start"].includes(s)) {
      if (h.pick == null || (s === "start" && !pick(START, h.pick))) return missed();
      a[s] = h.pick;
      return next();
    }
    if (s === "gst") { if (h.yes == null) return missed(); a.gst = h.yes; if (!h.yes) a.gstin = ""; return next(); }
    if (s === "features") {
      if (h.next) return next();
      featsTouched = true;
      a.features = [...new Set([...a.features, ...h.add])].filter((f) => f === "khata" || !h.remove.includes(f));
      render();
      return say(tr('Theek hai. Aur kuch badalna hai? Nahi to "aage" boliye.'));
    }
    if (h.yes === true) return finish();
    missed();
  }
  function missed() {
    misses++;
    if (misses >= 3) handsFree = false; // stop asking again and again; taps still work
    const msg = tr(misses >= 3 ? "Samajh nahi aaya. Neeche chuniye ya likhiye." : "Samajh nahi aaya. Dobara boliye ya neeche chuniye.");
    error = msg;
    $("#su-error").textContent = msg;
    say(msg);
  }

  function submitText() {
    const v = $("#su-input").value.trim();
    const s = cur();
    if (s === "name") { if (!v) return fail("Apna naam likhiye."); a.name = v; }
    if (s === "shop") { if (!v) return fail("Business ka naam likhiye."); a.shop = v; }
    if (s === "gstin") { const g = v.toUpperCase().replace(/\s/g, ""); if (!gstinValid(g)) return fail("GSTIN sahi nahi lag raha. 15 akshar check karein."); a.gstin = g; }
    if (s === "upi") { if (v && !/^[\w.-]{2,}@[a-zA-Z]{2,}$/.test(v)) return fail("UPI ID aisi dikhti hai: naam@okaxis"); a.upi = v; }
    next();
  }
  function fail(msg) {
    const typed = $("#su-input")?.value; // keep what they typed so they can fix one letter
    error = tr(msg);
    render();
    if (typed != null && $("#su-input")) $("#su-input").value = typed;
    if (handsFree) say(error);
  }

  function bubble(text, me, faded, editStep) {
    const edit = editStep != null ? ` data-edit="${editStep}" role="button" tabindex="0" title="${esc(tr("Badlein"))}"` : "";
    return `<div class="su-row ${me ? "me" : ""} ${faded ? "faded" : ""}">${me ? "" : '<span class="su-av">M</span>'}<div class="su-bubble"${edit}>${esc(text)}${editStep != null ? ' <span class="su-pen">✎</span>' : ""}</div></div>`;
  }
  const card = (k, icon, title, sub, on, attr) => `<button type="button" class="su-card ${on ? "on" : ""}" ${attr}="${k}"><b>${icon}&nbsp; ${esc(tr(title))}</b><span>${esc(tr(sub))}</span></button>`;

  function inputHtml() {
    const s = cur();
    if (["name", "shop", "gstin", "upi"].includes(s)) {
      const val = s === "name" ? a.name : s === "shop" ? a.shop : s === "gstin" ? a.gstin : a.upi;
      const ph = { name: tr("Jaise: Rakesh Sharma"), shop: "Sharma Kirana Store", gstin: "23ABCDE1234F1Z5", upi: "sharmastore@okaxis" }[s];
      return `<form class="su-text" id="su-form">
        <input id="su-input" value="${esc(val)}" placeholder="${esc(ph)}" maxlength="${s === "gstin" ? 15 : 60}" autocomplete="${s === "name" ? "name" : "off"}" ${s === "upi" ? 'inputmode="email"' : ""} ${s === "gstin" ? 'autocapitalize="characters"' : ""}>
        ${s === "upi" ? `<button type="button" class="ghost" id="su-later">${esc(tr("Baad mein"))}</button>` : ""}
        <button class="primary su-send" type="submit" aria-label="${esc(tr("Bhejo"))}">➤</button></form>`;
    }
    if (s === "type") return `<div class="su-grid">${TYPES.map((t) => card(t[0], t[1], t[2], t[3], a.type === t[0], "data-type")).join("")}</div>`;
    if (s === "size") return `<div class="su-grid">${SIZES.map((t) => card(t[0], t[1], t[2], t[3], a.size === t[0], "data-size")).join("")}</div>`;
    if (s === "turnover") return `<div class="su-chips">${TURNOVER.map((t) => `<button type="button" class="chip ${a.turnover === t[0] ? "on" : ""}" data-turnover="${t[0]}">${esc(tr(t[1]))}</button>`).join("")}</div>`;
    if (s === "gst") return `<div class="su-two"><button type="button" class="primary" data-gst="1">${esc(tr("Haan, GST hai"))}</button><button type="button" class="ghost" data-gst="0">${esc(tr("Nahi"))}</button></div>`;
    if (s === "features") return `<div class="su-chips">${FEATURES.map((f) => `<button type="button" class="chip ${a.features.includes(f[0]) ? "on" : ""}" data-feat="${f[0]}" ${f[0] === "khata" ? "disabled" : ""}>${f[1]} ${esc(tr(f[2]))}</button>`).join("")}</div>
      <button type="button" class="primary su-wide" id="su-next">${esc(tr("Aage"))}</button>`;
    if (s === "start") return `<div class="su-list">${START.map((o) => `<button type="button" class="su-opt" data-start="${o[0]}"><span class="su-oi">${o[1]}</span><span><b>${esc(tr(o[2]))}</b><small>${esc(tr(o[3]))}</small></span><span>›</span></button>`).join("")}</div>`;
    return `<button type="button" class="primary su-wide" id="su-finish">🚀 ${esc(tr(editing ? "Save karein" : "Munshi shuru karein"))}</button>`;
  }

  function summary() {
    const bits = [answer("type"), answer("size"), a.gst ? `GST ${answer("gstin")}` : ""].filter(Boolean).join(" · ");
    return `<div class="su-summary"><b>${esc(a.shop)}</b><span class="muted">${esc(bits)}</span>
      <div class="su-chips">${FEATURES.filter((f) => a.features.includes(f[0])).map((f) => `<span class="chip on">${f[1]} ${esc(tr(f[2]))}</span>`).join("")}</div></div>`;
  }

  function render() {
    const st = steps(), s = cur();
    let chat = "";
    for (let i = 0; i < step; i++) {
      chat += bubble(question(st[i]), false, true);
      if (st[i] !== "done") chat += bubble(answer(st[i]), true, false, i);
    }
    chat += bubble(question(s), false, false);
    if (tip(s)) chat += `<p class="su-tip">ⓘ ${esc(tip(s))}</p>`;
    if (s === "done") chat += summary();
    $("#su-title").textContent = tr(editing ? "Business setup" : "Munshi setup");
    $("#su-back").hidden = step === 0;
    $("#su-progress").style.width = `${Math.round(((step + 1) / st.length) * 100)}%`;
    $("#su-chat").innerHTML = chat;
    $("#su-error").textContent = error;
    $("#su-input-area").innerHTML = inputHtml();
    const box = $("#su-chat");
    box.scrollTop = box.scrollHeight;
    const inp = $("#su-input");
    if (inp) { inp.focus(); inp.setSelectionRange(inp.value.length, inp.value.length); }
  }

  async function finish() {
    turn++;
    hush();
    const parts = (a.name || "").trim().split(/\s+/);
    const first = parts[0] || "", last = parts.slice(1).join(" ");
    Munshi.update((db) => {
      db.shop = {
        ...db.shop,
        firstName: first, lastName: last, owner: [first, last].filter(Boolean).join(" "),
        name: a.shop, type: a.type || "others", size: a.size, turnover: a.turnover,
        gst: a.gst === true, gstin: a.gst ? a.gstin : "", state: a.gst ? STATES[a.gstin.slice(0, 2)] || "" : db.shop?.state || "",
        features: a.features.length ? a.features : ["khata"], upi: a.upi,
      };
    });
    $("#profile").hidden = true;
    banner();
    // Run the "how do you want to start?" choice (still inside the click, so file pickers may open).
    if (a.start === "demo") $("#btn-sample")?.click();
    if (a.start === "csv") $("#import-file")?.click();
    if (a.start === "photo") document.querySelector('.q[data-q="khata"]')?.click();
  }

  /** Bills and Cashbook follow the tools picked in setup. */
  function applyFeatures() {
    if (!window.Munshi?.db) return;
    for (const [tab, f] of [["bills", "bills"], ["cash", "cash"]]) {
      const b = document.querySelector(`.tabs button[data-tab="${tab}"]`);
      if (!b) continue;
      const off = !has(f);
      b.hidden = off;
      if (off && b.classList.contains("active")) document.querySelector('.tabs button[data-tab="dash"]')?.click();
    }
  }

  function open() {
    const shop = Munshi.db.shop || {};
    editing = complete(shop);
    a = {
      name: [shop.firstName, shop.lastName].filter(Boolean).join(" ") || shop.owner || "",
      shop: shop.name || "", type: shop.type || "", size: shop.size || "", turnover: shop.turnover || "",
      gst: shop.name ? shop.gst === true : null, gstin: shop.gstin || "",
      features: Array.isArray(shop.features) ? [...shop.features] : [], upi: shop.upi || "", start: "",
    };
    featsTouched = false;
    step = 0;
    error = "";
    $("#profile").hidden = false;
    render();
    drawVoice();
    say();
  }

  function build() {
    const el = document.createElement("div");
    el.id = "profile";
    el.className = "sheet profile";
    el.hidden = true;
    el.innerHTML = `
      <div class="sheet-body su" role="dialog" aria-modal="true" aria-labelledby="su-title">
        <div class="su-head">
          <button type="button" class="icon-btn" id="su-back" aria-label="${esc(tr("Peeche"))}">←</button>
          <h2 id="su-title">Munshi setup</h2>
          <button type="button" class="icon-btn" id="su-speak">🔊</button>
          <button type="button" class="icon-btn" id="su-close" aria-label="${esc(tr("Baad mein karunga"))}" title="${esc(tr("Baad mein karunga"))}">✕</button>
        </div>
        <div class="su-bar"><span id="su-progress"></span></div>
        <div class="su-chat" id="su-chat" aria-live="polite"></div>
        <p class="pf-error" id="su-error"></p>
        <div class="su-voice" ${SR ? "" : "hidden"}><span id="su-heard" aria-live="polite"></span><button type="button" class="su-mic" id="su-mic">🎤</button></div>
        <div class="su-input" id="su-input-area"></div>
      </div>`;
    document.body.appendChild(el);
    $("#su-back").addEventListener("click", () => go(step - 1));
    $("#su-speak").addEventListener("click", toggleSpeak);
    $("#su-mic").addEventListener("click", tapMic);
    $("#su-close").addEventListener("click", () => { turn++; hush(); el.hidden = true; try { sessionStorage.setItem("munshi.profileLater", "1"); } catch { /* ignore */ } });
    el.addEventListener("submit", (e) => { e.preventDefault(); submitText(); });
    el.addEventListener("keydown", (e) => {
      if ((e.key === "Enter" || e.key === " ") && e.target.dataset?.edit != null) { e.preventDefault(); go(+e.target.dataset.edit); }
    });
    el.addEventListener("click", (e) => {
      const t = e.target.closest("button, [data-edit]");
      if (!t) return;
      const d = t.dataset;
      if (d.edit != null) return go(+d.edit);
      if (d.type) { a.type = d.type; return next(); }
      if (d.size) { a.size = d.size; return next(); }
      if (d.turnover != null) { a.turnover = d.turnover; return next(); }
      if (d.gst) { a.gst = d.gst === "1"; if (!a.gst) a.gstin = ""; return next(); }
      if (d.feat) { featsTouched = true; a.features = a.features.includes(d.feat) ? a.features.filter((x) => x !== d.feat) : [...a.features, d.feat]; return render(); }
      if (d.start) { a.start = d.start; return next(); }
      if (t.id === "su-later") { a.upi = ""; return next(); }
      if (t.id === "su-next") return next();
      if (t.id === "su-finish") return finish();
    });
    el.addEventListener("input", (e) => { if (e.target.id === "su-input" && cur() === "gstin") e.target.value = e.target.value.toUpperCase(); });
  }

  function maybeAsk() {
    let later = false;
    try { later = !!sessionStorage.getItem("munshi.profileLater"); } catch { /* ignore */ }
    const blocked = document.querySelector(".onboard") || !document.getElementById("login")?.hidden;
    if (blocked) return setTimeout(maybeAsk, 800);
    if (!complete(Munshi.db.shop) && !later) open();
  }
  function banner() {
    const b = $("#profile-banner");
    if (b) b.hidden = complete(Munshi.db.shop);
    applyFeatures();
  }

  // hear(): feeds recognised words in, as the microphone does (used by tests).
  window.MunshiProfile = { open, complete, gstinValid, STATES, banner, has, defaultFeatures, hear: (said) => onHeard(said) };
  build();
  document.getElementById("profile-banner-btn")?.addEventListener("click", open);
  document.getElementById("btn-profile")?.addEventListener("click", open);
  setTimeout(maybeAsk, 900);
  setInterval(banner, 1500);
})();
