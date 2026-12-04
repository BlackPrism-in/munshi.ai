# Munshi — bolo ya photo lo, khata ho gaya

**Multimodal AI bookkeeper for India's small shops and distributors.**
A shopkeeper speaks in Hindi, Hinglish or Bangla-mix, or snaps a photo of a supplier bill or an old paper khata page. Gemini turns voice + image into ledger and stock entries. Munshi reads the entry back for confirmation and sends a WhatsApp payment reminder.

> "Sharma ji ko 20 kilo atta udhaar, 1150 rupaye, kal tak" → Credit · Sharma ji · ₹1,150 · atta −20 kg · due tomorrow

Built for **Build 2036, Frontier 06 — The Rise of New India (MSME digitisation)**.

- Demo video: _add link_
- Live app: _add link_

## Why

Khatabook and Vyapar proved Indian shops will adopt a digital khata, but every incumbent is tap-and-type. Even among tech-savvy retail MSMEs, only about 1 in 4 uses accounting software. Typing is the barrier. Munshi removes it:

| Input | Shopkeeper does | Munshi does |
| --- | --- | --- |
| Voice | Speaks the entry, can self-correct ("nahi nahi, 4 litre") | Credit / payment / stock entries, voice readback |
| Bill photo | Snaps the supplier bill | Purchase + stock-in for every line |
| Khata page photo | Snaps an old paper ledger page | Imports every customer's opening balance; unclear lines flagged |
| Voice + photo | Holds up the bill: "Gupta traders, aadha cash diya" | Purchase and part-payment in one step |

## Features

**Everything a shopkeeper expects from a digital khata**

- Customers and suppliers in separate tabs, with search and "baaki wale" / "due nikal gaya" filters
- Ledger page per party: "Diye (You gave)" / "Mile (You got)" manual entries with date and note, running balance, delete any entry (balance and stock reverse exactly)
- Add customers or suppliers with mobile number and opening balance; call and WhatsApp from their page
- WhatsApp payment reminders with your shop name and due date; statement share on WhatsApp; PDF statement via print
- Due dates and an overdue list with one-tap reminders
- Reports: today's udhaar and collection, this month's collection, total receivable, overdue amount, last 7 days, top dues
- Stock: automatic from credit sales and bills, plus manual stock in/out and low-stock warnings
- Shop profile, CSV export of the whole khata, works offline

**What only Munshi does**

- Voice entry in Hindi, Hinglish, Bangla-mix and Nepali-mix, including spoken corrections ("nahi nahi, 15 kilo")
- Supplier bill photo → purchase + stock-in
- Paper khata page photo → every customer's balance imported
- Ask by voice: "Sharma ji ka kitna baaki hai?"
- Speak on a party's page and the entry goes to that party
- Built-in speed test against a tap-and-type app

## Architecture

```mermaid
flowchart LR
  subgraph Phone["Phone (PWA, offline-first)"]
    MIC[Mic → 16 kHz WAV] --> REQ
    CAM[Camera → resized JPEG] --> REQ
    TXT[Typed text] --> REQ
    REQ[/POST /api/parse/] -.->|actions + readback| SHEET[Confirm sheet<br/>edit fields, voice readback]
    SHEET -->|"Haan, save karo"| LEDGER[(Local ledger<br/>parties · stock · log)]
    LEDGER --> WA[WhatsApp reminder<br/>wa.me link]
    LEDGER --> BENCH[Speed-test mode<br/>CSV export]
  end
  REQ --> API
  subgraph Server["Node.js container (any host)"]
    API[Express API<br/>validation · rate limit · security headers] --> GEM
  end
  GEM[Gemini multimodal<br/>audio + images + text<br/>JSON action schema] --> API
```

- **One AI call per entry.** Audio, photos and text go to Gemini together with the shop's existing customer names and stock, and come back as a typed list of actions (`add_credit`, `record_payment`, `make_payment`, `add_purchase`, `update_stock`, `import_khata`, `query_balance`) enforced by a JSON response schema.
- **Human in the loop.** Nothing is written until the shopkeeper confirms. Low-confidence or ambiguous fields are highlighted for review; amounts are never invented.
- **Local-first ledger.** The khata lives on the shopkeeper's phone (works offline, private by default). The server is stateless and only runs the AI step, so it scales horizontally and deploys anywhere.
- **Measurable.** The built-in Test tab times each entry against a tap-and-type app and exports CSV.

