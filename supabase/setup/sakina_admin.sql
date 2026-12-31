-- SAKINA admin foundation
-- Run once in Supabase SQL Editor for a dedicated SAKINA project.
-- Never place a service_role/secret key in the browser.

create table if not exists public.sakina_reciters (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  bio text not null default '',
  image_url text,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.sakina_audio_tracks (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  surah_number integer not null check (surah_number between 1 and 114),
  reciter_id uuid references public.sakina_reciters(id) on delete set null,
  audio_path text not null,
  duration_seconds integer check (duration_seconds is null or duration_seconds >= 0),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.sakina_settings (
  key text primary key,
  value jsonb not null default '{}'::jsonb,
  is_public boolean not null default false,
  updated_at timestamptz not null default now()
);

create table if not exists public.sakina_admin_audit (
  id bigint generated always as identity primary key,
  actor uuid not null default auth.uid(),
  action text not null,
  entity text not null,
  entity_id text,
  created_at timestamptz not null default now()
);

create index if not exists sakina_tracks_surah_idx on public.sakina_audio_tracks(surah_number);
create index if not exists sakina_tracks_reciter_idx on public.sakina_audio_tracks(reciter_id);
create index if not exists sakina_tracks_active_idx on public.sakina_audio_tracks(is_active);
create index if not exists sakina_reciters_active_idx on public.sakina_reciters(is_active);

alter table public.sakina_reciters enable row level security;
alter table public.sakina_audio_tracks enable row level security;
alter table public.sakina_settings enable row level security;
alter table public.sakina_admin_audit enable row level security;

-- Public app reads published catalogue entries. Admins can also read drafts.
drop policy if exists "Public reads active reciters" on public.sakina_reciters;
create policy "Public reads active reciters" on public.sakina_reciters
for select to anon using (is_active = true);
create policy "Authenticated reads reciters" on public.sakina_reciters
for select to authenticated
using (is_active = true or ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins insert reciters" on public.sakina_reciters
for insert to authenticated with check (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins update reciters" on public.sakina_reciters
for update to authenticated
using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin')
with check (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins delete reciters" on public.sakina_reciters
for delete to authenticated using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');

drop policy if exists "Public reads active tracks" on public.sakina_audio_tracks;
create policy "Public reads active tracks" on public.sakina_audio_tracks
for select to anon using (is_active = true);
create policy "Authenticated reads tracks" on public.sakina_audio_tracks
for select to authenticated
using (is_active = true or ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins insert tracks" on public.sakina_audio_tracks
for insert to authenticated with check (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins update tracks" on public.sakina_audio_tracks
for update to authenticated
using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin')
with check (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins delete tracks" on public.sakina_audio_tracks
for delete to authenticated using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');

drop policy if exists "Public reads public settings" on public.sakina_settings;
create policy "Public reads public settings" on public.sakina_settings
for select to anon using (is_public = true);
create policy "Authenticated reads settings" on public.sakina_settings
for select to authenticated
using (is_public = true or ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins insert settings" on public.sakina_settings
for insert to authenticated with check (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins update settings" on public.sakina_settings
for update to authenticated
using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin')
with check (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins delete settings" on public.sakina_settings
for delete to authenticated using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');

create policy "Admins read audit log" on public.sakina_admin_audit
for select to authenticated
using (((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
create policy "Admins insert audit log" on public.sakina_admin_audit
for insert to authenticated
with check (
  actor = (select auth.uid())
  and ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin'
);

grant select on public.sakina_reciters, public.sakina_audio_tracks, public.sakina_settings to anon, authenticated;
grant insert, update, delete on public.sakina_reciters, public.sakina_audio_tracks, public.sakina_settings to authenticated;
grant select, insert on public.sakina_admin_audit to authenticated;

-- Publicly playable audio; only admins can upload, replace, or delete.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('sakina-media', 'sakina-media', true, 524288000, array['audio/mpeg','audio/mp4','audio/aac','audio/ogg','audio/wav','audio/x-m4a'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Public can play SAKINA audio" on storage.objects;
create policy "Public can play SAKINA audio" on storage.objects
for select to anon, authenticated using (bucket_id = 'sakina-media');
drop policy if exists "Admins upload SAKINA audio" on storage.objects;
create policy "Admins upload SAKINA audio" on storage.objects
for insert to authenticated
with check (bucket_id = 'sakina-media' and ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
drop policy if exists "Admins update SAKINA audio" on storage.objects;
create policy "Admins update SAKINA audio" on storage.objects
for update to authenticated
using (bucket_id = 'sakina-media' and ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin')
with check (bucket_id = 'sakina-media' and ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');
drop policy if exists "Admins delete SAKINA audio" on storage.objects;
create policy "Admins delete SAKINA audio" on storage.objects
for delete to authenticated
using (bucket_id = 'sakina-media' and ((select auth.jwt()) -> 'app_metadata' ->> 'role') = 'admin');

-- After creating your first Auth user, promote that exact email in SQL Editor:
-- update auth.users
-- set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || '{"role":"admin"}'::jsonb
-- where lower(email) = lower('YOUR_ADMIN_EMAIL');
-- Then sign out and sign back in so the new app_metadata claim is present.
