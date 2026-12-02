select set_config('smoke.admin',gen_random_uuid()::text,true),
       set_config('smoke.current',gen_random_uuid()::text,true),
       set_config('smoke.remote',gen_random_uuid()::text,true),
       set_config('smoke.installation',gen_random_uuid()::text,true);
insert into auth.users(id,email) values
 (current_setting('smoke.admin')::uuid, 'phase10-smoke-' || current_setting('smoke.admin') || '@example.com');
insert into public.beta_admins(user_id) values (current_setting('smoke.admin')::uuid);
insert into auth.sessions(id,user_id,created_at,updated_at)
select id,current_setting('smoke.admin')::uuid,now(),now()
from (values (current_setting('smoke.current')::uuid),(current_setting('smoke.remote')::uuid)) f(id);
set local role authenticated;
select set_config('request.jwt.claim.sub',current_setting('smoke.admin'),true),
       set_config('request.jwt.claims',jsonb_build_object('sub',current_setting('smoke.admin'),'session_id',current_setting('smoke.remote'))::text,true);
do $$
begin
  if not public.is_beta_admin() then raise exception 'Live session denied'; end if;
end $$;
select public.register_beta_admin_push(current_setting('smoke.installation')::uuid,
  'ExpoPushToken[' || replace(current_setting('smoke.installation'),'-','') || ']');
select set_config('request.jwt.claims',jsonb_build_object('sub',current_setting('smoke.admin'),'session_id',current_setting('smoke.current'))::text,true);
select public.revoke_beta_admin_device(current_setting('smoke.installation')::uuid);
do $$
begin
  if not public.is_beta_admin() then raise exception 'Current session unexpectedly denied'; end if;
  if exists (select 1 from public.list_beta_admin_push_devices() where installation_id = current_setting('smoke.installation')::uuid) then
    raise exception 'Revoked push device remains active';
  end if;
end $$;
select set_config('request.jwt.claims',jsonb_build_object('sub',current_setting('smoke.admin'),'session_id',current_setting('smoke.remote'))::text,true);
do $$
begin
  if public.is_beta_admin() then raise exception 'Revoked session retained admin access'; end if;
end $$;
reset role;
