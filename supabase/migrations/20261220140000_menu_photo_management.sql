-- SOUTHAXIS / Maré e Brasa — gestão de fotografias do cardápio
-- Executar depois das migrações initial_schema e production_backend.

alter table public.menu_items add column if not exists image_path text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('menu-photos', 'menu-photos', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists menu_photos_public_read on storage.objects;
create policy menu_photos_public_read on storage.objects for select to public using (bucket_id = 'menu-photos');

drop policy if exists menu_photos_manager_insert on storage.objects;
create policy menu_photos_manager_insert on storage.objects for insert to authenticated with check (bucket_id = 'menu-photos' and (select public.has_manager_access()));

drop policy if exists menu_photos_manager_update on storage.objects;
create policy menu_photos_manager_update on storage.objects for update to authenticated using (bucket_id = 'menu-photos' and (select public.has_manager_access())) with check (bucket_id = 'menu-photos' and (select public.has_manager_access()));

drop policy if exists menu_photos_manager_delete on storage.objects;
create policy menu_photos_manager_delete on storage.objects for delete to authenticated using (bucket_id = 'menu-photos' and (select public.has_manager_access()));
