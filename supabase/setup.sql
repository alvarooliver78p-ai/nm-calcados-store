create extension if not exists pgcrypto;
create schema if not exists private;

create or replace function private.is_store_admin()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce((auth.jwt() -> 'app_metadata' ->> 'store_role') = 'admin', false);
$$;

grant usage on schema private to anon, authenticated;
grant execute on function private.is_store_admin() to anon, authenticated;

create sequence if not exists public.nm_order_number_seq;

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  description text not null default '',
  sort_order integer not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories(id) on delete restrict,
  slug text not null unique,
  name text not null,
  description text not null default '',
  material text not null default '',
  published boolean not null default false,
  featured boolean not null default false,
  badge text not null default '',
  image_url text,
  sort_order integer not null default 0,
  compare_at_cents integer check (compare_at_cents is null or compare_at_cents >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  sku text not null unique,
  size_label text not null,
  color_name text not null,
  color_hex text not null default '#d9d9c7',
  price_cents integer not null check (price_cents >= 0),
  stock_on_hand integer not null default 0 check (stock_on_hand >= 0),
  reserved_quantity integer not null default 0 check (reserved_quantity >= 0 and reserved_quantity <= stock_on_hand),
  available_quantity integer generated always as (stock_on_hand - reserved_quantity) stored,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (product_id, size_label, color_name)
);

create table public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  phone text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  recipient text not null,
  postal_code text not null,
  street text not null,
  number text not null,
  complement text not null default '',
  neighborhood text not null default '',
  city text not null,
  state text not null,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique default (
    'NM-' || to_char(now(), 'YYMMDD') || '-' ||
    lpad(nextval('public.nm_order_number_seq')::text, 6, '0')
  ),
  customer_id uuid references public.profiles(user_id) on delete set null,
  customer_email text not null,
  status text not null default 'awaiting_payment'
    check (status in ('awaiting_payment','payment_pending','paid','processing','shipped','delivered','cancelled','refunded')),
  payment_status text not null default 'pending'
    check (payment_status in ('pending','paid','failed','cancelled','refunded')),
  shipping_address jsonb not null,
  subtotal_cents integer not null check (subtotal_cents >= 0),
  shipping_cents integer not null default 0 check (shipping_cents >= 0),
  total_cents integer not null check (total_cents = subtotal_cents + shipping_cents),
  stripe_session_id text unique,
  stripe_payment_intent_id text,
  reserved_until timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  variant_id uuid references public.product_variants(id) on delete set null,
  product_name_snapshot text not null,
  sku_snapshot text not null,
  size_snapshot text not null,
  color_snapshot text not null,
  quantity integer not null check (quantity > 0),
  unit_price_cents integer not null check (unit_price_cents >= 0),
  created_at timestamptz not null default now()
);

create table public.inventory_movements (
  id uuid primary key default gen_random_uuid(),
  variant_id uuid not null references public.product_variants(id) on delete restrict,
  actor_id uuid references public.profiles(user_id) on delete set null,
  order_id uuid references public.orders(id) on delete set null,
  quantity_delta integer not null default 0,
  reserved_delta integer not null default 0,
  reason text not null check (reason in ('restock','correction','reserve','release','sale')),
  note text not null default '',
  created_at timestamptz not null default now()
);

