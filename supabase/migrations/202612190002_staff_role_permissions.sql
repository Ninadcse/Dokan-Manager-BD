-- Dokan Manager BD: tighten catalog permissions by staff role.
create or replace function public.is_shop_manager(p_shop_id uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
 select exists(select 1 from public.shop_members
   where shop_id=p_shop_id and user_id=auth.uid()
     and is_active=true and role in ('owner','manager'));
$$;

drop policy if exists "categories_member_all" on public.categories;
create policy "categories_member_read" on public.categories for select to authenticated using (public.is_shop_member(shop_id));
create policy "categories_manager_write" on public.categories for all to authenticated
 using (public.is_shop_manager(shop_id)) with check (public.is_shop_manager(shop_id));

drop policy if exists "products_member_all" on public.products;
create policy "products_member_read" on public.products for select to authenticated using (public.is_shop_member(shop_id));
create policy "products_manager_write" on public.products for all to authenticated
 using (public.is_shop_manager(shop_id)) with check (public.is_shop_manager(shop_id));

drop policy if exists "customers_member_all" on public.customers;
create policy "customers_member_read" on public.customers for select to authenticated using (public.is_shop_member(shop_id));
create policy "customers_member_insert" on public.customers for insert to authenticated with check (public.is_shop_member(shop_id));
create policy "customers_manager_update_delete" on public.customers for update to authenticated
 using (public.is_shop_manager(shop_id)) with check (public.is_shop_manager(shop_id));
create policy "customers_manager_delete" on public.customers for delete to authenticated using (public.is_shop_manager(shop_id));
