# Munshi: go-to-market brief

How Munshi can win its first shops, how it can make money, what competitors did, and where Reddit fits.

Written December 2026. Numbers about competitors come from press and listing sites, not their own filings, unless marked. Anything marked *(unverified)* should be checked on the company's own site before you rely on it.

---

## 1. The short answer

1. **Your users are not on Reddit.** Kirana owners in Tier 2/3 towns use WhatsApp and YouTube. Reddit in India is young, urban and English-speaking. Use Reddit for feedback, credibility, early adopters and *the shop owner's son or daughter* (the person who installs apps for the family shop). Don't expect shop owners to come from it.
2. **The channel that built this category is the customer's own phone.** Khatabook grew through the SMS that each entry sent to the customer, with a link back to the app. For OkCredit, about 3 in 10 people receiving a reminder were themselves merchants (investor claim). Munshi's loop is **WhatsApp reminder → link → Munshi app on Android or iPhone** (section 6). The link is now in every reminder; the store pages, iOS app and install tracking are next (section 7, Phase 0a).
3. **Business model: free khata, paid AI.** Ledgers are free everywhere (Khatabook, OkCredit), so charging for the khata will fail. But every voice or photo entry costs you a Gemini call. So: free ledger and reminders, a monthly allowance of voice/photo entries, and a cheap yearly plan for unlimited AI. Later, distributor plans and payments/credit partnerships.
4. **Your edge is real but narrow.** Incumbents are tap-and-type. "Speak or photograph, it's done" is a 5-second demo, which is exactly what spreads on WhatsApp and YouTube Shorts. Small voice-khata apps are appearing in 2026 (Dukaan AI, Pilloo AI and others, all unverified), so the window is open but not empty.

---

## 2. What Munshi is (from the repo)

- Voice entry in Hindi, Hinglish, Bangla-mix and Nepali-mix, with spoken corrections
- Supplier bill photo → purchase and stock-in; paper khata page photo → every customer's opening balance
- Full digital khata: customers, suppliers, due dates, overdue list, WhatsApp reminders with a UPI link, statements, reports, stock
- PWA on the web plus an Android app; works offline
- Target: small shops and distributors (MSME digitisation)

**Positioning in one line:** *"Bolo ya photo lo, khata ho gaya."* The khata for people who hate typing.

---

## 3. Competitors: how they started and how they make money

| | Started | How they got the first users | How they make money |
|---|---|---|---|
| **Khatabook** | Team behind an SMS expense tracker (Kyte) that failed to grow outside metros. They found first-time internet users still kept paper khatas. They acquired a village-built khata app (about 60,000 users, from Nanded, Maharashtra) and relaunched it in 2018–19. Y Combinator S18. | Word of mouth between shopkeepers; **a transaction SMS to the customer for every entry, with a link back to the app**; 11+ languages including Hinglish; TikTok and YouTube influencer campaigns (secondary source). | Core app free. Revenue about ₹103 Cr in FY24 with a ₹116 Cr loss (press reports). Money comes from software/SaaS fees, payments and utility convenience fees, with lending as the big bet. |
| **OkCredit** | 2017, Bengaluru, by Harsh Pokharna, Gaurav Kumar and Aditya Prasad, after seeing their neighbourhood grocery store's paper credit book. Y Combinator S18. | **The founders went shop to shop in Bengaluru markets** asking owners to try it, then iterated on feedback. SMS/WhatsApp reminders with a payment link. Investor says 3 in 10 reminder recipients are merchants and each paid install brings 2 organic ones. | Free core app; premium add-ons and lending. FY25 revenue about ₹25 Cr with a ₹23 Cr loss (press reports, unverified against filings). |
| **Vyapar** | 2015–16, Bengaluru, by Sumit Agarwal (sources disagree on the year). A billing and GST app, not just a khata. | Reached about 1 million customers in 3 years (YourStory). Backed by IndiaMART. | **Paid subscriptions from early on.** Freemium with Vyapar branding on free invoices; paid yearly plans. Android plans around ₹699–₹799 a year *(unverified listing)*; desktop costs more. |
| **myBillBook (FloBiz)** | 2019–20, Bengaluru. Billing, GST and inventory. | Performance marketing and partnerships *(not verified)*. | Tiered subscription with a free plan: roughly ₹399 a year at the bottom up to about ₹3,490–₹3,990 a year for Plus/Pro *(listing sites disagree; check mybillbook.in)*. |

