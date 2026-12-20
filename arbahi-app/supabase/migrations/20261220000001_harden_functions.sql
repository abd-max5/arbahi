-- تقوية الدوال حسب تنبيهات Supabase Security Advisor:
-- تثبيت search_path، ومنع استدعاء دوال SECURITY DEFINER مباشرة عبر الـ API.
alter function public.touch_updated_at() set search_path = public;
alter function public.protect_plan() set search_path = public;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.enforce_product_limit() from public, anon, authenticated;
