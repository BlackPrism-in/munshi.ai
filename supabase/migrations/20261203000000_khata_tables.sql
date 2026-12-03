-- Munshi database, part 2: accounts, reminders, and the khata as tables.
--
-- The apps stay local-first: they still sync the whole khata as one JSON document (public.ledgers, part 1),
-- so the sync API does not change. A trigger copies every saved ledger into the tables below, so shops,
-- customers, entries, stock, bills and cash can be queried, reported on and joined.
-- Only the Munshi server uses the database (service-role key). Apps never connect to it directly.
-- See docs/database.md.

create schema if not exists private;   -- helpers, not exposed through Supabase's REST API
revoke all on schema private from public, anon, authenticated;

-- ---------------------------------------------------------------- accounts

create table public.users (
  id            text primary key,                      -- 'p:+919876543210' (WhatsApp login) or 'g:<sub>' (old Google login)
  phone         text unique,                           -- E.164
  name          text not null default '',
  ref_code      text not null unique,                  -- the shop's code in /get?ref=… (reminder button)
  referred_by   text references public.users (ref_code) on delete set null on update cascade,
  created_at    timestamptz not null default now(),
  last_login_at timestamptz not null default now(),
  constraint users_not_self_referred check (referred_by is distinct from ref_code)
);
create index users_referred_by_idx on public.users (referred_by) where referred_by is not null;

-- Called by the server after every login. referred_by is set only on the first login, only for a real code.
create or replace function public.record_login(p_user text, p_phone text, p_ref_code text, p_referred_by text default null)
returns void
language sql
set search_path = ''
as $$
  insert into public.users (id, phone, ref_code, referred_by)
  values (p_user, p_phone, p_ref_code,
          (select u.ref_code from public.users u where u.ref_code = p_referred_by and u.ref_code <> p_ref_code))
  on conflict (id) do update set last_login_at = now(), phone = coalesce(excluded.phone, public.users.phone);
$$;

-- Payment reminders sent from Munshi's WhatsApp number (not those the shop sends from its own WhatsApp).
create table public.reminders (
  id            bigint generated always as identity primary key,
  user_id       text not null references public.users (id) on delete cascade,
  to_hash       text not null,                         -- HMAC of the customer's number: counts repeat sends, stores no number
  template      text not null,
  lang          text not null,
  wa_message_id text,
  sent_at       timestamptz not null default now()
);
create index reminders_user_sent_idx on public.reminders (user_id, sent_at desc);

-- ---------------------------------------------------------------- khata (copied from public.ledgers.data)

create table public.shops (
  user_id        text primary key references public.ledgers (user_id) on delete cascade,
  name           text not null default '',
  owner          text not null default '',
  phone          text not null default '',
  business_type  text not null default '',
  business_size  text not null default '',
  turnover       text not null default '',
  gst_registered boolean not null default false,
  gstin          text not null default '',
  state          text not null default '',
  upi            text not null default '',
  features       text[] not null default '{}',
  updated_at     timestamptz not null default now()
);

-- Customers and suppliers. key = the name lowercased, as the apps key them.
create table public.parties (
  user_id          text not null references public.ledgers (user_id) on delete cascade,
  key              text not null,
  name             text not null,
  kind             text not null default 'customer' check (kind in ('customer', 'supplier')),
  phone            text not null default '',
  gstin            text not null default '',
  address          text not null default '',
  lang             text not null default '',
  credit_limit     numeric(14, 2) not null default 0,  -- 0 = none
  balance          numeric(14, 2) not null default 0,  -- customer: > 0 they owe the shop; supplier: < 0 the shop owes
  last_reminded_at timestamptz,
  created_at       timestamptz,
  primary key (user_id, key)
);
create index parties_dues_idx on public.parties (user_id, balance desc) where balance <> 0;

-- Every khata line: udhaar, payment, purchase, stock change, opening balance…
create table public.entries (
  id          bigint generated always as identity primary key,
  user_id     text not null,
  party_key   text not null,
  entry_id    text not null,                           -- the app's id
  at          timestamptz not null,
  type        text not null,                           -- add_credit, record_payment, make_payment, add_purchase, update_stock, import_khata, …
  amount      numeric(14, 2) not null default 0,
  delta       numeric(14, 2) not null default 0,       -- change to the party's balance
  item        text not null default '',
  qty         numeric(14, 3) not null default 0,
  unit        text not null default '',
  due_on      date,
  note        text not null default '',
  source      text not null default '',                -- voice, text, photo, bill, import…
  stock_key   text,
  stock_delta numeric(14, 3) not null default 0,
  gstin       text not null default '',                -- supplier bill details (purchase GST register)
  invoice_no  text not null default '',
  taxable     numeric(14, 2) not null default 0,
  tax         numeric(14, 2) not null default 0,
  foreign key (user_id, party_key) references public.parties (user_id, key) on delete cascade
);
create index entries_party_idx on public.entries (user_id, party_key, at);   -- also covers the foreign key
create index entries_day_idx on public.entries (user_id, at desc);