## Run locally

```bash
npm install
cp .env.example .env    # put your GEMINI_API_KEY in .env
npm run dev             # http://localhost:8080
```

No key yet? `npm run mock` runs the full UI with canned AI answers.

Microphone and camera need `localhost` or HTTPS.

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `GEMINI_API_KEY` | — | Required for real AI (without it the server runs in mock mode) |
| `GEMINI_MODELS` | `gemini-3.5-flash-lite,gemini-3.8-flash,gemini-3.7-flash` | Fallback chain: if a model is busy, times out or errors, the next is tried |
| `GEMINI_THINKING` | `low` | Thinking level for non-lite models (empty = model default) |
| `PER_MODEL_TIMEOUT_MS` | `12000` | Time allowed per model before falling back |
| `PORT` | `8080` | Port to listen on |
| `RATE_LIMIT_PER_MIN` | `30` | AI requests per IP per minute |
| `OTP_HOURLY_CAP` | `60` | WhatsApp login codes sent per hour, all users together (each is a paid message) |
| `OTP_DAILY_CAP` | `200` | WhatsApp login codes sent per day, all users together (keep it under Meta's daily tier) |
| `OTP_PHONE_DAILY_CAP` | `8` | Login codes per phone number per day (also 3 per 10 minutes) |
| `MOCK` | — | `1` = canned answers, no key needed |

## Live

- Web app: https://munshi.blackprism.in, on Vercel as a static site (`vercel.json`); it forwards `/api/*` to the API.
- API: https://api.munshi.blackprism.in, on Render (service `munshi`, Blueprint `render.yaml`, deploys on every push to `main`). Secrets live in Render → munshi → Environment. The Android app calls it directly (`--dart-define=API_BASE=https://api.munshi.blackprism.in`).

## AI

Claude (`claude-opus-5-5`, low effort) turns typed or spoken text and bill / khata photos into ledger actions via structured outputs, with a server-side refusal fallback. Voice is transcribed on the device (Android speech recognizer in the Flutter app, the browser's speech recognition on the web) in the chosen language, because the Claude API takes text and images, not audio. Set `GEMINI_API_KEY` as well to accept raw audio uploads.

## Deploy anywhere

It is one stateless Docker image with a health check at `/api/health`.

**Vercel (free)**

```bash
npx vercel@latest link --project munshi
npx vercel@latest env add ANTHROPIC_API_KEY production
npx vercel@latest env add AUTH_SECRET production
npx vercel@latest deploy --prod
```

**Google Cloud Run**

```bash
gcloud run deploy munshi --source . --region asia-south1 --allow-unauthenticated \
  --set-env-vars GEMINI_API_KEY=YOUR_KEY
```

**Any server with Docker**

```bash
docker build -t munshi .
docker run -d -p 8080:8080 -e GEMINI_API_KEY=YOUR_KEY --restart unless-stopped munshi
```

Put it behind HTTPS (Caddy, nginx, or the platform's TLS); browsers allow the mic only on HTTPS.

**Render / Railway / Fly.io:** point the service at this repo; it builds from the `Dockerfile`. Set `GEMINI_API_KEY` in the dashboard.

## Production notes

- Server: input validation and size limits, per-IP rate limit, CSP and security headers, JSON logs, graceful shutdown on SIGTERM, non-root container, health check.
- The API key stays on the server; the browser never sees it.
- Roadmap: phone-number login and encrypted cloud sync of the ledger (Firestore), WhatsApp Business API reminders, Gemini Live for streaming voice turn-taking, and a small fine-tuned open model for code-switched shop talk as a cheaper fallback parser.

## Speed test

Open the **Test** tab. Each tester enters the same 20-line script (`public/benchmark-script.js`) in Munshi and in a tap-and-type khata app; half start with each. The timer runs from Start to Saved, the evaluator marks each saved entry correct or wrong, and the tab shows average seconds per entry, errors and the percentage difference. Export the CSV for the deck.

## Licence

MIT
