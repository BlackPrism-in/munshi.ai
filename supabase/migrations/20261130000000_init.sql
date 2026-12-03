-- Munshi database, part 1 (already applied in Supabase on 30 Nov 2026): sync document + usage limits.
-- Only the Munshi server talks to these tables (with the service-role key); apps never connect directly.

-- One row per user: the whole khata as JSON, with a revision number for safe concurrent updates.
create table if not exists public.ledgers (
  user_id    text primary key,
  data       jsonb not null,
  rev        bigint not null default 1,
  updated_at timestamptz not null default now()
);

-- Daily usage per user, for fair-use limits on AI and voice.
create table if not exists public.usage (
  user_id text not null,
  day     date not null default (now() at time zone 'Asia/Kolkata')::date,
  kind    text not null,           -- 'ai' or 'stt'
  amount  numeric not null default 0,
  primary key (user_id, day, kind)
);

-- Atomically add to today's usage and return the new total.
create or replace function public.bump_usage(p_user text, p_kind text, p_amount numeric)
returns numeric
language sql
as $$
  insert into public.usage (user_id, day, kind, amount)
  values (p_user, (now() at time zone 'Asia/Kolkata')::date, p_kind, p_amount)
  on conflict (user_id, day, kind) do update set amount = public.usage.amount + excluded.amount
  returning amount;
$$;

-- Lock the tables down: no access through the public API keys; only the service role (server) can use them.
alter table public.ledgers enable row level security;
alter table public.usage enable row level security;
revoke all on public.ledgers, public.usage from anon, authenticated;
revoke execute on function public.bump_usage(text, text, numeric) from anon, authenticated, public;
grant execute on function public.bump_usage(text, text, numeric) to service_role;
