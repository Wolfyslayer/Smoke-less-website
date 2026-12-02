begin;

insert into public.beta_ota_updates
  (eas_group_id, source_commit, runtime, apk_build, version, notes, published_at, android_update_id)
values
  ('3268979f-bce3-493f-98bd-c01a001daeba', repeat('a',40), repeat('b',40), 5, '1.0.0', 'Older OTA', now(), null),
  ('a97b6f90-7421-403e-ad5b-ab716b78191a', repeat('c',40), repeat('b',40), 5, '1.0.0', 'Exact Android notes', now(), 'da12e56f-504f-403f-9905-c2497013aaad');

do $$
begin
  if has_table_privilege('anon', 'public.beta_ota_updates', 'select, insert')
     or has_table_privilege('authenticated', 'public.beta_ota_updates', 'select, insert')
     or not has_table_privilege('service_role', 'public.beta_ota_updates', 'insert') then
    raise exception 'Unexpected permissions on OTA publication records';
  end if;
  begin
    insert into public.beta_ota_updates
      (eas_group_id, source_commit, runtime, apk_build, version, notes, published_at, android_update_id)
    values
      ('61bb0a91-71c3-4f4f-ab15-a65527bdbaf1', repeat('d',40), repeat('b',40), 5, '1.0.0',
       'Duplicate update', now(), 'da12e56f-504f-403f-9905-c2497013aaad');
    raise exception 'An exact Android ID must identify a single release';
  exception when unique_violation then
    null;
  end;
end $$;

set local role anon;
do $$
begin
  if not exists (
    select 1 from public.beta_android_ota_changelog
    where android_update_id = 'da12e56f-504f-403f-9905-c2497013aaad' and notes = 'Exact Android notes'
  ) or (select count(*) from public.beta_android_ota_changelog) <> 1 then
    raise exception 'Exact lookup includes incorrect OTA entries';
  end if;
  if (select count(*) from public.beta_ota_changelog) <> 2 then
    raise exception 'The website must retain its older release notes';
  end if;
end $$;

rollback;
