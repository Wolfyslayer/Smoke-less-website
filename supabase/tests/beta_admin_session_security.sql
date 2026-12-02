insert into auth.sessions (id,user_id) values
  ('20000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004'),
  ('20000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000006');

set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000002"}',false);
do $$
begin
  if public.is_beta_admin() then raise exception 'Mismatched session granted admin'; end if;
end $$;

select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000001"}',false);
do $$
begin
  if not public.is_beta_admin() then raise exception 'Current admin session denied'; end if;
end $$;
select public.register_beta_admin_push('10000000-0000-0000-0000-000000000050','ExpoPushToken[session_test]');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000002"}',false);
do $$
begin
  if exists (select 1 from public.list_beta_admin_push_devices() where installation_id = '10000000-0000-0000-0000-000000000050') then
    raise exception 'Admin can list devices of another account';
  end if;
end $$;

reset role;
delete from auth.sessions where id = '20000000-0000-0000-0000-000000000001';
do $$
begin
  if exists (select 1 from public.beta_admin_push_devices where installation_id = '10000000-0000-0000-0000-000000000050') then
    raise exception 'Revoked session still has a push registration';
  end if;
end $$;
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000001"}',false);
do $$
begin
  if public.is_beta_admin() then raise exception 'Revoked session retained admin'; end if;
  begin
    perform public.register_beta_admin_push('10000000-0000-0000-0000-000000000050','ExpoPushToken[session_test]');
    raise exception 'Revoked session registered push';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

insert into auth.sessions (id,user_id) values
  ('20000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000004'),
  ('20000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000004');
set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000003"}',false);
select public.register_beta_admin_push('10000000-0000-0000-0000-000000000051','ExpoPushToken[session_test_2]');
select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000004"}',false);
select public.revoke_beta_admin_device('10000000-0000-0000-0000-000000000051');
do $$
begin
  if not public.is_beta_admin() then raise exception 'Current device was locked'; end if;
end $$;
select set_config('request.jwt.claims','{"session_id":"20000000-0000-0000-0000-000000000003"}',false);
do $$
begin
  if public.is_beta_admin() then raise exception 'Remotely revoked session retained admin access'; end if;
end $$;
reset role;
