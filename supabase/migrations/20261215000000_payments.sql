-- GoNurse payments: students submit a Telebirr transaction ID, the admin
-- phone pushes Telebirr SMS from 127, and the two are matched. Students and
-- the SMS reader only ever go through the edge functions (service role);
-- the admin app reads these tables directly, allowed by is_admin().

create table public.settings (
  id int primary key default 1 check (id = 1),
  price int not null default 0,          -- birr; 0 = not set yet
  telebirr text not null default '',
  telegram text not null default '',
  free_course text not null default 'pharmacology',
  updated_at timestamptz not null default now()
);
insert into public.settings default values;

create table public.admins (
  user_id uuid primary key references auth.users on delete cascade
);

create function public.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.admins where user_id = auth.uid()) $$;

-- One row per student payment. tx_id is unique: a receipt unlocks once.
create table public.payments (
  id uuid primary key default gen_random_uuid(),
  tx_id text not null unique,
  device_code text not null,
  old_devices text[] not null default '{}',  -- phones it was moved away from
  name text not null,
  phone text not null,
  status text not null default 'pending'
    check (status in ('pending', 'review', 'approved', 'rejected')),
  reason text,               -- why it is in review or rejected
  decided_by text,           -- 'auto' or 'admin'
  decided_at timestamptz,
  unlock_code text,
  created_at timestamptz not null default now()
);
create index payments_device on public.payments (device_code);
create index payments_old_devices on public.payments using gin (old_devices);

-- Telebirr SMS pushed by the admin phone. Parsed on the server, so the
-- parser can be fixed without updating the phone app.
create table public.sms (
  id bigint generated always as identity primary key,
  sender text not null,
  body text not null,
  sms_at timestamptz,
  tx_id text,
  amount numeric,
  payer text,
  created_at timestamptz not null default now()
);
create unique index sms_body_once on public.sms (md5(body));
create unique index sms_tx_once on public.sms (tx_id) where tx_id is not null;

alter table public.settings enable row level security;
alter table public.admins enable row level security;
alter table public.payments enable row level security;
alter table public.sms enable row level security;

create policy "anyone reads settings" on public.settings
  for select using (true);
create policy "admins change settings" on public.settings
  for update using (public.is_admin()) with check (public.is_admin());

create policy "admins see themselves" on public.admins
  for select using (user_id = auth.uid());

create policy "admins read payments" on public.payments
  for select using (public.is_admin());
create policy "admins read sms" on public.sms
  for select using (public.is_admin());

-- The admin app refreshes its lists live.
alter publication supabase_realtime add table public.payments, public.sms;
