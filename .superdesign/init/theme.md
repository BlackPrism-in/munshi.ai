# Theme
## Part 1 — token summary
Light: bg #f6f7f4, surface #fff, surface-2 #eef0ec, ink #1b1f1d, muted #5f6b66, line #e2e6e1, line-strong #cdd3cc, brand #0f5132 (deep green), brand-hover #0b3d26, brand-soft #eef8f1, brand-tint #dcf3e4, accent #e0a100 amber, danger #b42318, recv (you will get) #b42318 red, pay (you will give) #146c43 green, WhatsApp #25d366.
Dark: bg #0e1311, surface #161d19, surface-2 #1d2621, ink #e8ece9, muted #a2aea8, line #27312c, brand #4cc38a, recv #ff8a7a, pay #4cc38a.
Font: system-ui stack incl. Noto Sans Devanagari/Bengali. Type scale 12/14/16/18/20/24/30/36. Spacing 4px scale. Radius 8/12/16/20/pill. Shadows e1/e2/e3. Tap target 44px. Breakpoints 420/520/620/960.

## Part 2 — raw tokens (style.css lines 1-98)
```css
/* =====================================================================================================
   Munshi web — design system
   Layers: 1 tokens (primitives → semantic roles, light + dark) · 2 base · 3 app shell · 4 components ·
           5 screens · 6 responsive / print / motion.
   Rules: use semantic tokens only (never raw hex below layer 1) · spacing on the 4 px scale · type from the
   scale · every control ≥ 44 px tall on touch · visible focus ring · money = tabular numbers, red = you will
   get (customer owes), green = you will give / received. See docs/design-system.md.
   ===================================================================================================== */

/* ---------- 1. Tokens ---------- */
:root {
  /* Primitives */
  --green-950: #062b16; --green-900: #0b3d26; --green-800: #0f5132; --green-700: #146c43; --green-600: #198754;
  --green-300: #7fd0a5; --green-200: #b7e4c9; --green-100: #dcf3e4; --green-50: #eef8f1;
  --neutral-0: #ffffff; --neutral-25: #fbfbf9; --neutral-50: #f6f7f4; --neutral-100: #eef0ec; --neutral-200: #e2e6e1;
  --neutral-300: #cdd3cc; --neutral-500: #78837d; --neutral-600: #5f6b66; --neutral-700: #3e4843; --neutral-900: #1b1f1d;
  --red-700: #b42318; --red-600: #c0392b; --red-50: #fdecea;
  --amber-500: #e0a100; --amber-100: #fff1c7; --amber-50: #fff8e6;
  --wa-500: #25d366; --wa-950: #062b16;

  /* Semantic roles (light) */
  --bg: var(--neutral-50);            /* page */
  --surface: var(--neutral-0);        /* cards, sheets, inputs */
  --surface-2: var(--neutral-100);    /* subtle fills, table heads, chips */
  --ink: var(--neutral-900);          /* body text */
  --muted: var(--neutral-600);        /* secondary text (5.3:1 on bg) */
  --line: var(--neutral-200);         /* hairlines */
  --line-strong: var(--neutral-300);  /* input borders */
  --brand: var(--green-800);
  --brand-hover: var(--green-900);
  --brand-soft: var(--green-50);      /* selected rows, tints */
  --brand-tint: var(--green-100);
  --on-brand: #ffffff;
  --accent: var(--amber-500);         /* attention, review */
  --accent-soft: var(--amber-50);
  --danger: var(--red-700);
  --danger-soft: var(--red-50);
  --ok: var(--green-700);
  --recv: var(--red-700);             /* "you will get" */
  --pay: var(--green-700);            /* "you will give" / money in */
  --focus: color-mix(in srgb, var(--brand) 45%, transparent);
  --scrim: rgb(10 20 15 / .48);

  /* Legacy names kept so older rules and pages keep working */
  --card: var(--surface); --brand-2: var(--green-600);

  /* Type */
  --font: system-ui, -apple-system, "Segoe UI", Roboto, "Noto Sans", "Noto Sans Devanagari", "Noto Sans Bengali", sans-serif;
  --fs-xs: .75rem;   /* 12 */  --fs-sm: .875rem; /* 14 */  --fs-md: 1rem;     /* 16 */
  --fs-lg: 1.125rem; /* 18 */  --fs-xl: 1.25rem; /* 20 */  --fs-2xl: 1.5rem;  /* 24 */
  --fs-3xl: 1.875rem;/* 30 */  --fs-4xl: 2.25rem;/* 36 */
  --lh-tight: 1.2; --lh: 1.5;

  /* Space (4 px scale) */
  --sp-1: 4px; --sp-2: 8px; --sp-3: 12px; --sp-4: 16px; --sp-5: 20px; --sp-6: 24px; --sp-8: 32px; --sp-10: 40px;

  /* Shape, depth, motion, size */
  --r-sm: 8px; --r-md: 12px; --r-lg: 16px; --r-xl: 20px; --r-pill: 999px;
  --e1: 0 1px 2px rgb(16 24 20 / .05), 0 1px 3px rgb(16 24 20 / .06);
  --e2: 0 4px 12px rgb(16 24 20 / .08), 0 2px 4px rgb(16 24 20 / .05);
  --e3: 0 12px 32px rgb(16 24 20 / .16), 0 4px 8px rgb(16 24 20 / .06);
  --shadow: var(--e1);
  --dur-fast: 120ms; --dur: 200ms; --ease: cubic-bezier(.2, .7, .2, 1);
  --tap: 44px;
  --sidebar: 240px; --content-max: 1180px; --panel: min(560px, 46vw);
  color-scheme: light dark;
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #0e1311; --surface: #161d19; --surface-2: #1d2621; --ink: #e8ece9; --muted: #a2aea8;
    --line: #27312c; --line-strong: #36423b;
    --brand: #4cc38a; --brand-hover: #6ad3a0; --brand-soft: #15291f; --brand-tint: #1b3a2a; --on-brand: #062b16;
    --accent: #f2b72a; --accent-soft: #2b2412; --danger: #ff8a7a; --danger-soft: #3a1a17; --ok: #4cc38a;
    --recv: #ff8a7a; --pay: #4cc38a; --brand-2: #3fb57d; --scrim: rgb(0 0 0 / .6);
    --e1: 0 1px 2px rgb(0 0 0 / .4); --e2: 0 4px 14px rgb(0 0 0 / .45); --e3: 0 14px 36px rgb(0 0 0 / .6);
  }
}

/* ---------- 2. Base ---------- */
* { box-sizing: border-box; }
html, body { margin: 0; background: var(--bg); color: var(--ink); font: var(--fs-md)/var(--lh) var(--font); -webkit-font-smoothing: antialiased; }
body { padding-bottom: 190px; max-width: 720px; margin: 0 auto; }
h1, h2, h3 { line-height: var(--lh-tight); letter-spacing: -.01em; }
h1 { margin: 0; font-size: var(--fs-xl); font-weight: 800; }
h2 { font-size: var(--fs-xl); font-weight: 700; margin: var(--sp-6) 0 var(--sp-3); }
h3 { font-size: var(--fs-md); font-weight: 700; margin: var(--sp-6) 0 var(--sp-2); }
p { margin: 0 0 var(--sp-3); }
a { color: var(--brand); }
button, input, select, textarea { font: inherit; color: inherit; }
:focus-visible { outline: 3px solid var(--focus); outline-offset: 2px; }
::selection { background: var(--brand-tint); }
.sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(0 0 0 0); }
.muted { color: var(--muted); } .small { font-size: var(--fs-sm); }
.row { display: flex; align-items: center; flex-wrap: wrap; } .gap { gap: var(--sp-2); } .end { justify-content: flex-end; }
.grow { flex: 1; min-width: 0; }
.wide { width: 100%; margin: var(--sp-3) 0 var(--sp-1); }
.timer, .amt, strong[id^="d-"], .kpi strong, .hero-cell strong, .results td, .ledger td, .bill-totals { font-variant-numeric: tabular-nums; }
[hidden] { display: none !important; }
```
