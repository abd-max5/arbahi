-- =====================================================================
-- أرباحي – Arbahi : مخطط قاعدة البيانات (Supabase / PostgreSQL)
-- المبادئ:
--   * كل جدول مملوك لمستخدم ومحمي بـ Row Level Security.
--   * الباقة (plan) لا يكتبها العميل أبداً؛ تُكتب فقط من دالة الخادم
--     التي تتحقق من إيصال App Store / Google Play (service_role).
--   * حد المنتجات للباقة المجانية مفروض داخل قاعدة البيانات.
--   * المبالغ numeric(12,2) والنسب numeric(7,6) لتجنب أخطاء الفاصلة العائمة.
-- =====================================================================

create extension if not exists "pgcrypto";

-- ---------- الأنواع ----------
create type public.plan_tier as enum ('free', 'pro', 'business');
create type public.store_type as enum ('fashion','electronics','beauty','food','home','digital','other');
create type public.store_size as enum ('starter','growing','established');
create type public.discount_type as enum ('none','percent','fixed');
create type public.expense_category as enum (
  'marketing','shipping','storage','packaging',
  'subscriptions','salaries','operations','platformFees'
);

-- ---------- الملف الشخصي ----------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '' check (char_length(full_name) <= 120),
  store_name text not null default '' check (char_length(store_name) <= 120),
  store_type public.store_type not null default 'other',
  store_size public.store_size not null default 'starter',
  onboarded boolean not null default false,
  vat_registered boolean not null default true,
  default_gateway_percent numeric(7,6) not null default 0.0275 check (default_gateway_percent between 0 and 0.999999),
  default_gateway_fixed numeric(12,2) not null default 1 check (default_gateway_fixed >= 0),
  default_platform_percent numeric(7,6) not null default 0 check (default_platform_percent between 0 and 0.999999),
  default_shipping numeric(12,2) not null default 0 check (default_shipping >= 0),
  default_packaging numeric(12,2) not null default 0 check (default_packaging >= 0),
  -- تُكتب من الخادم فقط (انظر سياسات الأعمدة أدناه)
  plan public.plan_tier not null default 'free',
  plan_expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- المنتجات ----------
create table public.products (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 160),
  sku text not null default '' check (char_length(sku) <= 64),
  category text not null default '' check (char_length(category) <= 80),
  notes text not null default '' check (char_length(notes) <= 2000),
  selling_price numeric(12,2) not null check (selling_price > 0),
  product_cost numeric(12,2) not null default 0 check (product_cost >= 0),
  shipping_cost numeric(12,2) not null default 0 check (shipping_cost >= 0),
  packaging_cost numeric(12,2) not null default 0 check (packaging_cost >= 0),
  gateway_percent numeric(7,6) not null default 0 check (gateway_percent between 0 and 0.999999),
  gateway_fixed numeric(12,2) not null default 0 check (gateway_fixed >= 0),
  platform_percent numeric(7,6) not null default 0 check (platform_percent between 0 and 0.999999),
  ad_cost numeric(12,2) not null default 0 check (ad_cost >= 0),
  vat_rate numeric(7,6) not null default 0.15 check (vat_rate between 0 and 0.999999),
  price_includes_vat boolean not null default true,
  discount_type public.discount_type not null default 'none',
  discount_value numeric(12,6) not null default 0 check (discount_value >= 0),
  return_rate numeric(7,6) not null default 0 check (return_rate between 0 and 0.999999),
  cost_per_return numeric(12,2) not null default 0 check (cost_per_return >= 0),
  target_margin numeric(7,6) not null default 0.20 check (target_margin between 0 and 0.999999),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint discount_valid check (
    discount_type = 'none'
    or (discount_type = 'percent' and discount_value < 1)
    or (discount_type = 'fixed' and discount_value < selling_price)
  )
);
create index products_user_idx on public.products(user_id, updated_at desc);

-- ---------- المبيعات (لقطة مالية وقت البيع) ----------
create table public.sales (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null default '',
  sold_at date not null default current_date,
  quantity integer not null check (quantity between 1 and 100000),
  unit_net_revenue numeric(14,4) not null,
  unit_cost numeric(14,4) not null check (unit_cost >= 0),
  unit_customer_pays numeric(14,4) not null check (unit_customer_pays >= 0),
  created_at timestamptz not null default now()
);
create index sales_user_date_idx on public.sales(user_id, sold_at desc);

-- ---------- المصروفات ----------
create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  category public.expense_category not null,
  amount numeric(12,2) not null check (amount > 0),
  spent_at date not null default current_date,
  note text not null default '' check (char_length(note) <= 500),
  created_at timestamptz not null default now()
);
create index expenses_user_date_idx on public.expenses(user_id, spent_at desc);

