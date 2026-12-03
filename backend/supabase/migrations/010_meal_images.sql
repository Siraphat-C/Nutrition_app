-- Food photo for each saved meal.
-- The backend shrinks the photo (640 px, JPEG) and stores it in a PRIVATE bucket.
-- The app only sees photos through short-lived signed URLs made by the backend.
-- Run once in Supabase SQL Editor. Safe to run again.

-- 1) where the photo is stored in the bucket: <user_id>/<saved_menu_id>.jpg
alter table public.saved_menu add column if not exists image_path text;

-- 2) private bucket, JPEG only, at most 1 MB per file
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('meal-images', 'meal-images', false, 1048576, array['image/jpeg'])
on conflict (id) do nothing;

notify pgrst, 'reload schema';
