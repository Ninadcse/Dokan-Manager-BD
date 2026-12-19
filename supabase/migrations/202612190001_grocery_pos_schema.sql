-- Dokan Manager BD: initial grocery POS schema
-- Apply in Supabase SQL Editor. This migration is designed for a multi-shop SaaS.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  created_at timestamptz not null default now()
);

create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner_id uuid not null references auth.users(id),
  currency_code text not null default 'BDT',
  created_at timestamptz not null default now()
);

create table if not exists public.shop_members (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'cashier' check (role in ('owner','manager','cashier')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(shop_id, user_id)
);

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now(),
  unique(shop_id, name),
  unique(id, shop_id)
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  category_id uuid,
  name text not null,
  barcode text,
  sku text,
  unit text not null default 'pcs',
  cost_price numeric(12,2) not null default 0 check (cost_price >= 0),
  selling_price numeric(12,2) not null check (selling_price >= 0),
  stock_qty numeric(14,3) not null default 0 check (stock_qty >= 0),
  low_stock_level numeric(14,3) not null default 5 check (low_stock_level >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (category_id, shop_id) references public.categories(id, shop_id),
  unique(id, shop_id)
);

create unique index if not exists products_shop_barcode_unique
  on public.products(shop_id, barcode) where barcode is not null and barcode <> '';

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  name text not null,
  phone text,
  address text,
  created_at timestamptz not null default now(),
  unique(id, shop_id)
);

create table if not exists public.sales (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  invoice_no text not null,
  customer_id uuid,
  cashier_id uuid not null references auth.users(id),
  subtotal numeric(12,2) not null default 0,
  discount numeric(12,2) not null default 0 check (discount >= 0),
  total numeric(12,2) not null default 0,
  paid_amount numeric(12,2) not null default 0,
  due_amount numeric(12,2) not null default 0,
  payment_status text not null default 'paid' check (payment_status in ('paid','partial','due')),
  payment_method text not null default 'cash' check (payment_method in ('cash','card','bkash','nagad','rocket','other','credit')),
  created_at timestamptz not null default now(),
  foreign key (customer_id, shop_id) references public.customers(id, shop_id),
  unique(shop_id, invoice_no)
);

create table if not exists public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id uuid not null,
  product_name text not null,
  barcode text,
  quantity numeric(14,3) not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  line_total numeric(12,2) not null check (line_total >= 0),
  foreign key (product_id, shop_id) references public.products(id, shop_id)
);

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id uuid not null,
  movement_type text not null check (movement_type in ('opening','purchase','sale','return','adjustment')),
  quantity_change numeric(14,3) not null,
  reference_id uuid,
  note text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  foreign key (product_id, shop_id) references public.products(id, shop_id)
);

