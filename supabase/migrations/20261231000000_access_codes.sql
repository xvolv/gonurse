-- Free access codes: the admin makes a batch of codes, each good for one
-- phone, and sends them one by one (e.g. in Telegram). The student types it
-- on the Unlock screen and their phone unlocks at once, without sending the
-- admin their phone ID. (max_uses is 1 for these; kept as a number.)
-- Each use becomes a free payment row (free = true, access_code = the code).
create table public.access_codes (
  code text primary key,
  max_uses int not null check (max_uses between 1 and 1000),
  uses int not null default 0,
  note text,
  revoked boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.access_codes enable row level security;
create policy "admins read access codes" on public.access_codes
  for select using (public.is_admin());

alter table public.payments add column access_code text;

-- Takes one use of a code if it has any left. Called by the pay function
-- (service role) only; atomic, so two phones can't take the last use.
create function public.use_access_code(c text) returns boolean
language sql security definer set search_path = ''
as $$
  with used as (
    update public.access_codes set uses = uses + 1
    where code = c and not revoked and uses < max_uses
    returning 1
  )
  select exists (select 1 from used);
$$;
revoke execute on function public.use_access_code(text) from public, anon, authenticated;

-- Gives a use back (the insert after use_access_code failed).
create function public.unuse_access_code(c text) returns void
language sql security definer set search_path = ''
as $$
  update public.access_codes set uses = greatest(uses - 1, 0) where code = c;
$$;
revoke execute on function public.unuse_access_code(text) from public, anon, authenticated;