### What this tells you

- **Free ledgers spread fastest; paid billing apps make money soonest.** Khatabook and OkCredit got tens of millions of users and still post losses. Vyapar and myBillBook charge from day one because GST billing saves real time.
- **Every winner had a built-in viral message:** the entry SMS or the reminder that reaches another shop.
- **Every winner started in one city or one community** before spreading.
- **Language was a deliberate lever**, not an afterthought.

### Positioning map

```
                     Tap and type ◄──────────────► Voice / photo first
 Free khata         Khatabook, OkCredit,               Munshi (free tier)
                    Kadai Book                         Dukaan AI*, Pilloo AI*
 Paid billing/GST   Vyapar, myBillBook                 Munshi Pro (target)
```
*\*small 2026 entrants, claims unverified.*

### Moats (rough)

| | Network effects | Switching costs | Scale | Brand/data |
|---|---|---|---|---|
| Khatabook | Moderate (customer SMS) | Moderate (years of entries) | Strong | Strong |
| OkCredit | Moderate | Moderate | Moderate | Moderate |
| Vyapar / myBillBook | Weak | Strong (invoices, GST data) | Moderate | Moderate |
| Munshi today | Weak (no link in reminders) | Weak | Weak | Weak; **product speed is the only edge** |

---

## 4. Business model

### Recommended: free khata, paid AI ("Munshi Pro")

