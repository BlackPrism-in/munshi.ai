# Munshi database

Supabase project **munshi.ai** (`neqcnflksnejrtvhyqbj`, Tokyo), Postgres 17. Only the API on Render uses it, with the service-role key (`SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`). The apps never connect to it: every table has row level security on, with no policies, and no access for the `anon` or `authenticated` roles.

Migrations are in `supabase/migrations/`, applied in order (all applied to the live project on 4 Dec 2026):

| File | What it adds |
|---|---|
| `20261130000000_init.sql` | `ledgers` (the sync document), `usage` (daily limits), `bump_usage()` |
| `20261203000000_khata_tables.sql` | `users`, `reminders`, the khata tables and the trigger that fills them |
| `20261203000100_usage_search_path.sql` | fixes `bump_usage`'s search path (Supabase advisor warning) |
| `20261204000000_users_root.sql` | makes `users` the root: `ledgers` and `usage` reference it, and a missing users row is created automatically |

## How data flows

Munshi is local-first. The phone and the web app keep the whole khata on the device and back it up as **one JSON document** per user (`PUT /api/sync` → `ledgers.data`, with `rev` for safe saves from two devices). That contract doesn't change.

Each time a ledger is saved, the trigger `ledgers_copy_to_tables` calls `private.copy_ledger()`. It replaces that user's rows in `shops`, `parties`, `entries`, `items`, `bills`, `bill_lines` and `cash` with a fresh copy of the document. These tables are **read copies**, for reports, support and analytics. Never write to them: the next sync overwrites them. If a document holds something the tables can't take, the backup is still saved, the tables keep their last good copy, and Postgres logs a warning (`munshi: could not copy ledger …`).

```
users                                     (one per login; referred_by → users.ref_code)
 ├──1 ledgers                             (ledgers.data written by sync)
 │     ├──1 shops                         (these are copied from ledgers.data by the trigger)
 │     ├──< parties ──< entries
 │     ├──< items
 │     ├──< bills ──< bill_lines
 │     └──< cash
 ├──< usage                               (daily AI / voice / WhatsApp counters)
 └──< reminders                           (written by the API)
```

Every user-owned row leads back to `users`, and every link deletes on cascade. `DELETE /api/account` deletes the `users` row, and with it the ledger, every khata table, usage and reminders. If a backup or usage count arrives for a login that has no `users` row yet (for example, a session issued before accounts were recorded), the trigger `ensure_user` creates the row instead of refusing the save.

## Tables

**users** (one per login). Columns:
- `id`: `p:+91…` for WhatsApp login, `g:…` for the old Google login.
- `phone`, `name`.
- `ref_code`: the shop's code in `/get?ref=…`. It is empty only for a row the trigger created; the next login fills it, and it never changes after that.
- `referred_by`: the ref code of the shop whose reminder brought this user. It is set only on the first login, and only for a real code.
- `created_at`, `last_login_at`.

The API calls `record_login()` after every successful login (WhatsApp or Google) and waits for it before returning the session; if it fails, the login fails. The login request may carry `ref`.

A session is accepted only while its `users` row exists and was created before the session was issued. So after `DELETE /api/account`, the account's sessions on other devices get 401 and can't recreate it with a backup, even if the same number signs up again.

**reminders** (payment reminders sent from Munshi's WhatsApp number). Columns: `user_id`, `to_hash`, `template`, `lang`, `wa_message_id`, `sent_at`. `to_hash` is an HMAC of the customer's number, so repeat reminders can be counted without storing the number. Reminders a shop sends from its own WhatsApp aren't logged.

**shops** (one per ledger). Columns: name, owner, phone, business type, size, turnover, GST registration and GSTIN, state, UPI ID, and the features the shop turned on.

**parties** (customers and suppliers). The key is the name, lowercased, as the apps key it. Other columns: `kind`, phone, GSTIN, address, reminder language, `credit_limit`, `last_reminded_at` and `balance`. `balance` is the sum of the entries' `delta`:
- For a customer, a positive balance means they owe the shop.
- For a supplier, a negative balance means the shop owes them.

**entries** (every khata line). Columns:
- `type`: `add_credit`, `record_payment`, `make_payment`, `add_purchase`, `update_stock`, `import_khata`, and so on.
- `amount`, and `delta`, the change to the party's balance.
- `item`, `qty`, `unit`, `due_on` (a date; a free-text due date like "kal" is stored as null), `note`, `source`.
- The stock change: `stock_key`, `stock_delta`.
- The supplier bill details for the purchase GST register: `gstin`, `invoice_no`, `taxable`, `tax`.
- `entry_id`: the app's own ID.

**items** (the stock catalogue). Columns: quantity, unit, price, cost, GST rate, HSN, and the low-stock level (`low_at`).

**bills** and **bill_lines** (invoices and estimates; voice orders are estimates with `is_order`). Columns: number, status, party, payment mode, CGST, SGST, IGST, round-off and total. The lines hold HSN, quantity, rate, GST rate, taxable amount and tax. This is the data behind GSTR-1.

**cash** (the cashbook). Columns: in or out (`dir`), amount, mode, category, note. `bill_ref` links a cash or UPI invoice to its bill.

Amounts are `numeric(14,2)` and quantities `numeric(14,3)`. Times are `timestamptz`, converted from the apps' epoch milliseconds.

## Useful queries

```sql
-- Who owes the most, per shop
select s.name as shop, p.name, p.balance from parties p join shops s using (user_id)
where p.kind = 'customer' and p.balance > 0 order by p.balance desc limit 20;

-- Shops that joined from a reminder, by the shop that sent it
select r.ref_code, count(*) from users u join users r on r.ref_code = u.referred_by group by 1 order by 2 desc;

-- Sales and GST this month
select user_id, sum(total) sales, sum(cgst + sgst + igst) gst from bills
where kind = 'invoice' and status = 'active' and at >= date_trunc('month', now()) group by 1;
```

## Changing the schema

Add a new file to `supabase/migrations/` (`YYYYMMDDHHMMSS_name.sql`). Then apply it with the Supabase CLI (`supabase db push`), the Supabase MCP `apply_migration`, or the SQL editor. If you add a field to the apps' khata document, add it to `private.copy_ledger()` too. Re-run it for every ledger with `select private.copy_ledger(user_id, data) from ledgers;`.
