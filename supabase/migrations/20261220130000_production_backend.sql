-- SOUTHAXIS / Maré e Brasa — backend operacional v1
-- Aplicar depois da migração initial_schema.sql num projecto Supabase novo/de teste.
create extension if not exists pgcrypto;

-- Papéis expandidos e metadados operacionais.
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check check (role in ('owner','manager','staff'));
alter table public.profiles add column if not exists is_active boolean not null default true;
alter table public.profiles add column if not exists permissions jsonb not null default '{}'::jsonb;
alter table public.profiles add column if not exists updated_at timestamptz not null default now();

create table if not exists public.dining_tables (
 id uuid primary key default gen_random_uuid(),
 table_number smallint not null unique check (table_number between 1 and 100),
 label text not null default '',
 capacity smallint not null default 4 check (capacity between 1 and 30),
 shape text not null default 'square' check (shape in ('round','square','long','any')),
 is_active boolean not null default true,
 created_at timestamptz not null default now()
);

alter table public.menu_items add column if not exists slug text;
alter table public.menu_items add column if not exists is_featured boolean not null default false;
alter table public.menu_items add column if not exists updated_at timestamptz not null default now();
update public.menu_items set slug = 'item-' || substr(id::text,1,8) where slug is null;
alter table public.menu_items alter column slug set not null;
create unique index if not exists menu_items_slug_uidx on public.menu_items(slug);

alter table public.reservations add column if not exists ref_code text;
alter table public.reservations add column if not exists reservation_date date;
alter table public.reservations add column if not exists reservation_time time;
alter table public.reservations add column if not exists table_preference text not null default 'any' check (table_preference in ('round','square','long','any'));
alter table public.reservations add column if not exists table_id uuid references public.dining_tables(id) on delete set null;
alter table public.reservations add column if not exists updated_at timestamptz not null default now();
alter table public.reservations add column if not exists handled_by uuid references auth.users(id) on delete set null;
alter table public.reservations add column if not exists arrived_at timestamptz;
alter table public.reservations add column if not exists idempotency_key text;
update public.reservations set reservation_date = (reservation_at at time zone 'Africa/Maputo')::date where reservation_date is null;
update public.reservations set reservation_time = (reservation_at at time zone 'Africa/Maputo')::time where reservation_time is null;
update public.reservations set ref_code = 'MBR-' || upper(substr(encode(gen_random_bytes(6),'hex'),1,10)) where ref_code is null;
alter table public.reservations alter column reservation_date set not null;
alter table public.reservations alter column reservation_time set not null;
alter table public.reservations alter column ref_code set not null;
create unique index if not exists reservations_ref_code_uidx on public.reservations(ref_code);
create unique index if not exists reservations_idempotency_uidx on public.reservations(idempotency_key) where idempotency_key is not null;
create index if not exists reservations_phone_date_idx on public.reservations(phone,reservation_date);

alter table public.orders add column if not exists ref_code text;
alter table public.orders add column if not exists table_id uuid references public.dining_tables(id) on delete set null;
alter table public.orders add column if not exists guest_count smallint check (guest_count between 1 and 30);
alter table public.orders add column if not exists updated_at timestamptz not null default now();
alter table public.orders add column if not exists handled_by uuid references auth.users(id) on delete set null;
update public.orders set ref_code = 'MBO-' || upper(substr(encode(gen_random_bytes(6),'hex'),1,10)) where ref_code is null;
alter table public.orders alter column ref_code set not null;
create unique index if not exists orders_ref_code_uidx on public.orders(ref_code);

alter table public.order_items add column if not exists line_total numeric(12,2) generated always as (quantity * unit_price) stored;

create table if not exists public.audit_log (
 id bigint generated always as identity primary key,
 actor_id uuid references auth.users(id) on delete set null,
 action text not null,
 entity_type text not null,
 entity_id text,
 details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);
create index if not exists audit_log_created_idx on public.audit_log(created_at desc);

create table if not exists public.restaurant_settings (
 id boolean primary key default true check (id),
 restaurant_name text not null default 'Maré e Brasa',
 phone text not null default '',
 email text not null default '',
 address text not null default '',
 opening_hours jsonb not null default '{}'::jsonb,
 reservation_notice text not null default 'O pedido só fica confirmado depois da resposta do restaurante.',
 updated_at timestamptz not null default now()
);
insert into public.restaurant_settings(id) values(true) on conflict(id) do nothing;