create table if not exists public.sale_payments (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  sale_id uuid not null references public.sales(id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  method text not null,
  reference text,
  received_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create index if not exists products_shop_name_idx on public.products(shop_id, name);
create index if not exists sales_shop_created_idx on public.sales(shop_id, created_at desc);
create index if not exists stock_movements_shop_created_idx on public.stock_movements(shop_id, created_at desc);

-- Security helper: avoids recursive RLS checks on shop_members.
create or replace function public.is_shop_member(p_shop_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.shop_members m
    where m.shop_id = p_shop_id
      and m.user_id = auth.uid()
      and m.is_active = true
  );
$$;

alter table public.profiles enable row level security;
alter table public.shops enable row level security;
alter table public.shop_members enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.customers enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.stock_movements enable row level security;
alter table public.sale_payments enable row level security;

create policy "profiles_select_self" on public.profiles for select to authenticated using (id = auth.uid());
create policy "profiles_insert_self" on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "profiles_update_self" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy "shops_member_select" on public.shops for select to authenticated using (public.is_shop_member(id) or owner_id = auth.uid());
create policy "shops_owner_insert" on public.shops for insert to authenticated with check (owner_id = auth.uid());
create policy "shops_owner_update" on public.shops for update to authenticated using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy "members_select_same_shop" on public.shop_members for select to authenticated using (public.is_shop_member(shop_id) or user_id = auth.uid());
create policy "members_owner_manage" on public.shop_members for all to authenticated using (
  exists(select 1 from public.shops s where s.id = shop_id and s.owner_id = auth.uid())
) with check (
  exists(select 1 from public.shops s where s.id = shop_id and s.owner_id = auth.uid())
);

create policy "categories_member_all" on public.categories for all to authenticated using (public.is_shop_member(shop_id)) with check (public.is_shop_member(shop_id));
create policy "products_member_all" on public.products for all to authenticated using (public.is_shop_member(shop_id)) with check (public.is_shop_member(shop_id));
create policy "customers_member_all" on public.customers for all to authenticated using (public.is_shop_member(shop_id)) with check (public.is_shop_member(shop_id));
create policy "sales_member_select" on public.sales for select to authenticated using (public.is_shop_member(shop_id));
create policy "sale_items_member_select" on public.sale_items for select to authenticated using (public.is_shop_member(shop_id));
create policy "stock_movements_member_select" on public.stock_movements for select to authenticated using (public.is_shop_member(shop_id));
create policy "sale_payments_member_select" on public.sale_payments for select to authenticated using (public.is_shop_member(shop_id));

-- Atomic checkout: sale, sale lines, stock deductions and payment are all committed together.
create or replace function public.checkout_sale(
  p_shop_id uuid,
  p_items jsonb,
  p_payment_method text default 'cash',
  p_amount_paid numeric default null,
  p_customer_id uuid default null,
  p_discount numeric default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user uuid := auth.uid();
  v_invoice text;
  v_sale_id uuid := gen_random_uuid();
  v_subtotal numeric(12,2) := 0;
  v_total numeric(12,2);
  v_paid numeric(12,2);
  v_due numeric(12,2);
  v_item jsonb;
  v_product public.products%rowtype;
  v_qty numeric(14,3);
  v_line numeric(12,2);
  v_count integer := 0;
  v_method text := lower(coalesce(p_payment_method, 'cash'));
begin
  if v_user is null then raise exception 'Authentication required'; end if;
  if not public.is_shop_member(p_shop_id) then raise exception 'You are not a member of this shop'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Cart is empty';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(p_items) as item(value)
    group by item.value->>'product_id'
    having count(*) > 1
  ) then
    raise exception 'Cart contains duplicate product lines; combine quantities before checkout';
  end if;
  if p_discount < 0 then raise exception 'Discount cannot be negative'; end if;
  if v_method not in ('cash','card','bkash','nagad','rocket','other','credit') then
    raise exception 'Unsupported payment method';
  end if;

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_qty := (v_item->>'quantity')::numeric;
    if v_qty <= 0 then raise exception 'Quantity must be greater than zero'; end if;
    select * into v_product
      from public.products
      where id = (v_item->>'product_id')::uuid
        and shop_id = p_shop_id
        and is_active = true
      for update;
    if not found then raise exception 'Product not found or inactive'; end if;
    if v_product.stock_qty < v_qty then
      raise exception 'Insufficient stock for % (available: %)', v_product.name, v_product.stock_qty;
    end if;
    v_line := round(v_product.selling_price * v_qty, 2);
    v_subtotal := v_subtotal + v_line;
    v_count := v_count + 1;
  end loop;

  v_total := greatest(0, v_subtotal - p_discount);
  v_paid := least(v_total, greatest(0, coalesce(p_amount_paid, v_total)));
  v_due := v_total - v_paid;
  if v_due > 0 and p_customer_id is null then
    raise exception 'Select a customer for a credit or partial-payment sale';
  end if;
  if p_customer_id is not null and not exists (
    select 1 from public.customers where id = p_customer_id and shop_id = p_shop_id
  ) then raise exception 'Customer does not belong to this shop'; end if;

  v_invoice := 'DMB-' || to_char(now(), 'YYMMDD') || '-' || upper(substr(replace(v_sale_id::text,'-',''),1,8));

  insert into public.sales(id, shop_id, invoice_no, customer_id, cashier_id, subtotal, discount, total, paid_amount, due_amount, payment_status, payment_method)
  values(v_sale_id, p_shop_id, v_invoice, p_customer_id, v_user, v_subtotal, p_discount, v_total, v_paid, v_due,
    case when v_due = 0 then 'paid' when v_paid = 0 then 'due' else 'partial' end, v_method);

  for v_item in select value from jsonb_array_elements(p_items)
  loop
    v_qty := (v_item->>'quantity')::numeric;
    select * into v_product from public.products
      where id = (v_item->>'product_id')::uuid and shop_id = p_shop_id and is_active = true
      for update;
    if not found or v_product.stock_qty < v_qty then raise exception 'Stock changed during checkout; please retry'; end if;
    v_line := round(v_product.selling_price * v_qty, 2);

    insert into public.sale_items(sale_id, shop_id, product_id, product_name, barcode, quantity, unit_price, line_total)
    values(v_sale_id, p_shop_id, v_product.id, v_product.name, v_product.barcode, v_qty, v_product.selling_price, v_line);

    update public.products set stock_qty = stock_qty - v_qty, updated_at = now()
      where id = v_product.id and shop_id = p_shop_id;

    insert into public.stock_movements(shop_id, product_id, movement_type, quantity_change, reference_id, note, created_by)
    values(p_shop_id, v_product.id, 'sale', -v_qty, v_sale_id, 'POS checkout ' || v_invoice, v_user);
  end loop;

  if v_paid > 0 then
    insert into public.sale_payments(shop_id, sale_id, amount, method, received_by)
    values(p_shop_id, v_sale_id, v_paid, v_method, v_user);
  end if;

  return jsonb_build_object(
    'sale_id', v_sale_id,
    'invoice_no', v_invoice,
    'subtotal', v_subtotal,
    'discount', p_discount,
    'total', v_total,
    'paid_amount', v_paid,
    'due_amount', v_due,
    'payment_status', case when v_due = 0 then 'paid' when v_paid = 0 then 'due' else 'partial' end,
    'line_count', v_count
  );
end;
$$;

revoke all on function public.checkout_sale(uuid, jsonb, text, numeric, uuid, numeric) from public;
grant execute on function public.checkout_sale(uuid, jsonb, text, numeric, uuid, numeric) to authenticated;

-- Automatically enroll a shop owner as its owner member.
create or replace function public.add_shop_owner_as_member()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.shop_members(shop_id, user_id, role, is_active)
  values (new.id, new.owner_id, 'owner', true)
  on conflict (shop_id, user_id) do update set role = 'owner', is_active = true;
  return new;
end;
$$;

drop trigger if exists shops_add_owner_member on public.shops;
create trigger shops_add_owner_member
after insert on public.shops
for each row execute function public.add_shop_owner_as_member();
