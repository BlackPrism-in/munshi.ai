# Components (vanilla HTML + CSS, no framework)
Framework: none. Vanilla JS PWA, no build step. CSS approach: one token-based stylesheet `public/style.css`. Components are CSS classes applied to plain HTML; JS (`public/app.js`, `profile.js`, `biz.js`) renders list rows with these classes.

## Component CSS (public/style.css layer 4, lines 142-247)
```css
/* ---------- 4. Components ---------- */
/* Buttons: primary (one per view), ghost (secondary), ok / danger (money in / out), wa (WhatsApp) */
button.primary, button.ghost, button.ok, button.danger, .wa, a.small-btn {
  display: inline-flex; align-items: center; justify-content: center; gap: var(--sp-2); min-height: var(--tap); padding: 0 var(--sp-4);
  border-radius: var(--r-md); border: 1px solid transparent; font-weight: 600; line-height: 1.2; cursor: pointer; text-decoration: none;
  transition: background var(--dur-fast), border-color var(--dur-fast), transform var(--dur-fast); }
button.primary { background: var(--brand); color: var(--on-brand); }
button.primary:hover { background: var(--brand-hover); }
button.ghost, a.small-btn { background: var(--surface); border-color: var(--line-strong); color: var(--ink); }
button.ghost:hover, a.small-btn:hover { background: var(--surface-2); }
button.ghost.danger, .small-btn.danger { color: var(--danger); background: var(--surface); border-color: var(--line-strong); }
button.ghost.danger:hover { background: var(--danger-soft); border-color: color-mix(in srgb, var(--danger) 40%, transparent); }
button.ok { background: var(--ok); color: var(--on-brand); }
button.danger { background: var(--danger); color: #fff; }
button:disabled { opacity: .5; cursor: not-allowed; }
button.primary:active, button.ghost:active, button.ok:active, button.danger:active { transform: scale(.98); }
.wa { background: var(--wa-500); color: var(--wa-950); font-size: var(--fs-sm); min-height: 36px; padding: 0 var(--sp-3); border-radius: var(--r-pill); }
.wa:hover { filter: brightness(.95); }
.small-btn { min-height: 36px !important; padding: 0 var(--sp-3) !important; font-size: var(--fs-sm); }
.icon-btn { background: var(--surface); border: 1px solid var(--line-strong); border-radius: var(--r-md); min-width: var(--tap); height: var(--tap);
  display: grid; place-items: center; cursor: pointer; text-decoration: none; color: inherit; font-size: var(--fs-md); transition: background var(--dur-fast); }
.icon-btn:hover { background: var(--surface-2); }
.icon-btn.del { min-width: 32px; height: 32px; font-size: var(--fs-sm); color: var(--muted); border-color: transparent; background: transparent; }
.icon-btn.del:hover { color: var(--danger); background: var(--danger-soft); }

/* Fields */
input, select, textarea { width: 100%; min-height: var(--tap); padding: var(--sp-2) var(--sp-3); border: 1px solid var(--line-strong); border-radius: var(--r-md);
  background: var(--surface); transition: border-color var(--dur-fast), box-shadow var(--dur-fast); }
input:hover, select:hover { border-color: var(--neutral-500); }
input:focus, select:focus, textarea:focus { outline: none; border-color: var(--brand); box-shadow: 0 0 0 3px var(--focus); }
input::placeholder { color: var(--muted); opacity: .8; }
input[type=checkbox], input[type=radio] { width: 18px; height: 18px; min-height: 0; accent-color: var(--brand); }
input[type=file] { padding: var(--sp-2); }
label { font-size: var(--fs-sm); color: var(--muted); }
details summary { cursor: pointer; color: var(--brand); font-weight: 600; min-height: var(--tap); display: flex; align-items: center; }
fieldset { border: 0; padding: 0; margin: 0; }

/* Surfaces */
.card, .bench-card { background: var(--surface); border: 1px solid var(--line); border-radius: var(--r-lg); padding: var(--sp-4); box-shadow: var(--e1); }
.form { display: grid; gap: var(--sp-3); margin: var(--sp-3) 0; }
.form label { display: grid; gap: var(--sp-1); font-weight: 500; }
.form.inline { grid-template-columns: 2fr 1fr 1fr auto auto; align-items: center; }
.grid2 { display: grid; grid-template-columns: 1fr 1fr; gap: var(--sp-3); }
.grid2 label { display: grid; gap: var(--sp-1); }
.banner { display: flex; justify-content: space-between; align-items: center; gap: var(--sp-3); flex-wrap: wrap; margin-bottom: var(--sp-3);
  background: var(--accent-soft); border-color: color-mix(in srgb, var(--accent) 55%, transparent); }

/* Lists and rows */
.list { list-style: none; padding: 0; margin: var(--sp-3) 0; display: grid; gap: var(--sp-2); }
.list li { background: var(--surface); border: 1px solid var(--line); border-radius: var(--r-md); padding: var(--sp-3) var(--sp-4); box-shadow: var(--e1); }
.list.compact { gap: 0; margin: 0; }
.list.compact li { padding: var(--sp-3) 0; border: 0; border-bottom: 1px solid var(--line); border-radius: 0; box-shadow: none; background: transparent; }
.list.compact li:last-child { border-bottom: 0; }
.party-row, .party-head { display: flex; align-items: center; gap: var(--sp-3); cursor: pointer; }
.party-head { justify-content: space-between; }
.list li:has(.party-row):hover { border-color: var(--line-strong); }
.party-name { font-weight: 600; }
.party-sub { font-size: var(--fs-sm); color: var(--muted); }
.party-body { margin-top: var(--sp-3); border-top: 1px dashed var(--line); padding-top: var(--sp-2); display: none; }
li.open .party-body { display: block; }
.party-actions { margin-top: var(--sp-2); flex-wrap: nowrap; } .party-actions input { flex: 1; }
.entry { display: flex; justify-content: space-between; font-size: var(--fs-sm); padding: var(--sp-1) 0; gap: var(--sp-2); }
.log li { font-size: var(--fs-sm); }
.avatar { width: 40px; height: 40px; border-radius: 50%; display: grid; place-items: center; flex: none; background: var(--brand-tint); color: var(--brand); font-weight: 700; }
.amt { font-weight: 700; white-space: nowrap; text-align: right; }
.amt.big { font-size: var(--fs-3xl); display: block; line-height: var(--lh-tight); }
.amt.recv, .recv { color: var(--recv); } .amt.pay, .pay { color: var(--pay); }
.empty { color: var(--muted); text-align: center; padding: var(--sp-10) var(--sp-4); }
.empty em { color: var(--ink); font-style: normal; font-weight: 600; }

/* Tags */
.badge, .chip { display: inline-flex; align-items: center; font-size: var(--fs-xs); font-weight: 700; padding: 2px var(--sp-2); border-radius: var(--r-pill);
  background: var(--surface-2); color: var(--ink); }
.badge { margin-bottom: var(--sp-1); }
.badge.warn, .chip.warn { background: var(--accent); color: var(--neutral-900); }
.count { font-size: var(--fs-xs); opacity: .8; margin-left: var(--sp-1); }

/* Segmented control */
.seg { display: grid; grid-template-columns: 1fr 1fr; background: var(--surface-2); border-radius: var(--r-md); padding: var(--sp-1); gap: var(--sp-1); }
.seg button { border: 0; background: transparent; min-height: 40px; border-radius: calc(var(--r-md) - 4px); cursor: pointer; color: var(--muted); font-weight: 600; transition: background var(--dur-fast); }
.seg button.active { background: var(--surface); color: var(--brand); box-shadow: var(--e1); }

/* Stats */
.kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: var(--sp-3); margin: var(--sp-3) 0; }
.kpi { background: var(--surface); border: 1px solid var(--line); border-radius: var(--r-md); padding: var(--sp-3) var(--sp-4); }
.kpi .lbl { display: block; font-size: var(--fs-xs); color: var(--muted); margin-bottom: 2px; }
.kpi strong { font-size: var(--fs-xl); }

/* Tables */
.table-wrap { overflow-x: auto; }
.results, .bill-lines { width: 100%; border-collapse: collapse; font-size: var(--fs-sm); }
.results th, .bill-lines th { text-align: left; font-size: var(--fs-xs); font-weight: 600; text-transform: uppercase; letter-spacing: .04em; color: var(--muted);
  background: var(--surface-2); padding: var(--sp-2) var(--sp-3); }
.results td, .bill-lines td { text-align: left; padding: var(--sp-2) var(--sp-3); border-bottom: 1px solid var(--line); }
.results tbody tr:hover { background: var(--brand-soft); }
.bill-lines .r, .results .r { text-align: right; white-space: nowrap; }
#week-table td:nth-child(n+2), #week-table th:nth-child(n+2) { text-align: right; }

/* Overlays */
.sheet { position: fixed; inset: 0; background: var(--scrim); display: flex; align-items: flex-end; justify-content: center; z-index: 10; animation: fade-in var(--dur) var(--ease); }
.sheet[hidden] { display: none; }
.sheet-body { background: var(--surface); width: 100%; max-width: 720px; border-radius: var(--r-xl) var(--r-xl) 0 0; padding: var(--sp-5) var(--sp-4) calc(var(--sp-5) + env(safe-area-inset-bottom));
  max-height: 88vh; overflow: auto; box-shadow: var(--e3); animation: sheet-up var(--dur) var(--ease); }
@keyframes sheet-up { from { transform: translateY(24px); opacity: .6; } }
.toast { position: fixed; top: var(--sp-4); left: 50%; transform: translateX(-50%); background: var(--ink); color: var(--bg); padding: var(--sp-3) var(--sp-4);
  border-radius: var(--r-md); z-index: 60; max-width: 90vw; box-shadow: var(--e2); font-weight: 500; }
```

