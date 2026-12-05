-- Meal photos for signed-in users: account copy in a private Storage bucket, path on the meal row.
-- The app works without this migration (photos then stay on-device only).

alter table public.meals add column if not exists photo_path text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('meal-photos', 'meal-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Each user reads and writes only their own folder: '<auth.uid()>/<photo id>.jpg'.
drop policy if exists "meal photos: read own" on storage.objects;
create policy "meal photos: read own"
  on storage.objects for select to authenticated
  using (bucket_id = 'meal-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "meal photos: insert own" on storage.objects;
create policy "meal photos: insert own"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'meal-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "meal photos: delete own" on storage.objects;
create policy "meal photos: delete own"
  on storage.objects for delete to authenticated
  using (bucket_id = 'meal-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
