# Munshi — design system (Superdesign context)

## Product context
Munshi is a voice/photo AI khata (credit ledger) for Indian small shops (kirana, hardware, medical). Shopkeepers speak ("Sharma ji ko 20 kilo atta udhaar, 1150") or photograph a bill/ledger page and the khata updates itself. UI in 5 languages: English, Hindi, Bengali, Nepali, Marathi (Devanagari and Bengali scripts are taller/wider). Users: shop owners aged 25-60, mostly on Android phones, sometimes on a shop desktop.
Key pages: Dashboard (money to get / give, quick actions, collect today), Ledger (customer list + per-party ledger panel with Gave/Got entry), Bills (GST invoices), Cashbook, Items, Reports, More (settings). Setup chat (conversational business onboarding). Intro onboarding (language choice).
JTBD: record a credit sale in under 5 seconds by voice; see who owes money and remind them on WhatsApp.

## Hard brand rules
- Brand: deep green #0f5132 (light) / #4cc38a (dark). Keep it.
- Money colours are fixed meaning: RED = "you will get" (customer owes the shop), GREEN = "you will give" / money received. Never swap, never use red/green decoratively.
- WhatsApp actions use #25d366 with dark text.
- Font: system-ui stack with Noto Sans Devanagari / Bengali. No decorative or serif fonts.
- Touch targets >= 44px. Body text 16px. Tabular numbers for money.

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
10. Icons are 24 px outline SVGs that use `currentColor`. Use emoji only as content (business types in the setup chat), never as UI icons.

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

## Layout

| Width | Layout |
|---|---|
| Up to 520 px | Single column. The hero splits into two figures with the report button below. Ledger search gets its own row. |
| 521–959 px | Single column, up to 720 px wide. |
| 960 px and wider | 240 px sidebar, content up to 1180 px, two-column dashboard, ledger as a 560 px side panel, floating voice pill, sheets as centred dialogs. |

## Adding a screen

Build it from the existing components (`card`, `form`, `list`, `kpis`, `seg`, `results`, buttons) before writing new CSS. If something new is needed, add it to layer 4 as a reusable component using tokens only, then use it in layer 5.