## Row markup rendered by app.js
```js
156:      return `<li class="party-row" data-k="${esc(k)}" tabindex="0">
157:        <span class="avatar">${esc(p.name.slice(0, 1).toUpperCase())}</span>
160:        <div class="amt ${cls}">${fmt(p.balance)}<div class="party-sub">${what}</div></div>
169:      return `<li class="party-row" data-item="${esc(k)}"><span class="avatar">${esc(i.name.slice(0, 1).toUpperCase())}</span><div class="grow"><div class="party-name">${esc(i.name)}</div><div class="party-sub">${esc(meta) || esc(I18N.tr("Price aur GST jodne ke liye dabayein"))}</div></div>
170:       <span class="amt ${low ? "recv" : ""}">${esc(i.qty)} ${esc(i.unit)}${low ? '<div class="party-sub">kam hai</div>' : ""}</span></li>`;
202:    $("#d-kpis").innerHTML = kp.map(([l, v, c]) => `<div class="kpi"><span class="lbl">${l}</span><strong class="${c}">${v}</strong></div>`).join("");
215:    $("#d-overdue").innerHTML = overdue.slice(0, 6).map((p) => `<li class="party-row" data-k="${esc(keyOf(p.name))}"><div class="grow"><div class="party-name">${esc(p.name)}</div><div class="party-sub">${esc(I18N.tr("due"))} ${esc(fmtDue(dueOf(p)))}</div></div><span class="amt recv">${fmt(p.balance)}</span><a class="wa" target="_blank" rel="noopener" href="${waLink(p, waText(p))}">Remind</a></li>`).join("");
218:    $("#d-recent").innerHTML = recent.map((e) => `<li class="party-row" data-k="${esc(keyOf(e.party))}"><div class="grow"><div class="party-name">${esc(e.party)}</div><div class="party-sub">${esc(LABEL[e.type] || e.type)} · ${dateStr(e.t)} · ${esc(e.source)}</div></div><span class="amt ${e.delta > 0 ? "recv" : "pay"}">${fmt(e.delta)}</span></li>`).join("");
221:    $("#d-top").innerHTML = top.map(([k, p]) => `<li class="party-row" data-k="${esc(k)}"><span class="avatar">${esc(p.name.slice(0, 1).toUpperCase())}</span><div class="grow party-name">${esc(p.name)}</div><span class="amt recv">${fmt(p.balance)}</span></li>`).join("") || '<li class="muted">Koi baaki nahi.</li>';
239:    $("#kpis").innerHTML = kpis.map(([l, v, c]) => `<div class="kpi"><span class="lbl">${l}</span><strong class="${c}">${v}</strong></div>`).join("");
250:    $("#top-dues").innerHTML = top.map(([k, p]) => `<li class="party-row" data-k="${esc(k)}"><div class="grow party-name">${esc(p.name)}</div><span class="amt recv">${fmt(p.balance)}</span></li>`).join("") || '<li class="muted">Koi baaki nahi.</li>';
252:      `<li class="party-row" data-k="${esc(keyOf(p.name))}"><div class="grow"><div class="party-name">${esc(p.name)}</div><div class="party-sub">due ${esc(fmtDue(dueOf(p)))}</div></div>
253:       <span class="amt recv">${fmt(p.balance)}</span><a class="wa" target="_blank" rel="noopener" href="${waLink(p, waText(p))}">Remind</a></li>`).join("");
```
