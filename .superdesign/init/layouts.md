# Layouts
App shell in `public/index.html`: header.top (brand + totals), nav.tabs (horizontal scroll tabs on phone, fixed 240px sidebar at >=960px), main with section.tab panels, footer.dock voice dock (fixed bottom bar on phone, floating pill on desktop), section#party-view (full screen on phone, right side panel on desktop).

## Shell markup (index.html lines 14-40, 386-415 dock)
```html
</head>
<body>
  <header class="top">
    <div class="brand">
      <img src="icon.svg" alt="" width="32" height="32">
      <div>
        <h1 id="shop-title">Munshi</h1>
        <p class="tag" id="shop-sub">Aapki awaaz, aapka hisaab</p>
      </div>
    </div>
    <div class="totals">
      <div><span class="lbl">Lene hain</span><strong id="tot-recv">₹0</strong></div>
      <div><span class="lbl">Dene hain</span><strong id="tot-pay">₹0</strong></div>
    </div>
  </header>

  <nav class="tabs" role="tablist">
    <button role="tab" data-tab="dash" class="active">Dashboard</button>
    <button role="tab" data-tab="khata">Khata</button>
    <button role="tab" data-tab="bills">Bills</button>
    <button role="tab" data-tab="cash">Cashbook</button>
    <button role="tab" data-tab="stock">Items</button>
    <button role="tab" data-tab="reports">Reports</button>
    <button role="tab" data-tab="test">Test</button>
    <button role="tab" data-tab="more">More</button>
  </nav>

...
      <p id="login-unavailable" class="muted small" hidden>WhatsApp login abhi chalu nahi hai.</p>
      <button id="login-skip" class="ghost">Abhi nahi</button>
    </div>
  </div>

  <!-- Input dock -->
  <footer class="dock">
    <div id="photo-strip" class="photo-strip" hidden></div>
    <form id="text-form" class="text-form" hidden>
      <input id="text-input" placeholder="Ya type karo…" autocomplete="off">
      <button class="primary" type="submit">Bhejo</button>
    </form>
    <div class="dock-row">
      <label class="round" title="Photo: bill ya khata page">
        <input id="photo-input" type="file" accept="image/*" capture="environment" multiple hidden>
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 7h3l2-2h6l2 2h3v12H4z" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/><circle cx="12" cy="13" r="4" fill="none" stroke="currentColor" stroke-width="2"/></svg>
        <span class="sr">Photo</span>
      </label>
      <button id="mic" class="mic" aria-label="Bolo">
        <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="9" y="3" width="6" height="11" rx="3" fill="currentColor"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>
      </button>
      <button id="kbd" class="round" title="Type karo">
        <svg viewBox="0 0 24 24" aria-hidden="true"><rect x="3" y="6" width="18" height="12" rx="2" fill="none" stroke="currentColor" stroke-width="2"/><path d="M7 10h1M11 10h1M15 10h1M8 14h8" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>
        <span class="sr">Type</span>
      </button>
    </div>
    <p id="status" class="status">Mic dabao aur bolo</p>
  </footer>

  <script src="benchmark-script.js?v=3"></script>
```
## Shell CSS (style.css 100-141 and responsive 442-484)
```css
/* ---------- 3. App shell ---------- */
.top { display: flex; justify-content: space-between; align-items: center; gap: var(--sp-3); padding: var(--sp-4) var(--sp-4) var(--sp-2); }
.brand { display: flex; gap: var(--sp-3); align-items: center; min-width: 0; }
.brand h1 { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.tag { margin: 0; font-size: var(--fs-xs); color: var(--muted); }
.totals { display: flex; gap: var(--sp-4); text-align: right; font-weight: 700; }
.totals .lbl { display: block; font-size: var(--fs-xs); font-weight: 500; color: var(--muted); }
#tot-recv { color: var(--recv); } #tot-pay { color: var(--pay); }

.tabs { display: flex; gap: var(--sp-1); padding: 0 var(--sp-3); border-bottom: 1px solid var(--line); position: sticky; top: 0;
  background: color-mix(in srgb, var(--bg) 92%, transparent); backdrop-filter: blur(8px); z-index: 2; overflow-x: auto; scrollbar-width: none; }
.tabs::-webkit-scrollbar { display: none; }
.tabs button { background: none; border: 0; min-height: var(--tap); padding: 0 var(--sp-3); color: var(--muted); font-weight: 600;
  border-bottom: 2px solid transparent; cursor: pointer; flex: none; white-space: nowrap; transition: color var(--dur-fast); }
.tabs button:hover { color: var(--ink); }
.tabs button.active { color: var(--brand); border-color: var(--brand); }
main { padding: var(--sp-3) var(--sp-4); }
.tab { display: none; } .tab.active { display: block; animation: fade-in var(--dur) var(--ease); }
@keyframes fade-in { from { opacity: 0; transform: translateY(4px); } }

/* Voice dock: the one always-present action */
.dock { position: fixed; left: 0; right: 0; bottom: 0; background: color-mix(in srgb, var(--surface) 88%, transparent);
  backdrop-filter: blur(12px); border-top: 1px solid var(--line); padding: var(--sp-3) var(--sp-4) calc(var(--sp-3) + env(safe-area-inset-bottom)); z-index: 5; }
.dock > * { max-width: 688px; margin-left: auto; margin-right: auto; }
.dock-row { display: flex; justify-content: center; align-items: center; gap: var(--sp-8); }
.round { width: 52px; height: 52px; border-radius: 50%; display: grid; place-items: center; background: var(--surface); color: var(--ink);
  border: 1px solid var(--line-strong); cursor: pointer; transition: background var(--dur-fast), transform var(--dur-fast); }
.round:hover { background: var(--surface-2); }
.round svg { width: 24px; height: 24px; }
.mic { width: 76px; height: 76px; border-radius: 50%; border: 0; background: var(--brand); color: var(--on-brand); display: grid; place-items: center; cursor: pointer;
  box-shadow: 0 8px 24px color-mix(in srgb, var(--brand) 40%, transparent); transition: transform var(--dur-fast) var(--ease), background var(--dur-fast); }
.mic:hover { background: var(--brand-hover); }
.mic svg { width: 34px; height: 34px; }
.mic:active, .round:active, .q:active { transform: scale(.96); }
.mic.rec { background: var(--danger); animation: pulse 1.2s infinite; }
.mic.busy { opacity: .6; pointer-events: none; }
@keyframes pulse { 0% { box-shadow: 0 0 0 0 color-mix(in srgb, var(--danger) 50%, transparent); } 70% { box-shadow: 0 0 0 18px transparent; } 100% { box-shadow: 0 0 0 0 transparent; } }
.status { text-align: center; margin: var(--sp-2) 0 0; font-size: var(--fs-sm); color: var(--muted); min-height: 1.3em; }
.text-form { display: flex; gap: var(--sp-2); margin-bottom: var(--sp-3); }
.photo-strip { display: flex; gap: var(--sp-2); margin-bottom: var(--sp-2); align-items: center; flex-wrap: wrap; }
.photo-strip img { width: 52px; height: 52px; object-fit: cover; border-radius: var(--r-sm); border: 1px solid var(--line); }

/* ---------- 6. Responsive, print, motion ---------- */
@media (max-width: 620px) { .cash-form { grid-template-columns: 1fr 1fr; } }
@media (max-width: 560px) { .su { height: 100dvh; max-height: none; border-radius: 0; max-width: none; } .profile { align-items: stretch; } }
@media (max-width: 520px) {
  .form.inline { grid-template-columns: 1fr 1fr; } .form.inline #sf-item { grid-column: 1 / -1; }
  .pv-form { grid-template-columns: 1fr 1fr; } #pv-amt { grid-column: 1 / -1; }
  .hero { grid-template-columns: 1fr 1fr; padding: var(--sp-4); } .hero #d-report { grid-column: 1 / -1; width: 100%; }
  .hero-cell strong { font-size: var(--fs-2xl); }
  .quick { gap: var(--sp-2); } .q { min-height: 84px; font-size: var(--fs-sm); }
  #tab-khata > .row { flex-wrap: wrap; } #search { flex: 1 1 100%; } #filter, #sort { flex: 1; min-width: 0; }
}
@media (max-width: 420px) { .totals { gap: var(--sp-2); } .grid2 { grid-template-columns: 1fr; } .dock-row { gap: var(--sp-6); } }

/* Desktop: sidebar navigation, wider content, ledger as a side panel (Khatabook-desktop style) */
@media (min-width: 960px) {
  body { max-width: none; padding-left: var(--sidebar); padding-bottom: 150px; }
  .tabs { position: fixed; left: 0; top: 0; bottom: 0; width: var(--sidebar); flex-direction: column; gap: 2px; padding: 84px var(--sp-3) var(--sp-3);
    border-bottom: 0; border-right: 1px solid var(--line); background: var(--surface); backdrop-filter: none; z-index: 4; }
  .tabs::before { content: "Munshi"; position: absolute; top: 26px; left: 24px; font-weight: 800; font-size: var(--fs-xl); color: var(--brand); letter-spacing: -.01em; }
  .tabs button { text-align: left; border-bottom: 0; border-radius: var(--r-md); min-height: 42px; padding: 0 var(--sp-4); font-size: var(--fs-md); }
  .tabs button:hover { background: var(--surface-2); }
  .tabs button.active { background: var(--brand-soft); color: var(--brand); }
  .top, main { max-width: var(--content-max); margin: 0 auto; }
  .top { padding: var(--sp-6) var(--sp-6) var(--sp-2); }
  main { padding: var(--sp-3) var(--sp-6); }
  .dash-grid { grid-template-columns: 1fr 1fr; }
  /* The voice dock floats as a pill instead of a full-width bar, so content stays visible behind it */
  .dock { left: var(--sidebar); background: none; border: 0; backdrop-filter: none; pointer-events: none; padding-bottom: calc(var(--sp-5) + env(safe-area-inset-bottom)); }
  .dock > * { pointer-events: auto; }
  .dock-row { width: max-content; gap: var(--sp-5); padding: var(--sp-2) var(--sp-4); background: color-mix(in srgb, var(--surface) 92%, transparent);
    backdrop-filter: blur(12px); border: 1px solid var(--line); border-radius: var(--r-pill); box-shadow: var(--e3); }
  .mic { width: 60px; height: 60px; } .mic svg { width: 28px; height: 28px; }
  .round { width: 44px; height: 44px; } .round svg { width: 20px; height: 20px; }
  .status { width: max-content; max-width: 100%; margin: var(--sp-2) auto 0; padding: 2px var(--sp-3); border-radius: var(--r-pill); background: color-mix(in srgb, var(--surface) 92%, transparent); }
  .status:empty { display: none; }
  .text-form, .photo-strip, .followup { background: var(--surface); padding: var(--sp-2); border-radius: var(--r-lg); box-shadow: var(--e2); }
  .party-view { left: auto; right: 0; width: var(--panel); max-width: none; margin: 0; border-left: 1px solid var(--line); box-shadow: var(--e3); padding-bottom: 170px; }
  .pv-form { left: auto; right: 0; width: var(--panel); max-width: none; margin: 0; }
  body.pv-open { overflow: auto; }
  body.pv-open .dock { display: block; right: var(--panel); }
  .sheet { align-items: center; }
  .sheet-body { border-radius: var(--r-xl); max-height: 86vh; }
}
```
