-- Maré e Brasa — esquema inicial para integração manual
-- Revise e teste num projecto Supabase de desenvolvimento antes de usar dados reais.
-- Esta migração NÃO liga a interface HTML à base de dados.

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  role text not null default 'staff' check (role in ('owner', 'staff')),
  created_at timestamptz not null default now()
);

create table if not exists public.menu_items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text not null default '',
  category text not null default 'Principal',
  price numeric(12,2) not null check (price >= 0),
  image_url text,
  is_active boolean not null default true,
  display_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.reservations (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null,
  phone text not null,
  email text,
  reservation_at timestamptz not null,
  guest_count smallint not null check (guest_count between 1 and 30),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'declined', 'cancelled', 'completed')),
  notes text not null default '' check (char_length(notes) <= 2000),
  created_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null,
  phone text not null,
  email text,
  status text not null default 'new' check (status in ('new', 'accepted', 'preparing', 'ready', 'completed', 'cancelled')),
  total numeric(12,2) not null default 0 check (total >= 0),
  currency char(3) not null default 'MZN',
  notes text not null default '' check (char_length(notes) <= 2000),
  created_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  menu_item_id uuid references public.menu_items(id) on delete set null,
  item_name text not null,
  quantity smallint not null check (quantity between 1 and 99),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  created_at timestamptz not null default now()
);

create index if not exists menu_items_active_order_idx on public.menu_items (is_active, display_order);
create index if not exists reservations_date_status_idx on public.reservations (reservation_at, status);
create index if not exists orders_created_status_idx on public.orders (created_at desc, status);
create index if not exists order_items_order_id_idx on public.order_items (order_id);

-- Funções auxiliares SECURITY DEFINER para evitar recursão das políticas de profiles.
create or replace function public.has_staff_access()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.user_id = (select auth.uid())
      and p.role in ('owner', 'staff')
  );
$$;

create or replace function public.has_owner_access()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.user_id = (select auth.uid())
      and p.role = 'owner'
  );
$$;

revoke all on function public.has_staff_access() from public, anon;
revoke all on function public.has_owner_access() from public, anon;
grant execute on function public.has_staff_access() to authenticated;
grant execute on function public.has_owner_access() to authenticated;

-- RLS explícita e privilégios mínimos: visitantes só podem ler artigos activos do menu.
alter table public.profiles enable row level security;
alter table public.menu_items enable row level security;
alter table public.reservations enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

revoke all on table public.profiles from anon, authenticated;
revoke all on table public.menu_items from anon, authenticated;
revoke all on table public.reservations from anon, authenticated;
revoke all on table public.orders from anon, authenticated;
revoke all on table public.order_items from anon, authenticated;

grant select, insert, update, delete on table public.profiles to authenticated;
grant select on table public.menu_items to anon;
grant select, insert, update, delete on table public.menu_items to authenticated;
grant select, insert, update, delete on table public.reservations to authenticated;
grant select, insert, update, delete on table public.orders to authenticated;
grant select, insert, update, delete on table public.order_items to authenticated;

-- Perfis: cada utilizador lê o próprio perfil; apenas um owner gere perfis e papéis.
create policy profiles_select_self on public.profiles
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.has_owner_access()));
create policy profiles_insert_owner on public.profiles
  for insert to authenticated
  with check ((select public.has_owner_access()));
create policy profiles_update_owner on public.profiles
  for update to authenticated
  using ((select public.has_owner_access()))
  with check ((select public.has_owner_access()));
create policy profiles_delete_owner on public.profiles
  for delete to authenticated
  using ((select public.has_owner_access()));

-- Menu: leitura pública apenas do que está activo; equipa autenticada gere o catálogo.
create policy menu_items_public_active on public.menu_items
  for select to anon, authenticated
  using (is_active = true);
create policy menu_items_staff_select_all on public.menu_items
  for select to authenticated
  using ((select public.has_staff_access()));
create policy menu_items_staff_insert on public.menu_items
  for insert to authenticated
  with check ((select public.has_staff_access()));
create policy menu_items_staff_update on public.menu_items
  for update to authenticated
  using ((select public.has_staff_access()))
  with check ((select public.has_staff_access()));
create policy menu_items_staff_delete on public.menu_items
  for delete to authenticated
  using ((select public.has_staff_access()));

-- Reservas e encomendas não aceitam escrita directa de visitantes.
-- A interface pública deve enviar submissões a um endpoint servidor validado.
create policy reservations_staff_select on public.reservations
  for select to authenticated using ((select public.has_staff_access()));
create policy reservations_staff_insert on public.reservations
  for insert to authenticated with check ((select public.has_staff_access()));
create policy reservations_staff_update on public.reservations
  for update to authenticated using ((select public.has_staff_access()))
  with check ((select public.has_staff_access()));
create policy reservations_staff_delete on public.reservations
  for delete to authenticated using ((select public.has_staff_access()));

create policy orders_staff_select on public.orders
  for select to authenticated using ((select public.has_staff_access()));
create policy orders_staff_insert on public.orders
  for insert to authenticated with check ((select public.has_staff_access()));
create policy orders_staff_update on public.orders
  for update to authenticated using ((select public.has_staff_access()))
  with check ((select public.has_staff_access()));
create policy orders_staff_delete on public.orders
  for delete to authenticated using ((select public.has_staff_access()));

create policy order_items_staff_select on public.order_items
  for select to authenticated using ((select public.has_staff_access()));
create policy order_items_staff_insert on public.order_items
  for insert to authenticated with check ((select public.has_staff_access()));
create policy order_items_staff_update on public.order_items
  for update to authenticated using ((select public.has_staff_access()))
  with check ((select public.has_staff_access()));
create policy order_items_staff_delete on public.order_items
  for delete to authenticated using ((select public.has_staff_access()));