-- Stock catalogue.
create table public.items (
  user_id  text not null references public.ledgers (user_id) on delete cascade,
  key      text not null,
  name     text not null,
  unit     text not null default '',
  qty      numeric(14, 3) not null default 0,
  price    numeric(14, 2),
  cost     numeric(14, 2),
  gst_rate numeric(5, 2),
  hsn      text not null default '',
  low_at   numeric(14, 3) not null default 5,
  primary key (user_id, key)
);

-- Invoices and estimates (voice orders are estimates with is_order).
create table public.bills (
  id          bigint generated always as identity primary key,
  user_id     text not null references public.ledgers (user_id) on delete cascade,
  bill_id     text not null,                           -- the app's id
  no          text not null default '',
  kind        text not null default 'invoice',         -- invoice, estimate
  status      text not null default 'active',          -- active, cancelled
  is_order    boolean not null default false,
  at          timestamptz not null,
  party       text not null default '',
  party_gstin text not null default '',
  mode        text not null default '',                -- credit, cash, upi
  inter_state boolean not null default false,
  taxable     numeric(14, 2) not null default 0,
  cgst        numeric(14, 2) not null default 0,
  sgst        numeric(14, 2) not null default 0,
  igst        numeric(14, 2) not null default 0,
  round_off   numeric(14, 2) not null default 0,
  total       numeric(14, 2) not null default 0,
  entry_id    text,                                    -- the udhaar entry a credit invoice posted
  note        text not null default ''
);
create index bills_user_at_idx on public.bills (user_id, at desc);

create table public.bill_lines (
  bill_id  bigint not null references public.bills (id) on delete cascade,
  line_no  int not null,
  name     text not null default '',
  hsn      text not null default '',
  qty      numeric(14, 3) not null default 0,
  unit     text not null default '',
  rate     numeric(14, 2) not null default 0,
  gst_rate numeric(5, 2) not null default 0,
  amount   numeric(14, 2) not null default 0,          -- taxable value of the line
  tax      numeric(14, 2) not null default 0,
  primary key (bill_id, line_no)
);

-- Cashbook.
create table public.cash (
  id       bigint generated always as identity primary key,
  user_id  text not null references public.ledgers (user_id) on delete cascade,
  cash_id  text not null,                              -- the app's id
  at       timestamptz not null,
  dir      text not null check (dir in ('in', 'out')),
  amount   numeric(14, 2) not null default 0,
  mode     text not null default 'cash',               -- cash, upi
  category text not null default '',
  note     text not null default '',
  bill_ref text                                        -- the bill's app id, for cash and UPI invoices
);
create index cash_user_at_idx on public.cash (user_id, at desc);

-- ---------------------------------------------------------------- copying a ledger into the tables

