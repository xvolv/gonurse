-- When Telebirr says the money arrived (from the SMS text itself).
alter table public.sms add column paid_at timestamptz;
