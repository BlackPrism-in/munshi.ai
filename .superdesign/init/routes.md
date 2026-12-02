# Routes
Single page, tab-based. Tabs are buttons with data-tab; app.js toggles section#tab-<name>.active.
| Tab | Section | Content |
|---|---|---|
| dash | #tab-dash | profile banner, hero (you will get / you will give), 4 quick actions, KPIs, 7-day bars, collect today, overdue, recent, top dues |
| khata | #tab-khata | customer/supplier seg, search/filter/sort, add party form, party list; clicking a row opens #party-view ledger |
| bills | #tab-bills | KPIs, new bill/estimate buttons, bill list; #bill-dialog sheet editor |
| cash | #tab-cash | day picker, KPIs, cash in/out form, list |
| stock | #tab-stock | items list, item dialog |
| reports | #tab-reports | date range card, exports, tables |
| test | #tab-test | speed benchmark |
| more | #tab-more | language, account, profile, shop form, import, log, sample data |
Overlays: #sheet (voice confirm), #login, .onboard (intro, built by biz.js/phase-c.js), .profile .su (setup chat, profile.js).
