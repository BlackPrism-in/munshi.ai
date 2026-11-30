/* "Tell us a little about your business": shown after onboarding/login when the profile is incomplete,
   from the dashboard banner, and from More -> Business profile. Stored in the khata (db.shop), so it is
   backed up with everything else. */
(() => {
  "use strict";
  const tr = (s) => (window.I18N ? I18N.tr(s) : s);
  const $ = (s) => document.querySelector(s);
  const TYPES = [
    ["retailer", "🛒", "Retailer", "Main grahakon ko saaman bechta hoon"],
    ["wholesaler", "📦", "Wholesaler", "Main dukaanon aur grahakon ko bechta hoon"],
    ["manufacturer", "🏭", "Manufacturer", "Main saaman banata aur bechta hoon"],
    ["distributor", "🚚", "Distributor", "Main dukaanon ko maal supply karta hoon"],
    ["services", "🛠️", "Services", "Main grahakon ya businesses ko seva deta hoon"],
    ["others", "🏪", "Others", "Mera business type yahan nahi hai"],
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

  function open() {
    const shop = Munshi.db.shop || {};
    const el = $("#profile");
    $("#pf-first").value = shop.firstName || "";
    $("#pf-last").value = shop.lastName || "";
    $("#pf-name").value = shop.name || "";
    $("#pf-gstin").value = shop.gstin || "";
    setType(shop.type || "");
    setGst(shop.gst === true);
    $("#pf-error").textContent = "";
    el.hidden = false;
  }
  function setType(t) {
    $("#pf-type").dataset.value = t;
    const found = TYPES.find((x) => x[0] === t);
    $("#pf-type-label").textContent = found ? `${found[1]}  ${tr(found[2])}` : tr("Business type chuniye");
    $("#pf-type-list").hidden = true;
  }
  function setGst(on) {
    $("#pf-gst-yes").checked = on;
    $("#pf-gst-no").checked = !on;
    $("#pf-gstin-row").hidden = !on;
  }
  function save(e) {
    e.preventDefault();
    const name = $("#pf-name").value.trim();
    const gst = $("#pf-gst-yes").checked;
    const gstin = $("#pf-gstin").value.trim().toUpperCase().replace(/\s/g, "");
    if (!name) return ($("#pf-error").textContent = tr("Business ka naam likhiye."));
    if (gst && !gstinValid(gstin)) return ($("#pf-error").textContent = tr("GSTIN sahi nahi lag raha. 15 akshar check karein."));
    const first = $("#pf-first").value.trim(), last = $("#pf-last").value.trim();
    Munshi.update((db) => {
      db.shop = {
        ...db.shop,
        firstName: first, lastName: last, owner: [first, last].filter(Boolean).join(" "),
        type: $("#pf-type").dataset.value || "others",
        gst, gstin: gst ? gstin : "", state: gst ? STATES[gstin.slice(0, 2)] || "" : db.shop?.state || "",
        name,
      };
    });
    $("#profile").hidden = true;
  }

  function build() {
    const el = document.createElement("div");
    el.id = "profile";
    el.className = "sheet profile";
    el.hidden = true;
    el.innerHTML = `
      <form class="sheet-body profile-body" id="pf-form" novalidate>
        <h2>Apne business ke baare mein bataiye</h2>
        <p class="muted small">Isse reminder, bill aur report sahi banenge.</p>
        <div class="grid2">
          <label>Pehla naam <input id="pf-first" autocomplete="given-name" maxlength="40"></label>
          <label>Aakhri naam <input id="pf-last" autocomplete="family-name" maxlength="40"></label>
        </div>
        <label>Business type</label>
        <div class="pf-select" id="pf-type" data-value="">
          <button type="button" class="pf-select-btn" id="pf-type-btn"><span id="pf-type-label">Business type chuniye</span><span>▾</span></button>
          <ul class="pf-options" id="pf-type-list" hidden>
            ${TYPES.map(([k, icon, label, desc]) => `<li data-type="${k}"><span class="pf-ic">${icon}</span><b>${label}</b><span class="muted">${desc}</span></li>`).join("")}
          </ul>
        </div>
        <fieldset class="pf-gst">
          <legend>Kya aapka business GST registered hai?</legend>
          <label><input type="radio" name="pf-gst" id="pf-gst-yes"> Haan</label>
          <label><input type="radio" name="pf-gst" id="pf-gst-no" checked> Nahi</label>
        </fieldset>
        <label id="pf-gstin-row" hidden>GSTIN <input id="pf-gstin" maxlength="15" placeholder="23ABCDE1234F1Z5" autocapitalize="characters"></label>
        <label>Business ka naam* <input id="pf-name" maxlength="60" placeholder="Sharma Kirana Store" required></label>
        <p id="pf-error" class="pf-error"></p>
        <div class="row gap">
          <button class="primary" type="submit">Save karein aur aage badhein</button>
          <button class="ghost" type="button" id="pf-later">Baad mein karunga</button>
        </div>
      </form>`;
    document.body.appendChild(el);
    $("#pf-form").addEventListener("submit", save);
    $("#pf-later").addEventListener("click", () => { el.hidden = true; try { sessionStorage.setItem("munshi.profileLater", "1"); } catch { /* ignore */ } });
    $("#pf-type-btn").addEventListener("click", () => { $("#pf-type-list").hidden = !$("#pf-type-list").hidden; });
    $("#pf-type-list").addEventListener("click", (e) => { const li = e.target.closest("[data-type]"); if (li) setType(li.dataset.type); });
    $("#pf-gst-yes").addEventListener("change", () => setGst(true));
    $("#pf-gst-no").addEventListener("change", () => setGst(false));
    $("#pf-gstin").addEventListener("input", (e) => { e.target.value = e.target.value.toUpperCase(); });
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
  }

  window.MunshiProfile = { open, complete, gstinValid, STATES, banner };
  document.addEventListener("DOMContentLoaded", () => {});
  build();
  document.getElementById("profile-banner-btn")?.addEventListener("click", open);
  document.getElementById("btn-profile")?.addEventListener("click", open);
  setTimeout(maybeAsk, 900);
  setInterval(banner, 1500);
})();