create or replace function public.has_staff_access()
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.profiles p where p.user_id=(select auth.uid()) and p.is_active and p.role in ('owner','manager','staff'));
$$;
create or replace function public.has_manager_access()
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.profiles p where p.user_id=(select auth.uid()) and p.is_active and p.role in ('owner','manager'));
$$;
create or replace function public.has_owner_access()
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.profiles p where p.user_id=(select auth.uid()) and p.is_active and p.role='owner');
$$;
revoke all on function public.has_staff_access() from public, anon;
revoke all on function public.has_manager_access() from public, anon;
revoke all on function public.has_owner_access() from public, anon;
grant execute on function public.has_staff_access() to authenticated;
grant execute on function public.has_manager_access() to authenticated;
grant execute on function public.has_owner_access() to authenticated;

-- Todas as tabelas operacionais protegidas por RLS.
alter table public.dining_tables enable row level security;
alter table public.audit_log enable row level security;
alter table public.restaurant_settings enable row level security;

-- Recriar políticas de gestão para os papéis actualizados.
drop policy if exists profiles_select_self on public.profiles;
drop policy if exists profiles_insert_owner on public.profiles;
drop policy if exists profiles_update_owner on public.profiles;
drop policy if exists profiles_delete_owner on public.profiles;
create policy profiles_select_self on public.profiles for select to authenticated using (user_id=(select auth.uid()) or (select public.has_owner_access()));
create policy profiles_insert_owner on public.profiles for insert to authenticated with check ((select public.has_owner_access()));
create policy profiles_update_owner on public.profiles for update to authenticated using ((select public.has_owner_access())) with check ((select public.has_owner_access()));
create policy profiles_delete_owner on public.profiles for delete to authenticated using ((select public.has_owner_access()));

-- Política staff comum; só owner/manager podem gerir funcionários e configurações.
drop policy if exists reservations_staff_select on public.reservations;
drop policy if exists reservations_staff_insert on public.reservations;
drop policy if exists reservations_staff_update on public.reservations;
drop policy if exists reservations_staff_delete on public.reservations;
create policy reservations_staff_select on public.reservations for select to authenticated using ((select public.has_staff_access()));
create policy reservations_staff_insert on public.reservations for insert to authenticated with check ((select public.has_staff_access()));
create policy reservations_staff_update on public.reservations for update to authenticated using ((select public.has_staff_access())) with check ((select public.has_staff_access()));
create policy reservations_staff_delete on public.reservations for delete to authenticated using ((select public.has_manager_access()));

drop policy if exists orders_staff_select on public.orders;
drop policy if exists orders_staff_insert on public.orders;
drop policy if exists orders_staff_update on public.orders;
drop policy if exists orders_staff_delete on public.orders;
create policy orders_staff_select on public.orders for select to authenticated using ((select public.has_staff_access()));
create policy orders_staff_insert on public.orders for insert to authenticated with check ((select public.has_staff_access()));
create policy orders_staff_update on public.orders for update to authenticated using ((select public.has_staff_access())) with check ((select public.has_staff_access()));
create policy orders_staff_delete on public.orders for delete to authenticated using ((select public.has_manager_access()));

drop policy if exists order_items_staff_select on public.order_items;
drop policy if exists order_items_staff_insert on public.order_items;
drop policy if exists order_items_staff_update on public.order_items;
drop policy if exists order_items_staff_delete on public.order_items;
create policy order_items_staff_select on public.order_items for select to authenticated using ((select public.has_staff_access()));
create policy order_items_staff_insert on public.order_items for insert to authenticated with check ((select public.has_staff_access()));
create policy order_items_staff_update on public.order_items for update to authenticated using ((select public.has_staff_access())) with check ((select public.has_staff_access()));
create policy order_items_staff_delete on public.order_items for delete to authenticated using ((select public.has_manager_access()));

create policy dining_tables_staff_all on public.dining_tables for all to authenticated using ((select public.has_staff_access())) with check ((select public.has_staff_access()));
create policy audit_log_staff_read on public.audit_log for select to authenticated using ((select public.has_manager_access()));
create policy settings_staff_read on public.restaurant_settings for select to authenticated using ((select public.has_staff_access()));
create policy settings_manager_update on public.restaurant_settings for update to authenticated using ((select public.has_manager_access())) with check ((select public.has_manager_access()));

