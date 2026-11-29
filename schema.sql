-- Business Manager: shared distributor workspace schema
create extension if not exists pgcrypto;

create table if not exists public.workspaces (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'Business Manager',
  currency_code text not null default 'BDT',
  currency_symbol text not null default '৳',
  created_at timestamptz not null default now()
);

create table if not exists public.workspace_members (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin','sales')),
  display_name text,
  created_at timestamptz not null default now(),
  primary key (workspace_id, user_id)
);

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  customer_code text,
  name text not null,
  customer_type text not null check (customer_type in ('wholesale','retail','both')),
  phone text,
  address text,
  opening_due numeric(14,2) not null default 0,
  is_active boolean not null default true,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  sku text,
  name text not null,
  unit text not null default 'pcs',
  purchase_price numeric(14,2) not null default 0,
  wholesale_price numeric(14,2) not null default 0,
  retail_price numeric(14,2) not null default 0,
  opening_stock numeric(14,3) not null default 0,
  reorder_level numeric(14,3) not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.sales (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  invoice_no text not null,
  customer_id uuid not null references public.customers(id),
  sale_type text not null check (sale_type in ('wholesale','retail')),
  payment_type text not null check (payment_type in ('cash','credit','partial')),
  sale_date date not null default current_date,
  subtotal numeric(14,2) not null default 0,
  discount numeric(14,2) not null default 0,
  total numeric(14,2) not null default 0,
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (workspace_id, invoice_no),
  check (subtotal >= 0 and discount >= 0 and total >= 0 and discount <= subtotal)
);

create table if not exists public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  product_id uuid not null references public.products(id),
  quantity numeric(14,3) not null check (quantity > 0),
  unit_price numeric(14,2) not null check (unit_price >= 0),
  unit_cost numeric(14,2) not null check (unit_cost >= 0),
  line_total numeric(14,2) generated always as (round(quantity * unit_price, 2)) stored
);

create table if not exists public.collections (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  customer_id uuid not null references public.customers(id),
  sale_id uuid references public.sales(id),
  amount numeric(14,2) not null check (amount > 0),
  payment_method text not null default 'cash' check (payment_method in ('cash','bank','mobile_banking','cheque','other')),
  collection_date date not null default current_date,
  reference_no text,
  notes text,
  received_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  product_id uuid not null references public.products(id),
  movement_type text not null check (movement_type in ('opening','purchase','sale','return_in','return_out','adjustment')),
  quantity_in numeric(14,3) not null default 0,
  quantity_out numeric(14,3) not null default 0,
  reference text,
  movement_date date not null default current_date,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  check (quantity_in >= 0 and quantity_out >= 0 and not (quantity_in > 0 and quantity_out > 0))
);

create table if not exists public.purchases (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  supplier_name text not null,
  purchase_no text,
  purchase_date date not null default current_date,
  total numeric(14,2) not null default 0,
  payment_type text not null default 'cash' check (payment_type in ('cash','credit','partial')),
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  category text not null,
  description text,
  amount numeric(14,2) not null check (amount > 0),
  expense_date date not null default current_date,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

-- Membership helpers. SECURITY DEFINER avoids RLS recursion on workspace_members.
create or replace function public.is_workspace_member(wid uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists (
  select 1 from public.workspace_members m
  where m.workspace_id = wid and m.user_id = auth.uid()
); $$;

create or replace function public.is_workspace_admin(wid uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists (
  select 1 from public.workspace_members m
  where m.workspace_id = wid and m.user_id = auth.uid() and m.role = 'admin'
); $$;

alter table public.workspaces enable row level security;
alter table public.workspace_members enable row level security;
alter table public.customers enable row level security;
alter table public.products enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.collections enable row level security;
alter table public.stock_movements enable row level security;
alter table public.purchases enable row level security;
alter table public.expenses enable row level security;

-- Workspace and membership visibility
create policy "members read workspace" on public.workspaces for select
using (public.is_workspace_member(id));
create policy "admins update workspace" on public.workspaces for update
using (public.is_workspace_admin(id)) with check (public.is_workspace_admin(id));

create policy "members read membership" on public.workspace_members for select
using (public.is_workspace_member(workspace_id));
create policy "admins manage membership" on public.workspace_members for all
using (public.is_workspace_admin(workspace_id))
with check (public.is_workspace_admin(workspace_id));

-- Shared business data: every member can read and create/update business records.
do $$
declare t text;
begin
  foreach t in array array['customers','products','sales','collections','stock_movements','purchases','expenses'] loop
    execute format('create policy "members read %1$s" on public.%1$I for select using (public.is_workspace_member(workspace_id))', t);
    execute format('create policy "members insert %1$s" on public.%1$I for insert with check (public.is_workspace_member(workspace_id))', t);
    execute format('create policy "members update %1$s" on public.%1$I for update using (public.is_workspace_member(workspace_id)) with check (public.is_workspace_member(workspace_id))', t);
    execute format('create policy "admins delete %1$s" on public.%1$I for delete using (public.is_workspace_admin(workspace_id))', t);
  end loop;
end $$;

-- Sale items are accessible through the sale's workspace membership.
create policy "members read sale items" on public.sale_items for select
using (exists (select 1 from public.sales s where s.id = sale_id and public.is_workspace_member(s.workspace_id)));
create policy "members insert sale items" on public.sale_items for insert
with check (exists (select 1 from public.sales s where s.id = sale_id and public.is_workspace_member(s.workspace_id)));
create policy "members update sale items" on public.sale_items for update
using (exists (select 1 from public.sales s where s.id = sale_id and public.is_workspace_member(s.workspace_id)))
with check (exists (select 1 from public.sales s where s.id = sale_id and public.is_workspace_member(s.workspace_id)));
create policy "admins delete sale items" on public.sale_items for delete
using (exists (select 1 from public.sales s where s.id = sale_id and public.is_workspace_admin(s.workspace_id)));

-- Bootstrap after creating your first Supabase Auth user:
-- Replace the email below and run this block once in Supabase SQL Editor.
-- do $$
-- declare new_workspace uuid;
-- declare admin_user uuid;
-- begin
--   select id into admin_user from auth.users where email = 'YOUR_FIRST_ADMIN_EMAIL';
--   if admin_user is null then raise exception 'Create the admin Auth user first'; end if;
--   insert into public.workspaces(name) values ('Business Manager') returning id into new_workspace;
--   insert into public.workspace_members(workspace_id,user_id,role,display_name)
--   values (new_workspace, admin_user, 'admin', 'Admin');
-- end $$;