| Tier | Who | What | Price idea |
|---|---|---|---|
| **Free** | Every shop | Full khata, manual entries, WhatsApp reminders, UPI link, reports, a monthly allowance of voice/photo entries (e.g. 50) | ₹0 |
| **Pro** | Shops that use voice daily | Unlimited voice and photo entries, khata-page import, more languages, backup, no Munshi line on reminders | ₹49–₹99 a month or ₹499–₹799 a year (aligned with Vyapar's Android range) |
| **Distributor** | Wholesalers with many retailer customers | Multi-user, bulk reminders, retailer statements, collection reports | ₹2,000–₹5,000 a year |
| **Later** | At scale | UPI collections (payment partner), credit for shops via an RBI-regulated lending partner, supplier ordering | Revenue share |

**Why this shape:** the khata must be free to compete. Your costs grow with AI use, so price the AI. Shops pay yearly at renewal time (around Diwali and the financial-year end) more readily than monthly.

**Before you set the price, measure:** Gemini cost per voice entry and per photo, average entries per active shop per month, and how many shops hit the free limit. Pro must cost well above (cost per entry × entries per month).

**Lending and payments only come at scale.** They need a regulated partner and RBI digital-lending compliance, which isn't for a first-year startup.

---

## 5. Where Reddit fits (and where it doesn't)

Applying the CRED approach (contribute first, represent rather than promote, bring evidence, disclose and follow each subreddit's rules):

**Use Reddit for:**
1. **Feedback and testers.** Builders and early adopters will try it and tell you what's broken.
2. **The family installer.** Many shops get apps from a son or daughter in college or a city job. Posts like *"I built this for my father's kirana because he hates typing"* reach exactly them.
3. **AI answer engines.** ChatGPT, Perplexity and Google AI Overviews often cite Reddit threads. When someone asks "best khata app for Hindi voice", you want an honest thread that mentions Munshi.
4. Hiring, co-founders, investors.

**Don't use it for:** link-dropping, fake accounts, buying upvotes or posting the same text in many subs. These get the account banned and the domain flagged.

**Communities to start with** (read each sidebar first; rules change):

| Subreddit | What's allowed (as found) |
|---|---|
| r/StartUpIndia | Promotion only in the **weekly Monday promotion thread** (mod post, Aug 2024) |
| r/india | No promotion except long-standing members at **1 promotional post per 10** contributions |
| r/developersIndia | Showcase your build story; repeated self-promotion is removed |
| r/indianstartups | Check the sidebar *(rules not verified)* |
| r/IndiaInvestments, r/personalfinanceindia | Answer questions on small-business bookkeeping only; no promotion *(check rules)* |

**Three posts to draft (you post them from your own account, disclosing that you built it):**
1. *Build story* (r/developersIndia): "I built a Hindi voice khata for kirana shops: what worked and what didn't with Gemini on noisy shop audio." Include the speed-test numbers from the app's built-in benchmark and a 20-second screen recording.
2. *Ask for help* (r/StartUpIndia weekly thread): "Voice-first khata for shops. Looking for 20 shops to test it. Does anyone's family run a kirana?"
3. *Useful answer* (anywhere someone asks about Khatabook vs Vyapar): answer the question honestly first, mention Munshi only where voice entry actually fits, and say you built it.

**Measure:** sign-ups from a Reddit-only link (e.g. `?ref=reddit`), not upvotes.

---

## 6. The growth loop: WhatsApp → Munshi app

```
Shop sends a reminder on WhatsApp
  → customer (often another shopkeeper) sees "Munshi से भेजा गया · <link>"
  → taps the link
  → Android: Play Store page for Munshi      iPhone: App Store page for Munshi
     (already installed: the link opens the app instead)
  → installs, signs up, makes a first entry by voice
  → sends their own reminders → the loop repeats
```

The web app stays as the fallback (a laptop, or a phone where the shop won't install). The goal of every link is **an installed mobile app**, because that is where voice entry, offline use and daily habit live.

### Two routes for the reminder (same loop)

| Route | Sent from | Cost | Loop link | When |
|---|---|---|---|---|
| **Shop's own WhatsApp** (default) | The shop's number, via a ready-typed message | Free | Text line "Sent with Munshi · free digital khata: …/get?ref=wa" | Always available |
| **Munshi's WhatsApp number** | BlackPrism +91 70014 41439, approved template `munshi_payment_reminder` (en, hi) | Paid per utility conversation | Footer "Sent with Munshi…" and a **Get Munshi** button to `/get?ref=<shop code>` | After the template is approved and `MESSAGING_PROVIDER=whatsapp`; shop logged in; falls back to the free route on any error |

The template route is the stronger loop: the customer sees a clean business message with a tappable button, and the `ref` code tells you which shop brought each new shop. Template text, rules and settings: [whatsapp-templates.md](whatsapp-templates.md). Constraints: 250 business-initiated conversations a day until BlackPrism's business verification completes; customer consent (keep the free route as default for new shops).

What exists today: the reminder and statement end with `https://munshi.blackprism.in/?ref=wa` (web, Android). There is **no iOS app yet** (`mobile/` has no `ios/` folder), no Play Store listing linked from the page, and the link opens the web app, not a store.

## 7. Checklist: what to do, in order

### Phase 0a: build the WhatsApp → app loop (2–3 weeks)
- [x] Add a "Sent with Munshi" line and link to every reminder and statement, in the customer's language (done: `SHARE_URL` in `public/app.js`, `Store.shareUrl` in `mobile/lib/store.dart`)
- [x] **A `/get` page** (`public/get.html`): keeps the shop's `ref`, sends Android to the Play Store and iPhone to the App Store once `PLAY_STORE_URL` / `APP_STORE_URL` are set, otherwise opens the web app. `SHARE_URL` now points at `/get?ref=wa`.
- [x] **Reminder from Munshi's WhatsApp number** (`POST /api/remind`, `lib/messaging.js`), built like PrismGo's messenger; web and Android use it when it's on and fall back to the shop's WhatsApp
- [ ] **Submit `munshi_payment_reminder`** (Utility, English + Hindi) in WhatsApp Manager; text in [whatsapp-templates.md](whatsapp-templates.md)
- [ ] Create system user `munshi-api` with the BlackPrism WhatsApp account; put its token and the settings in Render (munshi → Environment)
- [ ] Finish Meta business verification (lifts the 250/day limit to 2,000)
- [ ] **Publish the Android app on Google Play** with a Hindi listing, voice-entry screenshots and a 15-second video (one-time developer fee, about US$25)
- [ ] **Build the iOS app.** Add the iOS target to the Flutter project (`flutter create --platforms=ios .` in `mobile/`), check mic, camera and speech permissions, Google sign-in and WhatsApp opening on an iPhone, then publish on the App Store (Apple Developer Program, about US$99 a year)
- [ ] **Open the app straight from the link when it's already installed:** Android App Links (`assetlinks.json` on the domain plus an intent filter) and iOS Universal Links (`apple-app-site-association` plus Associated Domains). Don't use Firebase Dynamic Links: Google shut it down in August 2025.
- [ ] **Keep the referral through the install.** On Android, pass `referrer=wa_<shopId>` in the Play Store link and read it on first launch with the Play Install Referrer API. iOS doesn't pass a referrer to the app: use App Store campaign links (`pt`/`ct`) for counts, and ask "Who told you about Munshi?" during setup, pre-filled where possible.
- [ ] Give each shop its own link (`/get?ref=wa&s=<shop code>`) so you can credit and reward the shop that brought a new one
- [ ] A short Hindi welcome screen for people who arrive from a reminder: "Aapko <shop> ne Munshi se reminder bheja. Apni dukaan ka khata bhi bolkar likhiye."
- [ ] Track each step of the loop (section "Numbers to watch")

### Phase 0b: other product basics (1–2 weeks)

- [ ] A landing page in Hindi with a 15-second voice-entry video and Play Store / App Store buttons
- [ ] Analytics: install → first entry → 3 entries in week 1 (activation) → still active day 30
- [ ] Referral code: a shop that invites a shop gets a free month of Pro
- [ ] Measure AI cost per entry; set the free monthly allowance

### Phase 1: first 50 shops, by hand (weeks 2–6)
- [ ] Pick **one market** (one mandi, wholesale lane or colony near you). OkCredit started this way in Bengaluru.
- [ ] Visit shops; install it for them; do their first 10 entries together by voice
- [ ] Import their paper khata page by photo on the spot (this is the "wow")
- [ ] Come back after 7 days; write down every complaint
- [ ] Target: 50 shops, 20 still using it after 30 days
- [ ] Record 5 short owner testimonials in Hindi (with permission)

### Phase 2: repeatable channels (months 2–4)
- [ ] **YouTube Shorts / Instagram Reels in Hindi**: "Udhaar likhne ka sabse aasaan tareeka", showing the real shop and real voice
- [ ] **Distributors**: one wholesaler sends statements and reminders to 100+ retailers, so each one sees Munshi
- [ ] **Local CAs and tax consultants**: they advise many small shops
- [ ] WhatsApp groups of trader associations (vyapar mandal), with permission from the admin
- [ ] Reddit plan from section 5, one post a week, plus answering questions
- [ ] Apply to startup programmes (Startup India, state MSME schemes, Google for Startups India)

### Phase 3: monetise (months 4–6)
- [ ] Turn on Pro once 30-day retention is steady
- [ ] Launch the yearly plan before a festival season
- [ ] Track conversion from free to Pro, refund requests, and cost per active shop

### Numbers to watch every week
| Metric | Why |
|---|---|
| Activated shops (3+ entries in week 1) | Real users, not installs |
| 30-day retention | Whether the khata habit stuck |
| Voice entries per shop per week | Whether your edge is being used |
| Voice accuracy (entries edited before saving) | Product quality on noisy shop audio |
| **Loop funnel:** reminders sent → link taps → store page views → installs → first entry → first reminder sent by the new shop | Where the WhatsApp → app loop leaks |
| New shops per 100 reminders sent | Viral loop strength (above about 1 new shop per active shop per month, it grows by itself) |
| Money collected after a reminder | The value you deliver; use it in marketing |
| AI cost per active shop vs Pro price | Whether the model works |

---

## 8. Risks
- **Incumbents copy voice.** Khatabook and others can add voice. Your defence: speed, accuracy in Hinglish/regional mixes, photo import, and the depth of the distributor features.
- **AI cost** grows faster than revenue if the free allowance is too generous.
- **Trust and data:** shops worry about who sees their khata. Say clearly where data lives, and offer backup and export.
- **Noisy shops:** voice accuracy in a busy market is the make-or-break test. Measure it in Phase 1.

---

## Sources
- Khatabook origin: [YourStory, Turning Point](https://yourstory.com/2019/11/turning-point-khatabook-startup-idea-fintech-smes), [Marketing Mind](https://marketingmind.in/khatabook-an-app-built-in-small-village-handles-rs-20000-crores-transaction-with-60000-users), [YC](https://www.ycombinator.com/companies/khatabook)
- Khatabook FY24: [YourStory](https://cwv.yourstory.com/2024/11/ms-dhoni-backed-khatabook-clocks-rs-1027-cr-revenue-cuts-losses-7-in-fy24); growth tactics: [Flyy blog](https://www.theflyy.com/blog/growth-hacking-the-rise-of-bookkeeping-fintech-apps), [Ameya's Substack](https://ameya.substack.com/p/how-khatabook-became-the-premier)
- OkCredit: [YC](https://www.ycombinator.com/companies/okcredit), [Entrepreneur India](https://india.entrepreneur.com/en-in/entrepreneurs/this-fintech-app-is-digitizing-book-keeping-for-merchants/344561), [Inc42 FY25](https://inc42.com/buzz/tiger-global-backed-okcredit-narrows-fy25-loss-by-34-to-inr-23-cr/), [Lightspeed](https://lsvp.com/?p=4581)
- Vyapar: [YourStory](https://yourstory.com/smbstory/msme-accounting-software-gst-bengaluru-vyapar), [Livemint via IndiaMART](https://corporate.indiamart.com/2020/07/27/an-app-to-turn-the-khata-digital-for-small-businesses-livemint), [Capterra pricing](https://www.capterra.com/p/180579/Vyapar/pricing/)
- myBillBook pricing: [Capterra](https://www.capterra.com/p/202732/FloBooks/pricing/), [Software Advice](https://www.softwareadvice.com/accounting/flobooks-profile/)
- Reddit: [r/StartUpIndia weekly promotion thread](https://lr.sudovanilla.org/r/StartUpIndia/comments/1ehbppz/announcement_weekly_startups_promotion_thread), [r/india rules](https://axebps-redlib.hf.space/r/India/wiki/rules), [Oberlo, Reddit users by country](https://oberlo.com/statistics/reddit-users-by-country)
- App links: [Firebase Dynamic Links FAQ (shutdown)](https://firebase.google.com/support/dynamic-links-faq/), [Apple Developer enrollment](https://developer.apple.com/support/enrollment/), [Google Play developer registration](https://support.google.com/googleplay/android-developer/answer/112622)
- Voice-khata entrants: [Pilloo AI (NewsBytes)](https://www.newsbytesapp.com/news/science/andhra-pradesh-launches-pilloo-ai-indias-1st-voice-based-billing-app/tldr), [Dukaan AI review (DEV)](https://dev.to/humeshdeshmukh/best-ai-khata-app-for-kirana-stores-in-india-2026-dukaan-ai-review-408a)
