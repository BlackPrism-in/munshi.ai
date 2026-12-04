# Munshi — design system

The web app's whole visual language lives in `public/style.css`, in six layers:

1. **Tokens**: raw palette (primitives), then semantic roles for light and dark
2. **Base**: reset, type, links, focus
3. **App shell**: header, tabs / sidebar, main, voice dock
4. **Components**: buttons, fields, cards, lists, tags, segmented control, stats, tables, sheets, toast
5. **Screens**: dashboard, khata, party ledger, bills, reports, confirm sheet, onboarding, login, setup chat
6. **Responsive, print, reduced motion**

## Principles

- **Voice first.** The mic is the one action always on screen. On phones it sits in a bottom dock; on desktop it floats as a pill so the content stays visible.
- **Money is the hero.** Balances use the largest type, tabular numbers and a fixed colour meaning:
  - **Red** (`--recv`) means *you will get*: the customer owes the shop.
  - **Green** (`--pay`) means *you will give*, or money received.
- **One primary button per view.** Other buttons are `ghost`. `ok` and `danger` are kept for money in and money out.
- **Readable in 5 languages.** Devanagari and Bengali are taller and wider than Latin, so containers wrap rather than clip. Nothing relies on a fixed text width.
- **Touch first.** Every control is at least 44 px tall (`--tap`), and the main money buttons are 48 px.
- **Calm surfaces, one bold panel.** Sage-paper page, white cards, green-tinted hairlines and flat shadows. The only bold surface is the dashboard money hero on `--brand-deep`. Colour is reserved for meaning: brand, money, attention.
- **Type.** Baloo 2 (`--font-display`) for the wordmark, headings and every rupee amount; Mukta (`--font`) for body text and controls. Both are by Ek Type, cover Devanagari, and are self-hosted in `public/fonts/` (`fonts.css`) so the CSP stays `default-src 'self'` and the PWA works offline. Table heads and labels are sentence case, never all caps.

## Rules

1. Below layer 1, use semantic tokens (`--surface`, `--ink`, `--brand`…), never a raw hex. A new colour goes into the primitives first, then gets a role.
2. Spacing uses the 4 px scale only: `--sp-1` 4, `--sp-2` 8, `--sp-3` 12, `--sp-4` 16, `--sp-5` 20, `--sp-6` 24, `--sp-8` 32, `--sp-10` 40.
3. Type uses the scale only:

| Token | Size | Use |
|---|---|---|
| `--fs-xs` | 13 | labels, chips |
| `--fs-sm` | 15 | secondary text, small buttons, table heads |
| `--fs-md` | 17 | body (Mukta sets small, so the base is 17; never smaller for inputs, so iOS doesn't zoom) |
| `--fs-lg` | 19 | readback, card titles |
| `--fs-xl` | 22 | page and section titles |
| `--fs-2xl` | 26 | stat values, OTP, phone hero amounts, wordmark |
| `--fs-3xl` | 32 | party balance |
| `--fs-4xl` | 44 | dashboard hero amounts, login and onboarding titles |

4. Corners use `--r-sm` 10 (thumbnails), `--r-md` 14 (fields, rows), `--r-lg` 20 (cards), `--r-xl` 28 (sheets, dialogs) or `--r-pill` (buttons, sidebar tabs, chips, WhatsApp, the dock).
5. Depth uses `--e1` for cards, `--e2` for popovers and toasts, and `--e3` for sheets, side panels and the floating dock. Don't stack shadows.
6. Motion uses `--dur-fast` 120 ms (hover, press) or `--dur` 220 ms (tabs, sheets), with `--ease`. Everything is switched off under `prefers-reduced-motion`.
7. Focus: every interactive element shows a 3 px `--focus` ring on keyboard focus. Never remove it without a replacement.
8. Contrast: all text and token pairs pass WCAG AA (4.5:1) in both themes. The lowest is grey secondary text on the page, at 5.6:1. Check new pairs before adding them.
9. Dark mode follows the operating system and only overrides semantic roles; components never need their own dark rules.
10. Icons are 24 px outline SVGs that use `currentColor` (20 px in the sidebar, class `ti`). Use emoji only as content (business types in the setup chat), never as UI icons.
11. Don't show the same figure twice on one screen. The header totals are hidden on the dashboard because the hero already shows them.

## Tokens

| Role | Light | Dark | Use |
|---|---|---|---|
| `--bg` | #f1f5f2 | #0c1512 | page (sage paper) |
| `--surface` | #ffffff | #13201b | cards, sheets, inputs |
| `--surface-2` | #e7ede9 | #1a2a23 | table heads, chips, hover |
| `--ink` | #15221c | #e6eee9 | text |
| `--muted` | #56665c | #9fb2a8 | secondary text |
| `--line` / `--line-strong` | #dae3dd / #c3cfc7 | #24352d / #33473d | hairlines / field borders |
| `--brand` | #0e6b4f | #3cc492 | primary actions, active nav, wordmark |
| `--brand-deep` | #0b5640 | #134a37 | dashboard money hero |
| `--brand-soft` / `--brand-tint` | #ecf6f1 / #d8f0e5 | #12291f / #183a2c | selected rows, icon wells, chat answers, mic halo |
| `--accent` | #f08a24 (saffron) | #f5a04a | needs attention, review, overdue |
| `--danger` | #b42318 | #ff8a7a | destructive actions, errors |
| `--recv` / `--pay` | #b42318 / #0e6b4f | #ff8a7a / #3cc492 | you will get / you will give |
| `--recv-on-deep` / `--pay-on-deep` | #ffb3a7 / #9fe6c4 | same | the money colours on `--brand-deep` |

## Patterns

- **Sidebar nav (desktop).** Logo and wordmark at the top; each tab has a 20 px outline icon (`.ti`, hidden in the phone tab strip). Tabs are pills; the active one gets `--brand-soft` and `--brand` text. A shop card (`.shop-card`: initial, shop name, owner) is pinned to the bottom of the sidebar and opens More; it is hidden on phones and in print.
- **Money hero.** The one bold surface: a `--brand-deep` panel with two big Baloo 2 figures side by side, each label led by a dot in its money colour (`--recv-on-deep`, `--pay-on-deep`). "View report" is a white outline pill. Under them an 8 px bar (`.hero-ratio`) shows the split: coral fill for what customers owe, mint track for what the shop owes, faint white when both are zero.
- **Stat strip.** `.kpis` is one card split into cells by hairlines, not separate cards. Cells wrap on narrow screens and the hairlines follow.
- **Person rows.** Every list of people starts with an initials circle (`.avatar`, 40 px; 36 px inside `.list.compact`).
- **Quick actions.** Four equal tiles; only "Speak" is solid brand green.

## Layout

| Width | Layout |
|---|---|
| Up to 520 px | Single column. The hero splits into two figures with the report button below. Ledger search gets its own row. |
| 521–959 px | Single column, up to 720 px wide. |
| 960 px and wider | 248 px sidebar with icons, content up to 1180 px, two-column dashboard, ledger as a 560 px side panel (the list narrows beside it rather than being covered), floating voice pill, sheets as centred dialogs. |

## Adding a screen

Build it from the existing components (`card`, `form`, `list`, `kpis`, `seg`, `results`, buttons) before writing new CSS. If something new is needed, add it to layer 4 as a reusable component using tokens only, then use it in layer 5.

## Android app

The Flutter app in `mobile/` uses the same "Calm paper" tokens and patterns, and follows the phone's light or dark setting.

- `mobile/lib/theme.dart`: the tokens above as a `MunshiColors` theme extension (`context.mc.brand`, `context.mc.recv`, …) and `munshiTheme(brightness)` for app bars, cards, inputs, buttons and sheets. `brandDeep` is the fixed deep green behind full-screen intro, login and lock screens.
- `mobile/lib/ui.dart`: shared pieces matching the patterns above: `MoneyHero` (dot labels and ratio bar), `StatStrip` / `StatGrid` (one card split by hairlines), `Initials`, `WaPill` (WhatsApp Remind) and `DueChip`.

When a colour changes here, change it in `theme.dart` too. Don't hard-code colours in screens; read them from `context.mc`.
