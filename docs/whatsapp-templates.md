# WhatsApp templates (Munshi)

Munshi sends WhatsApp messages from BlackPrism's WhatsApp Business account, the same way PrismGo and CareLoop do: through the WhatsApp Cloud API, using templates approved in WhatsApp Manager → Message templates. The code is in `lib/auth.js` (login codes) and `lib/messaging.js` (everything else).

**Account (checked 2 Dec 2026):** BlackPrism WhatsApp account `2039642930247736`, sender **+91 70014 41439** (phone number ID `1267308809792402`), status Connected, quality High. Messaging limit **250 business-initiated conversations per rolling 24 hours** until business verification (in progress) completes or the number reaches 1,000 unique customers in 7 days; the next tier is 2,000.

## Templates

| Template | Category | Languages | Status | Used for |
|---|---|---|---|---|
| `login_code` | Authentication | English | **Approved** (shared with PrismGo) | Login by WhatsApp code |
| `munshi_payment_reminder` | Utility | English, Hindi | **To submit** | A shop's payment reminder to its customer, with the "Get Munshi" button (growth loop) |

### `login_code` (already approved)

Meta's authentication template with a Copy code button: "{{1}} is your verification code. For your security, do not share this code. Expires in 5 minutes." Munshi uses it as it is; nothing to submit. (Optional later: a Hindi copy, like `careloop_login_code` has.)

### `munshi_payment_reminder` (submit in English and Hindi)

Create once as **English** (`en`), then add a **Hindi** (`hi`) language to the same template. Category: **Utility**.

**English**

- Body: `Hello {{1}}, {{2}} has sent you a payment reminder. Amount pending: {{3}}. Please pay by {{4}}. Thank you.`
- Footer: `Sent with Munshi, the free voice khata app`
- Button (Visit website, dynamic URL): text `Get Munshi`, URL `https://munshi.blackprism.in/get?ref={{1}}`

**Hindi**

- Body: `नमस्ते {{1}}, {{2}} ने आपको भुगतान की याद दिलाई है। बाकी राशि: {{3}}। कृपया {{4}} तक जमा करें। धन्यवाद।`
- Footer: `Munshi से भेजा गया · मुफ़्त वॉइस खाता ऐप`
- Button (Visit website, dynamic URL): text `Munshi पाएँ`, URL `https://munshi.blackprism.in/get?ref={{1}}`

**Samples** (Meta asks for these): body `Sharma ji` · `Gupta Kirana Store` · `₹1,150` · `5 Dec`; URL `a1b2c3d4e5`.

**What the code fills in** (`reminderMessage` in `lib/messaging.js`): customer name, shop name, amount, due date (or "as soon as possible" / "जल्द से जल्द"), and a 10-character code for the shop that sent it, so a customer who installs Munshi from the button is credited to that shop.

**Why it is written this way.** CareLoop's `careloop_followup_invite` was rejected in both languages: its body asked the person to open the app and sign in, with a link in the text. Meta treats an invitation to use an app as promotional, not utility. So this body is only about the payment; the app is mentioned in the footer and the button. If Meta still moves it to **Marketing**, it will be approved but each message costs more and needs marketing opt-in; reply with this explanation, or drop the button and keep the footer.

## Settings (Render → munshi → Environment)

Munshi's API runs on **Render** (service `munshi`, Singapore, Blueprint `render.yaml`) at **https://api.munshi.blackprism.in** (CNAME `api.munshi` at Namecheap → `munshi-rwv7.onrender.com`), like PrismGo's API. The web pages are on **Vercel** at **https://munshi.blackprism.in**, which forwards `/api/*` to Render (`vercel.json`), so the web app, `/get` and the template button keep using `munshi.blackprism.in`. Non-secret values are in `render.yaml`; set the secrets (`WHATSAPP_ACCESS_TOKEN`, `ANTHROPIC_API_KEY`, `SUPABASE_SERVICE_ROLE_KEY`) in the Render dashboard. Android release builds use `--dart-define=API_BASE=https://api.munshi.blackprism.in`.

```
WHATSAPP_PHONE_NUMBER_ID=1267308809792402
WHATSAPP_ACCESS_TOKEN=<permanent token of a system user with the BlackPrism WhatsApp account>
WHATSAPP_OTP_TEMPLATE=login_code
AUTH_SECRET=<long random string, same on every instance>

# Only after munshi_payment_reminder is approved:
MESSAGING_PROVIDER=whatsapp
WHATSAPP_REMINDER_TEMPLATE=munshi_payment_reminder
WHATSAPP_REMINDER_LANGS=en,hi
DAILY_REMINDERS=50

# Once the apps are in the stores (the /get page sends phones there):
PLAY_STORE_URL=https://play.google.com/store/apps/details?id=in.blackprism.munshi
APP_STORE_URL=
```

### Meta setup (done 4 Dec 2026)

Like PrismGo (`prismgo-api`) and CareLoop (`careloop-api`), Munshi has its own Meta app and system user, so its token can be revoked without breaking the others.

- **App:** `Munshi` (ID `4806284416324767`), owned by BlackPrism Private Limited, use case "Connect with customers through WhatsApp". In its WhatsApp → Production setup, the BlackPrism account has **Subscribe webhooks** on, which links the app to the account.
- **System user:** `munshi-api` (ID `61597274847696`, Employee). It has full access to these assets:
  - App: Munshi.
  - WhatsApp accounts: BlackPrism.
  - **Messaging accounts → Linked accounts: BlackPrism.** Without this asset, sends fail with `(#10) Viewer cannot access the provided Paid Message Account`.
- **Token:** generated for munshi-api on the Munshi app, set to never expire, with `whatsapp_business_messaging` and `whatsapp_business_management`. It is stored only in Render as `WHATSAPP_ACCESS_TOKEN`.

After changing any key in Render, use **Save, rebuild, and deploy**, or start a Manual Deploy. Saving alone doesn't restart the API. `GET /api/health` shows `"sync":true` and `"whatsapp":true` once both keys are live.

## How reminders choose a route

- `MESSAGING_PROVIDER` unset (default): the Remind button opens the shop's own WhatsApp with the message ready (free, from the shop's number). The text ends with "Sent with Munshi · free digital khata: …/get?ref=wa".
- `MESSAGING_PROVIDER=whatsapp` and the shop is logged in and the customer has a number: Munshi sends the approved template from +91 70014 41439. If that fails (limit, error), it falls back to the shop's own WhatsApp.
- `MESSAGING_PROVIDER=console`: development; messages are only written to the server log.

Each shop can send at most `DAILY_REMINDERS` per day from Munshi's number (default 50). Every template message is a paid utility conversation on the BlackPrism account.

## Consent

Meta requires the person receiving a business-initiated message to have agreed to hear from the business. The customer gave their number to the shop, not to Munshi, so keep the shop's own-WhatsApp route as the default for new shops, and use Munshi's number for shops that confirm their customers expect reminders from them.
