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
- **Calm surfaces.** Off-white page, white cards, hairline borders and soft shadows. Colour is reserved for meaning: brand, money, attention.

## Rules

1. Below layer 1, use semantic tokens (`--surface`, `--ink`, `--brand`…), never a raw hex. A new colour goes into the primitives first, then gets a role.
2. Spacing uses the 4 px scale only: `--sp-1` 4, `--sp-2` 8, `--sp-3` 12, `--sp-4` 16, `--sp-5` 20, `--sp-6` 24, `--sp-8` 32, `--sp-10` 40.
3. Type uses the scale only:

| Token | Size | Use |
|---|---|---|
| `--fs-xs` | 12 | labels, chips, table heads |
| `--fs-sm` | 14 | secondary text, small buttons |
| `--fs-md` | 16 | body (never smaller for inputs, so iOS doesn't zoom) |
| `--fs-lg` | 18 | readback, list titles in panels |
| `--fs-xl` | 20 | page and section titles, stat values |
| `--fs-2xl` | 24 | OTP, phone hero amounts |
| `--fs-3xl` | 30 | party balance, onboarding titles |
| `--fs-4xl` | 36 | dashboard hero amounts |

4. Corners use `--r-sm` 8 (thumbnails), `--r-md` 12 (buttons, fields, rows), `--r-lg` 16 (cards), `--r-xl` 20 (sheets, dialogs) or `--r-pill` (chips, WhatsApp, the dock).
5. Depth uses `--e1` for cards, `--e2` for popovers and toasts, and `--e3` for sheets, side panels and the floating dock. Don't stack shadows.
6. Motion uses `--dur-fast` 120 ms (hover, press) or `--dur` 200 ms (tabs, sheets), with `--ease`. Everything is switched off under `prefers-reduced-motion`.
7. Focus: every interactive element shows a 3 px `--focus` ring on keyboard focus. Never remove it without a replacement.
8. Contrast: all text and token pairs pass WCAG AA (4.5:1) in both themes. The lowest is grey secondary text on the page, at 5.2:1. Check new pairs before adding them.
9. Dark mode follows the operating system and only overrides semantic roles; components never need their own dark rules.
10. Icons are 24 px outline SVGs that use `currentColor` (20 px in the sidebar, class `ti`). Use emoji only as content (business types in the setup chat), never as UI icons.
11. Don't show the same figure twice on one screen. The header totals are hidden on the dashboard because the hero already shows them.

## Tokens

| Role | Light | Dark | Use |
|---|---|---|---|
| `--bg` | #f6f7f4 | #0e1311 | page |
| `--surface` | #ffffff | #161d19 | cards, sheets, inputs |
| `--surface-2` | #eef0ec | #1d2621 | table heads, chips, hover |
| `--ink` | #1b1f1d | #e8ece9 | text |
| `--muted` | #5f6b66 | #a2aea8 | secondary text |
| `--line` / `--line-strong` | #e2e6e1 / #cdd3cc | #27312c / #36423b | hairlines / field borders |
| `--brand` | #0f5132 | #4cc38a | primary actions, active nav |
| `--brand-soft` / `--brand-tint` | #eef8f1 / #dcf3e4 | #15291f / #1b3a2a | selected rows, icon wells, chat answers |
| `--accent` | #e0a100 | #f2b72a | needs attention, review, overdue |
| `--danger` | #b42318 | #ff8a7a | destructive actions, errors |
| `--recv` / `--pay` | #b42318 / #146c43 | #ff8a7a / #4cc38a | you will get / you will give |

## Patterns

- **Sidebar nav (desktop).** Logo and wordmark at the top; each tab has a 20 px outline icon (`.ti`, hidden in the phone tab strip). The active tab gets `--brand-soft` plus a 3 px `--brand` bar on its left edge. A shop card (`.shop-card`: initial, shop name, owner) is pinned to the bottom of the sidebar and opens More; it is hidden on phones and in print.
- **Money hero.** Two big figures side by side, each label led by a dot in its money colour (red get, green give). "View report" is a quiet text-style button, not a boxed one. Under them a 6 px bar (`.hero-ratio`) shows the split: red fill for what customers owe, green track for what the shop owes, grey when both are zero.
- **Stat strip.** `.kpis` is one card split into cells by hairlines, not separate cards. Cells wrap on narrow screens and the hairlines follow.
- **Person rows.** Every list of people starts with an initials circle (`.avatar`, 40 px; 36 px inside `.list.compact`).
- **Quick actions.** Four equal tiles; only "Speak" is solid brand green.

## Layout

| Width | Layout |
|---|---|
| Up to 520 px | Single column. The hero splits into two figures with the report button below. Ledger search gets its own row. |
| 521–959 px | Single column, up to 720 px wide. |
| 960 px and wider | 240 px sidebar with icons, content up to 1180 px, two-column dashboard, ledger as a 560 px side panel (the list narrows beside it rather than being covered), floating voice pill, sheets as centred dialogs. |

## Adding a screen

Build it from the existing components (`card`, `form`, `list`, `kpis`, `seg`, `results`, buttons) before writing new CSS. If something new is needed, add it to layer 4 as a reusable component using tokens only, then use it in layer 5.

## Android app

The Flutter app in `mobile/` uses the same "Calm paper" tokens and patterns, and follows the phone's light or dark setting.

- `mobile/lib/theme.dart`: the tokens above as a `MunshiColors` theme extension (`context.mc.brand`, `context.mc.recv`, …) and `munshiTheme(brightness)` for app bars, cards, inputs, buttons and sheets. `brandDeep` is the fixed deep green behind full-screen intro, login and lock screens.
- `mobile/lib/ui.dart`: shared pieces matching the patterns above: `MoneyHero` (dot labels and ratio bar), `StatStrip` / `StatGrid` (one card split by hairlines), `Initials`, `WaPill` (WhatsApp Remind) and `DueChip`.

When a colour changes here, change it in `theme.dart` too. Don't hard-code colours in screens; read them from `context.mc`.
