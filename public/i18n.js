/* Munshi i18n for the web app. Uses the same i18n.json as the Flutter app.
   Keys are the original Hinglish strings; text nodes and placeholders are translated as the page renders,
   so the app code can keep writing its source strings. */
(() => {
  "use strict";
  const KEY = "munshi.lang", OB = "munshi.onboarded";
  let dict = {}, langs = { en: "English", hi: "हिन्दी", bn: "বাংলা", ne: "नेपाली", mr: "मराठी" }, tts = {}, voice = {};
  let lang = "hi";
  try { lang = localStorage.getItem(KEY) || "hi"; } catch { /* private mode */ }

  const src = new WeakMap(); // node -> original text
  const tr = (k, l) => { const m = dict[k]; return (m && m[l || lang]) || k; };
  const trText = (s) => {
    const t = s.trim();
    if (!t) return s;
    let out = dict[t] ? tr(t) : t.includes(" · ") ? t.split(" · ").map((p) => tr(p)).join(" · ") : t;
    return out === t ? s : s.replace(t, out);
  };
  function translateNode(n) {
    if (n.nodeType === 3) {
      if (n.parentElement?.closest("script,style,[data-no-i18n]")) return;
      if (!src.has(n)) src.set(n, n.nodeValue);
      const v = trText(src.get(n));
      if (n.nodeValue !== v) n.nodeValue = v;
    } else if (n.nodeType === 1) {
      for (const a of ["placeholder", "aria-label", "title"]) {
        if (!n.hasAttribute(a)) continue;
        const ka = "data-i18n-" + a;
        if (!n.hasAttribute(ka)) n.setAttribute(ka, n.getAttribute(a));
        const v = tr(n.getAttribute(ka));
        if (n.getAttribute(a) !== v) n.setAttribute(a, v);
      }
      if (n.matches?.("script,style,[data-no-i18n]")) return;
      n.childNodes.forEach(translateNode);
    }
  }
  const apply = () => translateNode(document.body);
  let busy = false;
  const mo = new MutationObserver((muts) => {
    if (busy) return;
    busy = true;
    for (const m of muts) {
      if (m.type === "characterData") { src.set(m.target, m.target.nodeValue); translateNode(m.target); }
      else m.addedNodes.forEach(translateNode);
    }
    busy = false;
  });

  function setLang(l) {
    lang = l;
    try { localStorage.setItem(KEY, l); } catch { /* ignore */ }
    document.documentElement.lang = l;
    const sel = document.getElementById("lang-select");
    if (sel) sel.value = l;
    apply();
    document.dispatchEvent(new CustomEvent("munshi:lang", { detail: l }));
  }

  // ---------- Onboarding (first visit) ----------
  const slides = [["🎙️", "ob1_title", "ob1_text"], ["🧾", "ob2_title", "ob2_text"], ["💬", "ob3_title", "ob3_text"]];
  function onboarding() {
    let page = 0;
    const el = document.createElement("div");
    el.className = "onboard";
    el.setAttribute("data-no-i18n", "");
    const draw = () => {
      el.innerHTML = page === 0
        ? `<div class="ob-body"><div class="ob-icon">🌐</div><h2>${tr("Apni bhasha chuniye")}</h2>
            <div class="ob-langs">${Object.entries(langs).map(([k, v]) => `<button data-l="${k}" class="${k === lang ? "on" : ""}">${v}</button>`).join("")}</div></div>`
        : `<div class="ob-body"><div class="ob-icon">${slides[page - 1][0]}</div><h2>${tr(slides[page - 1][1])}</h2><p>${tr(slides[page - 1][2])}</p></div>`;
      el.innerHTML += `<div class="ob-dots">${[0, 1, 2, 3].map((i) => `<i class="${i === page ? "on" : ""}"></i>`).join("")}</div>
        <div class="ob-foot">${page ? `<button class="ob-skip">${tr("Skip")}</button>` : "<span></span>"}<button class="ob-next">${page < 3 ? tr("Aage") : tr("Shuru karein")}</button></div>`;
    };
    const done = () => { try { localStorage.setItem(OB, "1"); } catch { /* ignore */ } el.remove(); };
    el.addEventListener("click", (e) => {
      const l = e.target.closest("[data-l]");
      if (l) { setLang(l.dataset.l); draw(); return; }
      if (e.target.closest(".ob-skip")) return done();
      if (e.target.closest(".ob-next")) { if (page < 3) { page++; draw(); } else done(); }
    });
    draw();
    document.body.appendChild(el);
  }

  window.I18N = { tr, setLang, get lang() { return lang; }, get tts() { return tts[lang] || "hi-IN"; }, get langs() { return langs; }, get voice() { return voice; } };

  fetch("i18n.json?v=8").then((r) => r.json()).then((j) => {
    dict = j.strings || {}; langs = j.langs || langs; tts = j.tts || {}; voice = j.voice || {};
    const sel = document.getElementById("lang-select");
    if (sel) {
      sel.innerHTML = Object.entries(langs).map(([k, v]) => `<option value="${k}">${v}</option>`).join("");
      sel.value = lang;
      sel.addEventListener("change", () => setLang(sel.value));
    }
    document.documentElement.lang = lang;
    apply();
    mo.observe(document.body, { childList: true, subtree: true, characterData: true });
    let seen = false;
    try { seen = !!localStorage.getItem(OB); } catch { /* ignore */ }
    if (!seen) onboarding();
  }).catch(() => { /* app still works in its source language */ });
})();
