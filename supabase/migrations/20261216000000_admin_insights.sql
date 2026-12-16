-- For the admin's Stats and Students: which phones use the app and when.
-- The student app asks the pay function for its status each time it opens
-- (paid or not); that call records the phone here.
create table public.devices (
  device_code text primary key,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  opens int not null default 1
);

-- One row per phone per day it opened the app (Ethiopian date), for
-- "active users" over time.
create table public.device_days (
  device_code text not null,
  day date not null,
  primary key (device_code, day)
);

alter table public.devices enable row level security;
alter table public.device_days enable row level security;
create policy "admins read devices" on public.devices
  for select using (public.is_admin());
create policy "admins read device days" on public.device_days
  for select using (public.is_admin());

-- Called by the pay function (service role) only.
create function public.touch_device(code text) returns void
language sql security definer set search_path = ''
as $$
  insert into public.devices (device_code) values (code)
  on conflict (device_code) do update
    set last_seen = now(), opens = public.devices.opens + 1;
  insert into public.device_days (device_code, day)
  values (code, (now() at time zone 'Africa/Addis_Ababa')::date)
  on conflict do nothing;
$$;
revoke execute on function public.touch_device(text) from public, anon, authenticated;

-- The admin's private note on a student (e.g. "called, paid twice").
alter table public.payments add column note text;
