-- أرباحي | Arbahi — مخطط قاعدة البيانات (Supabase / PostgreSQL)
-- كل جدول محمي بـ Row Level Security: كل مستخدم يرى بياناته فقط.

-- ============ الملف الشخصي / المتجر ============
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  store_name  text not null default '',
  store_type  text,            -- إلكترونيات، أزياء، عطور ...
  store_size  text,            -- صغير / متوسط / كبير
  currency    text not null default 'SAR',
  plan        text not null default 'free' check (plan in ('free','pro','business')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- إنشاء ملف تلقائياً عند تسجيل مستخدم جديد
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id) values (new.id) on conflict do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users for each row execute function public.handle_new_user();

-- ============ المنتجات وتكاليفها (لكل طلب) ============
create table if not exists public.products (
  id                       uuid primary key default gen_random_uuid(),
  user_id                  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name                     text not null check (length(name) between 1 and 120),
  sku                      text,
  category                 text,
  selling_price            numeric(12,2) not null check (selling_price > 0),
  product_cost             numeric(12,2) not null default 0 check (product_cost >= 0),
  shipping_cost            numeric(12,2) not null default 0 check (shipping_cost >= 0),
  packaging_cost           numeric(12,2) not null default 0 check (packaging_cost >= 0),
  payment_gateway_percent  numeric(5,2)  not null default 0 check (payment_gateway_percent between 0 and 100),
  payment_gateway_fixed    numeric(12,2) not null default 0 check (payment_gateway_fixed >= 0),
  platform_percent         numeric(5,2)  not null default 0 check (platform_percent between 0 and 100),
  ad_cost_per_order        numeric(12,2) not null default 0 check (ad_cost_per_order >= 0),
  tax_percent              numeric(5,2)  not null default 0 check (tax_percent between 0 and 100),
  price_includes_tax       boolean       not null default false,
  discount                 numeric(12,2) not null default 0 check (discount >= 0),
  return_rate_percent      numeric(5,2)  not null default 0 check (return_rate_percent between 0 and 100),
  cost_per_return          numeric(12,2) not null default 0 check (cost_per_return >= 0),
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  constraint discount_le_price check (discount <= selling_price)
);
create index if not exists products_user_idx on public.products(user_id);

-- ============ المبيعات (لقطة الأرقام وقت البيع) ============
create table if not exists public.sales (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null default auth.uid() references auth.users(id) on delete cascade,
  product_id       uuid references public.products(id) on delete set null,
  product_name     text not null,
  quantity         integer not null check (quantity > 0),
  unit_price       numeric(12,2) not null,
  unit_tax         numeric(12,2) not null default 0,
  unit_total_cost  numeric(12,2) not null,
  unit_net_profit  numeric(12,2) not null,
  sold_at          timestamptz not null default now(),
  created_at       timestamptz not null default now()
);
create index if not exists sales_user_date_idx on public.sales(user_id, sold_at desc);

-- ============ المصروفات العامة (للمرحلة القادمة: تحليل المصروفات) ============
create table if not exists public.expenses (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  category    text not null check (category in
               ('marketing','shipping','storage','packaging','subscriptions',
                'salaries','operations','platform_fees')),
  amount      numeric(12,2) not null check (amount >= 0),
  note        text,
  spent_at    date not null default current_date,
  is_monthly  boolean not null default false,
  created_at  timestamptz not null default now()
);
create index if not exists expenses_user_date_idx on public.expenses(user_id, spent_at desc);

-- ============ updated_at تلقائي ============
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

drop trigger if exists products_touch on public.products;
create trigger products_touch before update on public.products
  for each row execute function public.touch_updated_at();
drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ============ حد الباقة المجانية: 3 منتجات ============
create or replace function public.enforce_product_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_plan text; v_count int;
begin
  select plan into v_plan from public.profiles where id = new.user_id;
  if coalesce(v_plan,'free') = 'free' then
    select count(*) into v_count from public.products where user_id = new.user_id;
    if v_count >= 3 then
      raise exception 'FREE_PLAN_LIMIT' using hint = 'الباقة المجانية تسمح بـ 3 منتجات';
    end if;
  end if;
  return new;
end $$;
-- مُعطّل في الـ MVP؛ فعّله عند إطلاق الاشتراكات:
-- create trigger products_limit before insert on public.products
--   for each row execute function public.enforce_product_limit();

-- ============ الأمان: Row Level Security ============
alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.sales    enable row level security;
alter table public.expenses enable row level security;

drop policy if exists "own profile" on public.profiles;
create policy "own profile" on public.profiles
  for all using (id = auth.uid()) with check (id = auth.uid());

-- المستخدم لا يغيّر باقته بنفسه (تتغير من الخادم بمفتاح service_role بعد الدفع)
create or replace function public.protect_plan()
returns trigger language plpgsql as $$
begin
  if coalesce(auth.jwt()->>'role','') <> 'service_role' then
    if tg_op = 'INSERT' then new.plan := 'free';
    elsif new.plan is distinct from old.plan then new.plan := old.plan;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists profiles_protect_plan on public.profiles;
create trigger profiles_protect_plan before insert or update on public.profiles
  for each row execute function public.protect_plan();

drop policy if exists "own products" on public.products;
create policy "own products" on public.products
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "own sales" on public.sales;
create policy "own sales" on public.sales
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "own expenses" on public.expenses;
create policy "own expenses" on public.expenses
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());
