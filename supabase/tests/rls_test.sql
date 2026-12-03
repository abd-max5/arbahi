-- اختبارات الأمان وحد الباقة. تُشغَّل بعد الترحيل؛ أي فشل يوقف التنفيذ.
\set ON_ERROR_STOP on
grant select, insert, update, delete on all tables in schema public to authenticated, service_role;
grant usage on all sequences in schema public to authenticated, service_role;

insert into auth.users(id, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', '{"full_name":"أحمد"}'),
  ('22222222-2222-2222-2222-222222222222', '{}');

do $$ begin
  assert (select full_name from profiles where id='11111111-1111-1111-1111-111111111111') = 'أحمد', 'profile trigger';
end $$;

-- المستخدم الأول
set role authenticated;
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
insert into products(name, selling_price) values ('a', 10), ('b', 20), ('c', 30);

do $$ begin
  begin
    insert into products(name, selling_price) values ('d', 40);
    raise exception 'limit not enforced';
  exception when others then
    if sqlerrm <> 'FREE_PLAN_PRODUCT_LIMIT' then raise; end if;
  end;
end $$;

-- لا يستطيع ترقية نفسه
update profiles set plan = 'business', full_name = 'أحمد م' where id = auth.uid();
do $$ begin
  assert (select plan from profiles where id = auth.uid()) = 'free', 'plan self-upgrade blocked';
  assert (select full_name from profiles where id = auth.uid()) = 'أحمد م', 'normal update ok';
end $$;

-- لا يستطيع الكتابة في الاشتراكات
do $$ begin
  begin
    insert into subscriptions(user_id, plan, store, product_id, original_transaction_id, status)
      values (auth.uid(), 'business', 'manual', 'x', 'x', 'active');
    raise exception 'subscriptions writable';
  exception when insufficient_privilege then null;
  end;
end $$;

insert into expenses(category, amount) values ('marketing', 100);
insert into sales(product_name, quantity, unit_net_revenue, unit_cost, unit_customer_pays) values ('a', 2, 10, 5, 11.5);

-- المستخدم الثاني لا يرى بيانات الأول ولا يعدلها
set request.jwt.claim.sub = '22222222-2222-2222-2222-222222222222';
do $$ begin
  assert (select count(*) from products) = 0, 'products isolated';
  assert (select count(*) from expenses) = 0, 'expenses isolated';
  assert (select count(*) from sales) = 0, 'sales isolated';
  assert (select count(*) from profiles) = 1, 'profiles isolated';
end $$;
update products set selling_price = 1;  -- لا يؤثر على صفوف غيره
do $$ begin
  begin
    insert into products(user_id, name, selling_price) values ('11111111-1111-1111-1111-111111111111', 'x', 1);
    raise exception 'insert as other user allowed';
  exception when others then
    if sqlerrm = 'insert as other user allowed' then raise; end if;
  end;
end $$;

-- قيود المدخلات
do $$ begin
  begin
    insert into products(name, selling_price, discount_type, discount_value) values ('bad', 10, 'fixed', 10);
    raise exception 'discount constraint missing';
  exception when check_violation then null;
  end;
end $$;

-- الخادم يرقّي المستخدم → يتجاوز الحد
reset role;
set role service_role;
update profiles set plan = 'pro', plan_expires_at = now() + interval '30 days'
  where id = '11111111-1111-1111-1111-111111111111';
set role authenticated;
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
insert into products(name, selling_price) values ('d', 40);
do $$ begin
  assert (select count(*) from products) = 4, 'pro unlimited';
  assert (select selling_price from products where name='a') = 10, 'other user could not modify';
end $$;

-- انتهاء الاشتراك يعيد الحد
reset role;
update profiles set plan_expires_at = now() - interval '1 day' where id = '11111111-1111-1111-1111-111111111111';
do $$ begin
  assert effective_plan('11111111-1111-1111-1111-111111111111') = 'free', 'expiry';
end $$;

-- حذف الحساب يحذف كل البيانات
set role authenticated;
set request.jwt.claim.sub = '22222222-2222-2222-2222-222222222222';
reset role;
delete from auth.users where id = '11111111-1111-1111-1111-111111111111';
do $$ begin
  assert (select count(*) from products) = 0 and (select count(*) from expenses) = 0, 'cascade delete';
end $$;
select 'ALL RLS TESTS PASSED' as result;
