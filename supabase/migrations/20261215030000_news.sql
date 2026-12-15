-- News: what students see under "Latest news". Written in the admin app,
-- or brought in from Telegram every 6 hours by the news-fetch function.
-- Deleting only sets deleted_at, so a deleted item can be restored, and the
-- Telegram fetch never brings it back.

create table public.news (
  id text primary key default gen_random_uuid()::text,
  date date not null default current_date,
  tag text not null default '',
  title text not null,
  body text not null default '',
  image text not null default '',
  -- {"state": "open" | "soon" | "closed", "title": "...", "detail": "..."}
  status jsonb,
  -- ["Your Fayda ID", "..."]: the "What you need" list
  needs jsonb not null default '[]',
  -- {"title": "...", "body": "..."}
  notice jsonb,
  -- [{"label": "...", "url": "https://..."}]
  links jsonb not null default '[]',
  pinned boolean not null default false,
  source text not null default 'admin' check (source in ('admin', 'telegram')),
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index news_shown on public.news (pinned desc, date desc)
  where deleted_at is null;

alter table public.news enable row level security;

-- Students (no login) see what isn't deleted.
create policy "anyone reads news" on public.news
  for select using (deleted_at is null);

-- Admins see everything, deleted too, and change it.
create policy "admins manage news" on public.news
  for all using (public.is_admin()) with check (public.is_admin());

-- The admin app's list updates live.
alter publication supabase_realtime add table public.news;

-- The one item written by hand so far (it was in news.json).
insert into public.news (id, date, tag, title, body, status, needs, notice)
values (
  '2026-12-exit-exam-registration',
  '2026-12-11',
  '2019 Mid-year registration',
  'University Exit Exam Registration',
  'Registration is online: register in a few minutes, choose your exam center, and follow your approval from anywhere.',
  '{"state": "closed", "title": "Registration is closed", "detail": "Closed on 11 Dec 2026, 3:10 PM. Already applied? Track your application on the registration site."}',
  '["Your Fayda ID and the phone number linked to it", "Your academic details, as they appear in your university records"]',
  '{"title": "For first-time exam takers only", "body": "If you have taken the exit exam before, do not register here. Register on the re-sit registration page instead."}'
);
