-- Free access given by the admin (her own phones while developing, or a
-- student she lets in without paying). It unlocks like a paid payment but
-- never counts as money or as a paying student.
alter table public.payments add column free boolean not null default false;
