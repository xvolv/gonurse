-- Admin phones that get push alerts (Firebase Cloud Messaging tokens).
create table public.admin_devices (
  token text primary key,
  user_id uuid not null references auth.users on delete cascade,
  updated_at timestamptz not null default now()
);
alter table public.admin_devices enable row level security;
create policy "admins manage their devices" on public.admin_devices
  for all using (public.is_admin() and user_id = auth.uid())
  with check (public.is_admin() and user_id = auth.uid());