-- Ajustar grants para novas tabelas. Escrita pública passa exclusivamente pela Function no servidor.
revoke all on public.dining_tables, public.audit_log, public.restaurant_settings from anon, authenticated;
grant select,insert,update,delete on public.dining_tables to authenticated;
grant select on public.audit_log to authenticated;
grant select,update on public.restaurant_settings to authenticated;
revoke insert,update,delete on public.reservations,public.orders,public.order_items from anon;
revoke insert,update,delete on public.menu_items from anon;

-- 12 mesas iniciais, editáveis pelo painel.
insert into public.dining_tables(table_number,label,capacity,shape)
select n, 'Mesa '||lpad(n::text,2,'0'), case when n in (1,2,3,4) then 2 when n in (5,6,7,8,9,10) then 4 else 6 end, 'square'
from generate_series(1,12) n on conflict(table_number) do nothing;

-- Nota: a chave service_role só pode existir como segredo da Cloudflare Function.

-- Estados adicionais usados pela operação diária.
alter table public.reservations drop constraint if exists reservations_status_check;
alter table public.reservations add constraint reservations_status_check check (status in ('pending','confirmed','declined','cancelled','arrived','completed','no_show'));
alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders add constraint orders_status_check check (status in ('new','accepted','preparing','ready','completed','cancelled'));
grant insert on public.audit_log to authenticated;
create policy audit_log_staff_insert on public.audit_log for insert to authenticated with check ((select public.has_staff_access()) and actor_id=(select auth.uid()));

-- Cardápio demonstrativo inicial. Substituir nomes, preços e fotografias após validação do restaurante.
insert into public.menu_items(slug,name,description,category,price,image_url,is_active,is_featured,display_order) values
('p1','Camarão tigre na brasa','Grelhado no ponto, alho, limão e ervas frescas.','Marisco',1480,'/assets/grilled-shrimp.jpg',true,true,1),
('p2','Picanha à brasa','Corte suculento, sal de pedra e molho da casa.','Grelhados',1250,'/assets/steak-grill.jpg',true,true,2),
('p3','Peixe do dia','Pescado fresco, grelhado e servido com limão.','Marisco',950,'/assets/grilled-fish.jpg',true,true,3),
('p4','Caril de caranguejo','Caranguejo, coco e especiarias, com arroz perfumado.','Receitas da casa',1200,'/assets/seafood-prawns.jpg',true,true,4),
('p5','Espetada de camarão','Camarões grelhados com acompanhamento do dia.','Marisco',1080,'/assets/grilled-shrimp.jpg',true,true,5),
('p6','Matapa com caranguejo','Folhas de mandioca, amendoim, coco e caranguejo.','Receitas da casa',780,'/assets/grilled-fish.jpg',true,false,6),
('p7','Arroz de coco','Arroz aromático cozido lentamente em leite de coco.','Acompanhamentos',180,'/assets/seafood-prawns.jpg',true,false,7),
('p8','Pudim de coco','Textura cremosa, caramelo leve e coco tostado.','Sobremesas',280,'/assets/steak-platter.jpg',true,false,8),
('p9','Sumo natural','Manga, maracujá ou fruta da época.','Bebidas',150,'/assets/grilled-fish.jpg',true,false,9)
on conflict(slug) do update set name=excluded.name,description=excluded.description,category=excluded.category,price=excluded.price,image_url=excluded.image_url,is_active=true,is_featured=excluded.is_featured,display_order=excluded.display_order;

-- Só proprietário/gerente podem alterar catálogo; funcionários mantêm leitura operacional.
drop policy if exists menu_items_staff_insert on public.menu_items;
drop policy if exists menu_items_staff_update on public.menu_items;
drop policy if exists menu_items_staff_delete on public.menu_items;
create policy menu_items_manager_insert on public.menu_items for insert to authenticated with check ((select public.has_manager_access()));
create policy menu_items_manager_update on public.menu_items for update to authenticated using ((select public.has_manager_access())) with check ((select public.has_manager_access()));
create policy menu_items_manager_delete on public.menu_items for delete to authenticated using ((select public.has_manager_access()));