-- ---------- الاشتراكات (سجل الإيصالات الموثّقة) ----------
create table public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  plan public.plan_tier not null,
  store text not null check (store in ('app_store','play_store','manual')),
  product_id text not null,
  original_transaction_id text not null,
  status text not null check (status in ('active','grace','expired','revoked')),
  expires_at timestamptz,
  raw jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (store, original_transaction_id)
);
create index subscriptions_user_idx on public.subscriptions(user_id);

-- ---------- سجل استخدام المساعد الذكي (لحدود الاستخدام) ----------
create table public.assistant_usage (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  input_tokens integer not null default 0,
  output_tokens integer not null default 0
);
create index assistant_usage_user_idx on public.assistant_usage(user_id, created_at desc);

-- =====================================================================
-- الدوال والمشغلات
-- =====================================================================

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();
create trigger products_touch before update on public.products
  for each row execute function public.touch_updated_at();
create trigger subscriptions_touch before update on public.subscriptions
  for each row execute function public.touch_updated_at();

-- إنشاء ملف شخصي تلقائياً عند التسجيل
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', ''))
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- الباقة الفعالة (تعود للمجانية بعد الانتهاء)
create or replace function public.effective_plan(uid uuid)
returns public.plan_tier language sql stable security definer set search_path = public as $$
  select case
    when p.plan = 'free' then 'free'::public.plan_tier
    when p.plan_expires_at is not null and p.plan_expires_at < now() then 'free'::public.plan_tier
    else p.plan
  end
  from public.profiles p where p.id = uid
$$;

-- فرض حد 3 منتجات للباقة المجانية من جهة الخادم
create or replace function public.enforce_product_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  cnt integer;
begin
  if coalesce(public.effective_plan(new.user_id), 'free') = 'free' then
    -- قفل على مستوى المستخدم لمنع تجاوز الحد بطلبات متزامنة
    perform pg_advisory_xact_lock(hashtext(new.user_id::text));
    select count(*) into cnt from public.products where user_id = new.user_id;
    if cnt >= 3 then
      raise exception 'FREE_PLAN_PRODUCT_LIMIT' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;

create trigger products_limit before insert on public.products
  for each row execute function public.enforce_product_limit();

-- منع العميل من تعديل الباقة أو تاريخ انتهائها بنفسه
create or replace function public.protect_plan_columns()
returns trigger language plpgsql as $$
begin
  -- service_role (دوال الخادم) و postgres (الترحيلات/لوحة التحكم) فقط
  if current_user not in ('service_role', 'postgres', 'supabase_admin') then
    new.plan := old.plan;
    new.plan_expires_at := old.plan_expires_at;
  end if;
  return new;
end $$;

create trigger profiles_protect_plan before update on public.profiles
  for each row execute function public.protect_plan_columns();

-- منع تغيير مالك السجل
create or replace function public.protect_owner()
returns trigger language plpgsql as $$
begin
  if new.user_id <> old.user_id then
    raise exception 'OWNER_IMMUTABLE';
  end if;
  return new;
end $$;

create trigger products_owner before update on public.products
  for each row execute function public.protect_owner();
create trigger sales_owner before update on public.sales
  for each row execute function public.protect_owner();
create trigger expenses_owner before update on public.expenses
  for each row execute function public.protect_owner();

-- حذف الحساب بالكامل (مطلوب من Apple وGoogle)
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then
    raise exception 'NOT_AUTHENTICATED';
  end if;
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- =====================================================================
-- Row Level Security
-- =====================================================================
alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.sales enable row level security;
alter table public.expenses enable row level security;
alter table public.subscriptions enable row level security;
alter table public.assistant_usage enable row level security;

create policy "own profile read" on public.profiles
  for select to authenticated using (id = auth.uid());
create policy "own profile update" on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy "own products" on public.products
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own sales" on public.sales
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "own expenses" on public.expenses
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- الاشتراكات وسجل المساعد: قراءة فقط للمالك، والكتابة عبر service_role
create policy "own subscriptions read" on public.subscriptions
  for select to authenticated using (user_id = auth.uid());
create policy "own assistant usage read" on public.assistant_usage
  for select to authenticated using (user_id = auth.uid());

revoke insert, update, delete on public.subscriptions from anon, authenticated;
revoke insert, update, delete on public.assistant_usage from anon, authenticated;
revoke all on public.profiles from anon;
revoke all on public.products, public.sales, public.expenses from anon;

-- المزامنة اللحظية بين الأجهزة
alter publication supabase_realtime add table public.products, public.sales, public.expenses, public.profiles;
