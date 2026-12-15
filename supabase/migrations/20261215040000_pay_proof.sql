-- Students prove a payment by pasting the whole Telebirr SMS (the server
-- finds the transaction number in it) or by sending a screenshot (the admin
-- checks it and picks the matching SMS). A screenshot has no transaction
-- number until the admin approves it.
alter table public.payments alter column tx_id drop not null;
alter table public.payments add column sms_text text;
alter table public.payments add column screenshot text;  -- path in "receipts"

-- Screenshots: private; written only by the pay function (service role),
-- read by admins.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('receipts', 'receipts', false, 5242880, array['image/png', 'image/jpeg']);

create policy "admins read receipts" on storage.objects
  for select using (bucket_id = 'receipts' and public.is_admin());
