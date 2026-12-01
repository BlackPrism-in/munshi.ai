/* Spoken answers to the setup questions, understood in the browser (no server call). Same rules and the same
   word list (the "voice" section of i18n.json) as mobile/lib/setup_voice.dart, so both apps understand the
   same replies. parse(step, said, words) -> { pick, yes, next, later, add, remove, text, understood }. */
(() => {
  "use strict";
  const DIGITS = { "०": "0", "१": "1", "२": "2", "३": "3", "४": "4", "५": "5", "६": "6", "७": "7", "८": "8", "९": "9",
    "০": "0", "১": "1", "২": "2", "৩": "3", "৪": "4", "৫": "5", "৬": "6", "৭": "7", "৮": "8", "৯": "9" };

  function parse(step, said, V) {
    V = V || {};
    const h = { pick: null, yes: null, next: false, later: false, add: [], remove: [], text: null };
    const words = (k) => (V[k] || []).map((w) => String(w).toLowerCase());
    // Short words ("ha", "na", "हा") must be whole words; Indic vowel signs are code points of their own.
    const whole = (w) => w.includes(" ") || [...w].length <= 2 || ([...w].length <= 3 && /^[a-z]+$/.test(w));
    let t = String(said || "").toLowerCase().replace(/[०-९০-৯]/g, (d) => DIGITS[d]);
    t = ` ${t.replace(/[,!?;:"“”।॥\-–]/g, " ").replace(/\s+/g, " ").trim()} `;
    const hit = (k, s = t) => words(k).some((w) => (whole(w) ? s.includes(` ${w} `) : s.includes(w)));
    const first = (ids, prefix) => ids.find((id) => hit(`${prefix}.${id}`)) ?? null;
    const numbers = (s) => {
      const out = [...s.matchAll(/\d+(?:\.\d+)?/g)].map((m) => parseFloat(m[0]));
      const nums = V.numbers || {};
      for (const w of s.trim().split(" ")) if (typeof nums[w] === "number") out.push(nums[w]);
      return out;
    };
    const done = () => ({ ...h, understood: h.pick != null || h.yes != null || h.next || h.later || h.add.length > 0 || h.remove.length > 0 || !!h.text });
    if (!t.trim()) return done();

    switch (step) {
      case "name": case "shop":
        h.text = String(said).trim().replace(/[.।]+$/, "");
        break;
      case "gstin":
        h.text = String(said).toUpperCase().replace(/[^0-9A-Z]/g, "");
        break;
      case "upi":
        if (hit("later") || (hit("no") && !said.includes("@"))) h.later = true;
        else {
          let u = ` ${String(said).toLowerCase().trim()} `;
          for (const at of ["at the rate of", "at the rate", "एट द रेट", "ऐट द रेट", "এট দা রেট", " at ", " एट ", " ऐट "]) u = u.split(at).join("@");
          for (const dot of [" dot ", " डॉट ", " ডট "]) u = u.split(dot).join(".");
          h.text = u.replace(/\s+/g, "");
        }
        break;
      case "type":
        // Most specific first: "dukaanon ko supply" is a distributor, not a retailer.
        h.pick = first(["services", "distributor", "wholesaler", "manufacturer", "retailer", "others"], "type");
        break;
      case "size": {
        const n = numbers(t);
        if (n.length) {
          const m = Math.max(...n), more = hit("more");
          h.pick = m <= 1 ? "micro" : m <= 10 ? (m === 10 && more ? "medium" : "small") : m <= 50 ? (m === 50 && more ? "large" : "medium") : "large";
        } else h.pick = first(["micro", "large", "medium", "small"], "size");
        break;
      }
      case "turnover": {
        if (hit("dontknow")) { h.pick = ""; break; }
        let s = t;
        for (const w of words("half")) s = s.split(w).join(/^(dh|ढा|আড়)/.test(w) ? " 2.5 " : " 1.5 ");
        const units = [...words("lakh").map((w) => [w, 1e5]), ...words("crore").map((w) => [w, 1e7])];
        let amount = null;
        for (const m of s.matchAll(/(\d+(?:\.\d+)?)\s*([^\s\d]+)/g)) {
          const u = units.find(([w]) => m[2].startsWith(w));
          if (u) { amount = parseFloat(m[1]) * u[1]; break; }
        }
        if (amount == null) amount = numbers(s).find((n) => n >= 1e5) ?? null;
        if (amount == null) break;
        const less = hit("less", s), more = hit("more", s);
        h.pick = amount < 4e6 || (amount === 4e6 && less) ? "lt40l"
          : amount < 1.5e7 || (amount === 1.5e7 && !more) ? "40l-1.5cr"
          : amount < 5e7 || (amount === 5e7 && !more) ? "1.5-5cr" : "gt5cr";
        break;
      }
      case "gst":
        h.yes = hit("no") ? false : hit("yes") || t.includes("gst") ? true : null;
        break;
      case "features": {
        const named = ["khata", "bills", "stock", "cash", "orders"].filter((f) => hit(`feat.${f}`));
        (hit("remove") ? h.remove : h.add).push(...named);
        h.next = !named.length && (hit("next") || hit("yes"));
        break;
      }
      case "start":
        h.pick = first(["photo", "csv", "contacts", "demo", "empty"], "start");
        break;
      default: // done: "haan / shuru karo / theek hai"
        h.yes = hit("no") ? null : hit("yes") || hit("next") || hit("start.empty") ? true : null;
    }
    return done();
  }

  const api = { parse };
  if (typeof window !== "undefined") window.MunshiSetupVoice = api;
  if (typeof module !== "undefined") module.exports = api;
})();
