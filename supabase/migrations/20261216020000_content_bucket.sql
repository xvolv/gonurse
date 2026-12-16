-- The notes of every course, private. Students never read the bucket
-- directly: the pay function hands out short-lived links, for the free
-- course to anyone and for every course to phones that have paid.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('content', 'content', false, 10485760, array['application/json'])
on conflict (id) do nothing;
