-- Munshi database, part 3: every user-owned row hangs off public.users.
--
--   users ──1 ledgers ──1 shops / ──< parties ──< entries, items, bills ──< bill_lines, cash
--     ├──< usage
--     └──< reminders
--
-- Deleting a users row now deletes everything that user owns. A backup or usage count for a login that has no
-- users row yet (for example a session issued before record_login existed) creates the row instead of failing.

-- ref_code is filled by the server at login (an HMAC of the user id), so a row made by the trigger below has none
-- until that user's next login. Postgres allows many nulls under a unique constraint.
alter table public.users alter column ref_code drop not null;
-- The old check (referred_by is distinct from ref_code) rejects a row where both are null.
alter table public.users drop constraint users_not_self_referred;
alter table public.users add constraint users_not_self_referred check (referred_by is null or referred_by <> ref_code);

-- Next login fills a missing ref_code; an existing one never changes (reminder links already carry it).
create or replace function public.record_login(p_user text, p_phone text, p_ref_code text, p_referred_by text default null)
returns void
language sql
set search_path = ''
as $$
  insert into public.users (id, phone, ref_code, referred_by)
  values (p_user, p_phone, p_ref_code,
          (select u.ref_code from public.users u where u.ref_code = p_referred_by and u.ref_code <> p_ref_code))
  on conflict (id) do update
    set last_login_at = now(),
        phone = coalesce(excluded.phone, public.users.phone),
        ref_code = coalesce(public.users.ref_code, excluded.ref_code);
$$;

-- Creates the owner's users row if it is missing. Phone comes from the id for WhatsApp logins ('p:+91…').
create or replace function private.ensure_user()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  insert into public.users (id, phone)
  values (new.user_id, case when new.user_id like 'p:+%' then substr(new.user_id, 3) end)
  on conflict do nothing;
  return new;
end;
$$;

-- Rows saved before this migration get their users row first.
insert into public.users (id, phone)
select distinct o.user_id, case when o.user_id like 'p:+%' then substr(o.user_id, 3) end
from (select user_id from public.ledgers union select user_id from public.usage) o
on conflict do nothing;

create trigger ledgers_ensure_user before insert on public.ledgers
  for each row execute function private.ensure_user();
create trigger usage_ensure_user before insert on public.usage
  for each row execute function private.ensure_user();

-- The links. Both user_id columns lead their primary keys, so the foreign keys are already indexed.
alter table public.ledgers
  add constraint ledgers_user_id_fkey foreign key (user_id) references public.users (id) on delete cascade;
alter table public.usage
  add constraint usage_user_id_fkey foreign key (user_id) references public.users (id) on delete cascade;

revoke execute on function private.ensure_user() from public, anon, authenticated;
grant execute on function private.ensure_user() to service_role;