-- Lenient readers: app data can hold strings where numbers are expected, or nothing at all.
create or replace function private.num(v jsonb) returns numeric
language sql immutable set search_path = '' as $$
  select case jsonb_typeof(v)
    when 'number' then (v #>> '{}')::numeric
    when 'string' then case when btrim(v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' then btrim(v #>> '{}')::numeric end
  end
$$;

create or replace function private.txt(v jsonb) returns text
language sql immutable set search_path = '' as $$
  select case when v is null or jsonb_typeof(v) = 'null' then '' else v #>> '{}' end
$$;

create or replace function private.ms(v jsonb) returns timestamptz   -- the apps store times as epoch milliseconds
language sql immutable set search_path = '' as $$
  select to_timestamp(private.num(v) / 1000.0)
$$;

create or replace function private.iso_date(v text) returns date
language plpgsql immutable set search_path = '' as $$
begin
  if v ~ '^\d{4}-\d{2}-\d{2}$' then return v::date; end if;
  return null;
exception when others then return null;
end
$$;

create or replace function private.copy_ledger(p_user text, d jsonb) returns void
language plpgsql set search_path = '' as $$
declare
  s jsonb := coalesce(d -> 'shop', '{}');
  b record;
  new_id bigint;
begin
  delete from public.parties where user_id = p_user;   -- entries go with them
  delete from public.items   where user_id = p_user;
  delete from public.bills   where user_id = p_user;   -- bill_lines go with them
  delete from public.cash    where user_id = p_user;

  insert into public.shops as t (user_id, name, owner, phone, business_type, business_size, turnover,
                                 gst_registered, gstin, state, upi, features, updated_at)
  values (p_user, private.txt(s -> 'name'), private.txt(s -> 'owner'), private.txt(s -> 'phone'),
          private.txt(s -> 'type'), private.txt(s -> 'size'), private.txt(s -> 'turnover'),
          coalesce(s ->> 'gst' = 'true', false), private.txt(s -> 'gstin'), private.txt(s -> 'state'),
          private.txt(s -> 'upi'),
          coalesce((select array_agg(f) from jsonb_array_elements_text(
                      case when jsonb_typeof(s -> 'features') = 'array' then s -> 'features' else '[]' end) f), '{}'),
          now())
  on conflict (user_id) do update set
    name = excluded.name, owner = excluded.owner, phone = excluded.phone, business_type = excluded.business_type,
    business_size = excluded.business_size, turnover = excluded.turnover, gst_registered = excluded.gst_registered,
    gstin = excluded.gstin, state = excluded.state, upi = excluded.upi, features = excluded.features, updated_at = now();

  insert into public.parties (user_id, key, name, kind, phone, gstin, address, lang, credit_limit, balance,
                              last_reminded_at, created_at)
  select p_user, p.key, coalesce(nullif(private.txt(p.value -> 'name'), ''), p.key),
         case when p.value ->> 'kind' = 'supplier' then 'supplier' else 'customer' end,
         private.txt(p.value -> 'phone'), private.txt(p.value -> 'gstin'), private.txt(p.value -> 'address'),
         private.txt(p.value -> 'lang'), coalesce(private.num(p.value -> 'limit'), 0),
         coalesce((select round(sum(coalesce(private.num(e -> 'delta'), 0)), 2)
                     from jsonb_array_elements(case when jsonb_typeof(p.value -> 'entries') = 'array' then p.value -> 'entries' else '[]' end) e), 0),
         case when coalesce(private.num(p.value -> 'reminded'), 0) > 0 then private.ms(p.value -> 'reminded') end,
         private.ms(p.value -> 'created')
  from jsonb_each(case when jsonb_typeof(d -> 'parties') = 'object' then d -> 'parties' else '{}' end) p
  where jsonb_typeof(p.value) = 'object';

  insert into public.entries (user_id, party_key, entry_id, at, type, amount, delta, item, qty, unit, due_on, note,
                              source, stock_key, stock_delta, gstin, invoice_no, taxable, tax)
  select p_user, p.key, private.txt(e -> 'id'), coalesce(private.ms(e -> 't'), now()), private.txt(e -> 'type'),
         coalesce(private.num(e -> 'amount'), 0), coalesce(private.num(e -> 'delta'), 0),
         private.txt(e -> 'item'), coalesce(private.num(e -> 'qty'), 0), private.txt(e -> 'unit'),
         private.iso_date(e ->> 'due'), private.txt(e -> 'note'), private.txt(e -> 'source'),
         coalesce(nullif(e ->> 'stockKey', ''), nullif(e #>> '{stock,key}', '')),
         coalesce(private.num(e -> 'stockDelta'), private.num(e #> '{stock,delta}'), 0),
         private.txt(e -> 'gstin'), private.txt(e -> 'invoice_no'),
         coalesce(private.num(e -> 'taxable'), 0), coalesce(private.num(e -> 'tax'), 0)
  from jsonb_each(case when jsonb_typeof(d -> 'parties') = 'object' then d -> 'parties' else '{}' end) p,
       jsonb_array_elements(case when jsonb_typeof(p.value -> 'entries') = 'array' then p.value -> 'entries' else '[]' end) e
  where jsonb_typeof(p.value) = 'object' and jsonb_typeof(e) = 'object';

  insert into public.items (user_id, key, name, unit, qty, price, cost, gst_rate, hsn, low_at)
  select p_user, i.key, coalesce(nullif(private.txt(i.value -> 'name'), ''), i.key), private.txt(i.value -> 'unit'),
         coalesce(private.num(i.value -> 'qty'), 0), private.num(i.value -> 'price'), private.num(i.value -> 'cost'),
         private.num(i.value -> 'gstRate'), private.txt(i.value -> 'hsn'), coalesce(private.num(i.value -> 'lowAt'), 5)
  from jsonb_each(case when jsonb_typeof(d -> 'items') = 'object' then d -> 'items' else '{}' end) i
  where jsonb_typeof(i.value) = 'object';

  for b in select x from jsonb_array_elements(case when jsonb_typeof(d -> 'bills') = 'array' then d -> 'bills' else '[]' end) x
           where jsonb_typeof(x) = 'object'
  loop
    insert into public.bills (user_id, bill_id, no, kind, status, is_order, at, party, party_gstin, mode, inter_state,
                              taxable, cgst, sgst, igst, round_off, total, entry_id, note)
    values (p_user, private.txt(b.x -> 'id'), private.txt(b.x -> 'no'), coalesce(nullif(b.x ->> 'kind', ''), 'invoice'),
            coalesce(nullif(b.x ->> 'status', ''), 'active'), coalesce(b.x ->> 'order' = 'true', false),
            coalesce(private.ms(b.x -> 't'), now()), private.txt(b.x -> 'party'), private.txt(b.x -> 'partyGstin'),
            private.txt(b.x -> 'mode'), coalesce(b.x ->> 'inter' = 'true', false),
            coalesce(private.num(b.x -> 'taxable'), 0), coalesce(private.num(b.x -> 'cgst'), 0),
            coalesce(private.num(b.x -> 'sgst'), 0), coalesce(private.num(b.x -> 'igst'), 0),
            coalesce(private.num(b.x -> 'roundOff'), 0), coalesce(private.num(b.x -> 'total'), 0),
            nullif(b.x ->> 'entryId', ''), private.txt(b.x -> 'note'))
    returning id into new_id;

    insert into public.bill_lines (bill_id, line_no, name, hsn, qty, unit, rate, gst_rate, amount, tax)
    select new_id, l.n::int, private.txt(l.v -> 'name'), private.txt(l.v -> 'hsn'), coalesce(private.num(l.v -> 'qty'), 0),
           private.txt(l.v -> 'unit'), coalesce(private.num(l.v -> 'rate'), 0), coalesce(private.num(l.v -> 'gstRate'), 0),
           coalesce(private.num(l.v -> 'amount'), 0), coalesce(private.num(l.v -> 'tax'), 0)
    from jsonb_array_elements(case when jsonb_typeof(b.x -> 'lines') = 'array' then b.x -> 'lines' else '[]' end)
         with ordinality as l(v, n)
    where jsonb_typeof(l.v) = 'object';
  end loop;

  insert into public.cash (user_id, cash_id, at, dir, amount, mode, category, note, bill_ref)
  select p_user, private.txt(c -> 'id'), coalesce(private.ms(c -> 't'), now()),
         case when c ->> 'dir' = 'out' then 'out' else 'in' end, coalesce(private.num(c -> 'amount'), 0),
         coalesce(nullif(c ->> 'mode', ''), 'cash'), private.txt(c -> 'category'), private.txt(c -> 'note'),
         nullif(c ->> 'ref', '')
  from jsonb_array_elements(case when jsonb_typeof(d -> 'cash') = 'array' then d -> 'cash' else '[]' end) c
  where jsonb_typeof(c) = 'object';
end
$$;

-- The copy must never block a backup: if a ledger has data the tables can't take, the backup is still saved
-- and the tables keep the last good copy (a warning goes to the Postgres log).
create or replace function private.on_ledger_saved() returns trigger
language plpgsql set search_path = '' as $$
begin
  begin
    perform private.copy_ledger(new.user_id, new.data);
  exception when others then
    raise warning 'munshi: could not copy ledger % into tables: %', left(new.user_id, 6), sqlerrm;
  end;
  return new;
end
$$;

create trigger ledgers_copy_to_tables
after insert or update of data on public.ledgers
for each row execute function private.on_ledger_saved();

-- Copy any ledgers saved before this migration.
select private.copy_ledger(user_id, data) from public.ledgers;

-- ---------------------------------------------------------------- access: server only

do $$
declare t text;
begin
  foreach t in array array['users', 'reminders', 'shops', 'parties', 'entries', 'items', 'bills', 'bill_lines', 'cash'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end
$$;
revoke execute on function public.record_login(text, text, text, text) from public, anon, authenticated;
grant execute on function public.record_login(text, text, text, text) to service_role;
grant usage on schema private to service_role;
revoke execute on all functions in schema private from public, anon, authenticated;
grant execute on all functions in schema private to service_role;
