-- 0028 Security rules ask "who is calling?" once per query, not once per row.
-- A rule written as `using (public.is_admin())` makes Postgres call is_admin() for every row it looks at. The load test
-- found the panel's order counts spending most of their time there (3 600 bookings: 16 ms for one count), and it grows
-- with the shop. Written as `using ((select public.is_admin()))` the answer is worked out once and reused for every
-- row. Same rules, same answers: these functions take no arguments and do not change within a query.
-- New rules should use the (select ...) form too.

do $$
declare
  r record;
  q text;
  c text;
  done int := 0;
begin
  for r in
    select schemaname, tablename, policyname, qual, with_check from pg_policies where schemaname in ('public', 'storage')
  loop
    q := r.qual;
    c := r.with_check;
    q := regexp_replace(q, 'auth\.uid\(\)', '(select auth.uid())', 'g');
    q := regexp_replace(q, '(?<![\w.])(?:public\.)?(is_admin|is_manager|is_owner|current_admin_id|current_customer_id|current_customer_user_id)\(\)',
                        '(select public.\1())', 'g');
    c := regexp_replace(c, 'auth\.uid\(\)', '(select auth.uid())', 'g');
    c := regexp_replace(c, '(?<![\w.])(?:public\.)?(is_admin|is_manager|is_owner|current_admin_id|current_customer_id|current_customer_user_id)\(\)',
                        '(select public.\1())', 'g');
    if q is not distinct from r.qual and c is not distinct from r.with_check then continue; end if;
    begin
      if q is not null then
        execute format('alter policy %I on %I.%I using (%s)', r.policyname, r.schemaname, r.tablename, q);
      end if;
      if c is not null then
        execute format('alter policy %I on %I.%I with check (%s)', r.policyname, r.schemaname, r.tablename, c);
      end if;
      done := done + 1;
    exception when insufficient_privilege then
      raise notice 'left as it was (not ours to change): %.% %', r.schemaname, r.tablename, r.policyname;
    end;
  end loop;
  raise notice 'security rules rewritten: %', done;
end $$;