create table public.wishlists (
  user_id uuid not null references public.profiles(user_id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);

create table public.store_settings (
  setting_key text primary key,
  value jsonb not null,
  is_public boolean not null default false,
  updated_at timestamptz not null default now()
);

create table public.stripe_events (
  event_id text primary key,
  event_type text not null,
  received_at timestamptz not null default now()
);

create index products_published_sort_idx on public.products (published, featured desc, sort_order, created_at desc);
create index products_category_idx on public.products (category_id, published);
create index variants_product_size_idx on public.product_variants (product_id, size_label) where active;
create index orders_customer_created_idx on public.orders (customer_id, created_at desc);
create index orders_status_created_idx on public.orders (status, created_at desc);
create index order_items_order_idx on public.order_items (order_id);
create index inventory_variant_created_idx on public.inventory_movements (variant_id, created_at desc);
create index inventory_actor_idx on public.inventory_movements (actor_id);
create index inventory_order_idx on public.inventory_movements (order_id);
create index customer_addresses_user_idx on public.customer_addresses (user_id, is_default desc);
create index order_items_variant_idx on public.order_items (variant_id);
create index wishlists_product_idx on public.wishlists (product_id);

alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.product_variants enable row level security;
alter table public.profiles enable row level security;
alter table public.customer_addresses enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.inventory_movements enable row level security;
alter table public.wishlists enable row level security;
alter table public.store_settings enable row level security;
alter table public.stripe_events enable row level security;
create policy stripe_events_no_client_access on public.stripe_events
for all to anon, authenticated using (false) with check (false);

grant select on public.categories, public.products, public.product_variants, public.store_settings to anon, authenticated;
grant select, insert, update, delete on public.categories, public.products, public.product_variants to authenticated;
revoke update on public.product_variants from authenticated;
grant update (sku, size_label, color_name, color_hex, price_cents, stock_on_hand, active)
on public.product_variants to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.customer_addresses, public.wishlists to authenticated;
grant select on public.orders, public.order_items to authenticated;
grant select, insert on public.inventory_movements to authenticated;
grant all on public.categories, public.products, public.product_variants, public.profiles,
  public.customer_addresses, public.orders, public.order_items, public.inventory_movements,
  public.wishlists, public.store_settings, public.stripe_events to service_role;
revoke all on public.stripe_events from anon, authenticated;
grant usage, select on sequence public.nm_order_number_seq to service_role;

create policy categories_public_read on public.categories
for select to anon, authenticated using (active or private.is_store_admin());
create policy categories_admin_insert on public.categories
for insert to authenticated with check (private.is_store_admin());
create policy categories_admin_update on public.categories
for update to authenticated using (private.is_store_admin()) with check (private.is_store_admin());
create policy categories_admin_delete on public.categories
for delete to authenticated using (private.is_store_admin());

create policy products_public_read on public.products
for select to anon, authenticated using (published or private.is_store_admin());
create policy products_admin_insert on public.products
for insert to authenticated with check (private.is_store_admin());
create policy products_admin_update on public.products
for update to authenticated using (private.is_store_admin()) with check (private.is_store_admin());
create policy products_admin_delete on public.products
for delete to authenticated using (private.is_store_admin());

create policy variants_public_read on public.product_variants
for select to anon, authenticated using (
  active and exists (
    select 1 from public.products p
    where p.id = product_variants.product_id and p.published
  ) or private.is_store_admin()
);
create policy variants_admin_insert on public.product_variants
for insert to authenticated with check (private.is_store_admin());
create policy variants_admin_update on public.product_variants
for update to authenticated using (private.is_store_admin()) with check (private.is_store_admin());
create policy variants_admin_delete on public.product_variants
for delete to authenticated using (private.is_store_admin());

create policy profiles_read_own_or_admin on public.profiles
for select to authenticated using (user_id = (select auth.uid()) or private.is_store_admin());
create policy profiles_insert_own_customer on public.profiles
for insert to authenticated with check (user_id = (select auth.uid()));
create policy profiles_update_own on public.profiles
for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy addresses_read_owner_or_admin on public.customer_addresses
for select to authenticated using (user_id = (select auth.uid()) or private.is_store_admin());
create policy addresses_insert_owner on public.customer_addresses
for insert to authenticated with check (user_id = (select auth.uid()));
create policy addresses_update_owner on public.customer_addresses
for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy addresses_delete_owner on public.customer_addresses
for delete to authenticated using (user_id = (select auth.uid()));

create policy orders_read_owner_or_admin on public.orders
for select to authenticated using (customer_id = (select auth.uid()) or private.is_store_admin());
create policy order_items_read_owner_or_admin on public.order_items
for select to authenticated using (
  exists (select 1 from public.orders o where o.id = order_items.order_id
    and (o.customer_id = (select auth.uid()) or private.is_store_admin()))
);

create policy inventory_read_admin on public.inventory_movements
for select to authenticated using (private.is_store_admin());
create policy inventory_insert_admin on public.inventory_movements
for insert to authenticated with check (private.is_store_admin());

create policy wishlist_read_owner on public.wishlists
for select to authenticated using (user_id = (select auth.uid()));
create policy wishlist_insert_owner on public.wishlists
for insert to authenticated with check (user_id = (select auth.uid()));
create policy wishlist_delete_owner on public.wishlists
for delete to authenticated using (user_id = (select auth.uid()));

create policy settings_public_read on public.store_settings
for select to anon, authenticated using (is_public or private.is_store_admin());
create policy settings_admin_insert on public.store_settings
for insert to authenticated with check (private.is_store_admin());
create policy settings_admin_update on public.store_settings
for update to authenticated using (private.is_store_admin()) with check (private.is_store_admin());
create policy settings_admin_delete on public.store_settings
for delete to authenticated using (private.is_store_admin());

insert into public.store_settings (setting_key, value, is_public) values
  ('shipping', '{"free_shipping_threshold_cents":39900,"standard_shipping_cents":1990}'::jsonb, true),
  ('store', '{"name":"NM Calçados","currency":"BRL","locale":"pt-BR"}'::jsonb, true)
on conflict (setting_key) do nothing;

create or replace function public.create_order_from_cart(
  p_customer_id uuid,
  p_customer_email text,
  p_shipping_address jsonb,
  p_items jsonb
)
returns table (id uuid, order_number text, subtotal_cents integer, shipping_cents integer, total_cents integer)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_line record;
  v_variant record;
  v_order_id uuid;
  v_order_number text;
  v_subtotal integer := 0;
  v_shipping integer;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 30 then
    raise exception 'Carrinho inválido';
  end if;
  if p_customer_email is null or length(trim(p_customer_email)) < 5
     or p_shipping_address is null or jsonb_typeof(p_shipping_address) <> 'object' then
    raise exception 'Dados de entrega inválidos';
  end if;

  for v_line in
    select x.variant_id, sum(x.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as x(variant_id uuid, quantity integer)
    group by x.variant_id order by x.variant_id
  loop
    if v_line.variant_id is null or v_line.quantity < 1 or v_line.quantity > 10 then
      raise exception 'Quantidade inválida';
    end if;
    select pv.id, pv.product_id, pv.sku, pv.size_label, pv.color_name,
      pv.price_cents, pv.stock_on_hand, pv.reserved_quantity, p.name, p.published
    into v_variant
    from public.product_variants pv
    join public.products p on p.id = pv.product_id
    where pv.id = v_line.variant_id and pv.active
    for update of pv;
    if not found or not v_variant.published then
      raise exception 'Produto indisponível';
    end if;
    if v_variant.stock_on_hand - v_variant.reserved_quantity < v_line.quantity then
      raise exception 'Estoque insuficiente para %', v_variant.size_label;
    end if;
    update public.product_variants
      set reserved_quantity = reserved_quantity + v_line.quantity
      where product_variants.id = v_line.variant_id;
    v_subtotal := v_subtotal + v_variant.price_cents * v_line.quantity;
  end loop;

  v_shipping := case when v_subtotal >= 39900 then 0 else 1990 end;
  insert into public.orders (customer_id, customer_email, shipping_address, subtotal_cents,
    shipping_cents, total_cents, reserved_until)
  values (p_customer_id, lower(trim(p_customer_email)), p_shipping_address,
    v_subtotal, v_shipping, v_subtotal + v_shipping, now() + interval '35 minutes')
  returning orders.id, orders.order_number into v_order_id, v_order_number;

  for v_line in
    select x.variant_id, sum(x.quantity)::integer as quantity
    from jsonb_to_recordset(p_items) as x(variant_id uuid, quantity integer)
    group by x.variant_id order by x.variant_id
  loop
    insert into public.order_items (order_id, variant_id, product_name_snapshot,
      sku_snapshot, size_snapshot, color_snapshot, quantity, unit_price_cents)
    select v_order_id, pv.id, p.name, pv.sku, pv.size_label, pv.color_name,
      v_line.quantity, pv.price_cents
    from public.product_variants pv join public.products p on p.id = pv.product_id
    where pv.id = v_line.variant_id;
    insert into public.inventory_movements (variant_id, order_id, reserved_delta, reason, note)
    values (v_line.variant_id, v_order_id, v_line.quantity, 'reserve', 'Reserva para checkout');
  end loop;

  return query select v_order_id, v_order_number, v_subtotal, v_shipping, v_subtotal + v_shipping;
end;
$$;

revoke all on function public.create_order_from_cart(uuid, text, jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.create_order_from_cart(uuid, text, jsonb, jsonb) to service_role;

create or replace function public.set_order_checkout_session(p_order_id uuid, p_session_id text)
returns void
language sql
security invoker
set search_path = ''
as $$
  update public.orders
  set stripe_session_id = p_session_id, updated_at = now()
  where id = p_order_id and status in ('awaiting_payment','payment_pending');
$$;

revoke all on function public.set_order_checkout_session(uuid, text) from public, anon, authenticated;
grant execute on function public.set_order_checkout_session(uuid, text) to service_role;

create or replace function public.process_checkout_event(
  p_event_id text,
  p_event_type text,
  p_session_id text,
  p_payment_status text,
  p_payment_intent_id text default null
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_order record;
  v_line record;
  v_reason text;
begin
  insert into public.stripe_events (event_id, event_type)
  values (p_event_id, p_event_type)
  on conflict (event_id) do nothing;
  if not found then return; end if;

  select id, status, payment_status into v_order
  from public.orders where stripe_session_id = p_session_id for update;
  if not found then raise exception 'Pedido não encontrado para a sessão Stripe'; end if;
  if v_order.status in ('paid','processing','shipped','delivered','cancelled','refunded') then return; end if;

  if p_payment_status = 'paid' then
    for v_line in
      select variant_id, sum(quantity)::integer as quantity
      from public.order_items where order_id = v_order.id and variant_id is not null
      group by variant_id order by variant_id
    loop
      update public.product_variants
      set stock_on_hand = stock_on_hand - v_line.quantity,
          reserved_quantity = reserved_quantity - v_line.quantity
      where id = v_line.variant_id and reserved_quantity >= v_line.quantity;
      if not found then raise exception 'Reserva de estoque inconsistente'; end if;
      insert into public.inventory_movements (variant_id, order_id, quantity_delta,
        reserved_delta, reason, note)
      values (v_line.variant_id, v_order.id, -v_line.quantity, -v_line.quantity, 'sale', 'Pedido pago via Stripe');
    end loop;
    update public.orders set status = 'paid', payment_status = 'paid',
      stripe_payment_intent_id = p_payment_intent_id, updated_at = now()
    where id = v_order.id;
  elsif p_payment_status in ('failed','expired') then
    for v_line in
      select variant_id, sum(quantity)::integer as quantity
      from public.order_items where order_id = v_order.id and variant_id is not null
      group by variant_id order by variant_id
    loop
      update public.product_variants
      set reserved_quantity = reserved_quantity - v_line.quantity
      where id = v_line.variant_id and reserved_quantity >= v_line.quantity;
      if not found then raise exception 'Reserva de estoque inconsistente'; end if;
      insert into public.inventory_movements (variant_id, order_id, reserved_delta,
        reason, note)
      values (v_line.variant_id, v_order.id, -v_line.quantity, 'release',
        'Reserva liberada após encerramento do checkout');
    end loop;
    update public.orders set status = 'cancelled',
      payment_status = case when p_payment_status = 'expired' then 'cancelled' else 'failed' end,
      stripe_payment_intent_id = p_payment_intent_id, updated_at = now()
    where id = v_order.id;
  elsif p_payment_status = 'pending' then
    update public.orders set status = 'payment_pending',
      stripe_payment_intent_id = p_payment_intent_id, updated_at = now()
    where id = v_order.id and status = 'awaiting_payment';
  else
    raise exception 'Status de pagamento não reconhecido';
  end if;
end;
$$;

revoke all on function public.process_checkout_event(text, text, text, text, text) from public, anon, authenticated;
grant execute on function public.process_checkout_event(text, text, text, text, text) to service_role;

insert into public.categories (slug, name, description, sort_order) values
  ('tenis', 'Tênis', 'Movimento leve para os dias que não param.', 1),
  ('casual', 'Casual', 'Silhuetas versáteis, materiais com presença.', 2),
  ('sandalias', 'Sandálias', 'Leveza para deixar o dia respirar.', 3)
on conflict (slug) do nothing;

insert into public.products (category_id, slug, name, description, material, published, featured, badge, sort_order, compare_at_cents)
select c.id, d.slug, d.name, d.description, d.material, true, d.featured, d.badge, d.sort_order, d.compare_at_cents
from (values
  ('nuvem-01','tenis','Nuvem 01','Leve no passo, presente no caminho. Cabedal em mesh respirável e sola macia para acompanhar seus dias.','Mesh respirável e borracha',true,'Mais vendido',1,48990),
  ('vertice-couro','casual','Vértice Couro','Linhas limpas, couro macio e um conforto que melhora a cada passo.','Couro macio e sola flexível',false,'Feito para durar',2,null),
  ('solara-slide','sandalias','Solara Slide','Um intervalo de sol no meio da rotina. Duas tiras leves, palmilha anatômica e sola flexível.','Material macio e sola anatômica',false,'Novo',3,null),
  ('lume-runner','tenis','Lume Runner','Feito para ganhar distância sem pesar a sua rotina.','Mesh técnico e borracha',false,'Edição limitada',4,null),
  ('brisa-slingback','sandalias','Brisa Slingback','Uma silhueta delicada com apoio firme e salto baixo para atravessar o dia.','Material sintético premium',false,'Escolha da equipe',5,null),
  ('linha-terra','casual','Linha Terra','Texturas naturais, paleta de terra e um desenho que não precisa chamar atenção.','Lona reciclada e borracha',false,'Materiais conscientes',6,null)
) as d(slug,category_slug,name,description,material,featured,badge,sort_order,compare_at_cents)
join public.categories c on c.slug = d.category_slug
on conflict (slug) do nothing;

insert into public.product_variants (product_id, sku, size_label, color_name, color_hex, price_cents, stock_on_hand)
select p.id, 'NM-N01-'||s.size, s.size::text, 'Areia / lima', '#d7d9a0', 42990, s.stock
from public.products p cross join (values (36,3),(37,8),(38,0),(39,5),(40,2)) s(size,stock)
where p.slug='nuvem-01' on conflict (sku) do nothing;
insert into public.product_variants (product_id, sku, size_label, color_name, color_hex, price_cents, stock_on_hand)
select p.id, 'NM-VT-'||s.size, s.size::text, 'Chocolate', '#886348', 55990, s.stock
from public.products p cross join (values (37,2),(38,4),(39,3),(40,0),(41,1)) s(size,stock)
where p.slug='vertice-couro' on conflict (sku) do nothing;
insert into public.product_variants (product_id, sku, size_label, color_name, color_hex, price_cents, stock_on_hand)
select p.id, 'NM-SO-'||s.size, s.size::text, 'Lima / café', '#cbd18d', 21990, s.stock
from public.products p cross join (values (35,4),(36,7),(37,6),(38,5),(39,0)) s(size,stock)
where p.slug='solara-slide' on conflict (sku) do nothing;
insert into public.product_variants (product_id, sku, size_label, color_name, color_hex, price_cents, stock_on_hand)
select p.id, 'NM-LR-'||s.size, s.size::text, 'Azul mineral', '#8fa5ac', 38990, s.stock
from public.products p cross join (values (36,1),(37,0),(38,0),(39,0),(40,0)) s(size,stock)
where p.slug='lume-runner' on conflict (sku) do nothing;
insert into public.product_variants (product_id, sku, size_label, color_name, color_hex, price_cents, stock_on_hand)
select p.id, 'NM-BR-'||s.size, s.size::text, 'Rosa queimado', '#bd877c', 34990, s.stock
from public.products p cross join (values (35,0),(36,2),(37,2),(38,1),(39,1)) s(size,stock)
where p.slug='brisa-slingback' on conflict (sku) do nothing;
insert into public.product_variants (product_id, sku, size_label, color_name, color_hex, price_cents, stock_on_hand)
select p.id, 'NM-TR-'||s.size, s.size::text, 'Oliva / cru', '#a1a78d', 47990, s.stock
from public.products p cross join (values (38,0),(39,0),(40,0),(41,0)) s(size,stock)
where p.slug='linha-terra' on conflict (sku) do nothing;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-images', 'product-images', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

create policy product_images_public_read on storage.objects
for select to anon, authenticated using (bucket_id = 'product-images');
create policy product_images_admin_insert on storage.objects
for insert to authenticated with check (bucket_id = 'product-images' and private.is_store_admin());
create policy product_images_admin_update on storage.objects
for update to authenticated using (bucket_id = 'product-images' and private.is_store_admin())
with check (bucket_id = 'product-images' and private.is_store_admin());
create policy product_images_admin_delete on storage.objects
for delete to authenticated using (bucket_id = 'product-images' and private.is_store_admin());

create or replace function public.log_store_inventory_change()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare
  v_delta integer;
  v_reason text;
begin
  v_delta := new.stock_on_hand - old.stock_on_hand;
  if v_delta <> 0 then
    v_reason := case when v_delta > 0 then 'restock' else 'correction' end;
    insert into public.inventory_movements (variant_id, actor_id, quantity_delta, reason, note)
    values (new.id, auth.uid(), v_delta, v_reason, 'Ajuste de estoque no painel da loja');
  end if;
  return new;
end;
$$;
create trigger log_store_inventory_change after update of stock_on_hand on public.product_variants
for each row execute function public.log_store_inventory_change();

