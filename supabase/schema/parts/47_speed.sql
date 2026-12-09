-- 47 Speed at scale (from the Supabase advisor audit, Dec 2026). No behaviour changes.
-- 1. Row-level policies that call auth.uid() directly re-run it for every row. Wrapped as (select auth.uid()),
--    Postgres runs it once per query. Same rule, much faster on big tables (messages, likes, credit_ledger).
-- 2. Every foreign key gets an index on its columns, so deletes (account erasure) and joins don't scan whole tables.

do $$
declare r record; v_using text; v_check text; v_sql text;
begin
  for r in select schemaname, tablename, policyname, qual, with_check from pg_policies
           where schemaname = 'public' and (qual ~ 'auth\.uid\(\)' or with_check ~ 'auth\.uid\(\)') loop
    v_using := r.qual; v_check := r.with_check;
    -- keep any already-wrapped call, wrap the rest
    v_using := replace(replace(replace(v_using, '( SELECT auth.uid() AS uid)', '@@UID@@'), 'auth.uid()', '( SELECT auth.uid() AS uid)'), '@@UID@@', '( SELECT auth.uid() AS uid)');
    v_check := replace(replace(replace(v_check, '( SELECT auth.uid() AS uid)', '@@UID@@'), 'auth.uid()', '( SELECT auth.uid() AS uid)'), '@@UID@@', '( SELECT auth.uid() AS uid)');
    v_sql := format('alter policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
    if v_using is not null then v_sql := v_sql || format(' using (%s)', v_using); end if;
    if v_check is not null then v_sql := v_sql || format(' with check (%s)', v_check); end if;
    if v_using is distinct from r.qual or v_check is distinct from r.with_check then execute v_sql; end if;
  end loop;
end $$;

do $$
declare r record; v_name text;
begin
  for r in
    select c.conrelid, n.nspname, t.relname, c.conkey,
           string_agg(a.attname, ', ' order by k.ord) as cols, string_agg(a.attname, '_' order by k.ord) as colnames
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    cross join lateral unnest(c.conkey) with ordinality as k(attnum, ord)
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.attnum
    where c.contype = 'f' and n.nspname in ('public', 'private')
      and not exists (                                   -- an index whose leading columns are the key already covers it
        select 1 from pg_index i
        where i.indrelid = c.conrelid
          and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] @> c.conkey
          and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] <@ c.conkey)
    group by c.oid, c.conrelid, n.nspname, t.relname, c.conkey
  loop
    v_name := left(format('%s_%s_fk_idx', r.relname, r.colnames), 63);
    execute format('create index if not exists %I on %I.%I (%s)', v_name, r.nspname, r.relname, r.cols);
  end loop;
end $$;

select private.lockdown();
