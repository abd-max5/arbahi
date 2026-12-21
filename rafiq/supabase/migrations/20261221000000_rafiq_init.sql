-- رفيق السفر: جداول الخادم على Supabase
-- لا يصل لها إلا دالة الحافة (Edge Function) بالمفتاح السري؛ RLS مفعّل بدون سياسات
-- فلا يقرأها أحد بالمفتاح العام.

create table public.rafiq_trips (
  id text primary key,
  owner_key_hash text not null,          -- SHA-256 لمفتاح المسافر (لا نخزن المفتاح نفسه)
  family_key_hash text not null,         -- SHA-256 لمفتاح رابط الأهل
  name text not null,
  phones text[] not null default '{}',   -- أرقام الأهل: التنبيه التلقائي لا يُرسل إلا لها
  last jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.rafiq_status (
  id bigint generated always as identity primary key,
  trip_id text not null references public.rafiq_trips(id) on delete cascade,
  at timestamptz not null default now(),
  data jsonb not null
);
create index rafiq_status_trip_at on public.rafiq_status (trip_id, at desc);

create table public.rafiq_alerts (
  id bigint generated always as identity primary key,
  trip_id text not null references public.rafiq_trips(id) on delete cascade,
  at timestamptz not null default now(),
  reason text not null,
  message text not null
);
create index rafiq_alerts_trip_at on public.rafiq_alerts (trip_id, at desc);

create table public.rafiq_rate (
  key text primary key,
  window_start timestamptz not null,
  count integer not null
);

alter table public.rafiq_trips enable row level security;
alter table public.rafiq_status enable row level security;
alter table public.rafiq_alerts enable row level security;
alter table public.rafiq_rate enable row level security;

revoke all on public.rafiq_trips, public.rafiq_status, public.rafiq_alerts, public.rafiq_rate from anon, authenticated;

-- حدّ الطلبات: يرجع true إذا الطلب مسموح ضمن النافذة الزمنية
create function public.rafiq_hit(p_key text, p_max integer, p_window_seconds integer)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $$
declare
  c integer;
begin
  insert into public.rafiq_rate as r (key, window_start, count)
  values (p_key, now(), 1)
  on conflict (key) do update set
    count = case when r.window_start < now() - make_interval(secs => p_window_seconds) then 1 else r.count + 1 end,
    window_start = case when r.window_start < now() - make_interval(secs => p_window_seconds) then now() else r.window_start end
  returning r.count into c;
  return c <= p_max;
end;
$$;

revoke execute on function public.rafiq_hit(text, integer, integer) from public, anon, authenticated;
grant execute on function public.rafiq_hit(text, integer, integer) to service_role;

-- تنظيف دوري كل ساعة: الرحلات المتروكة 30 يوماً، سجل المواقع الأقدم من 3 أيام، وعدّادات الطلبات القديمة
create extension if not exists pg_cron;

select cron.schedule(
  'rafiq-cleanup',
  '17 * * * *',
  $$
    delete from public.rafiq_trips where updated_at < now() - interval '30 days';
    delete from public.rafiq_status where at < now() - interval '3 days';
    delete from public.rafiq_rate where window_start < now() - interval '1 day';
  $$
);
