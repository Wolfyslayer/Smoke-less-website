begin;
insert into auth.users(id) values ('a1000000-0000-4000-8000-000000000001'),('a1000000-0000-4000-8000-000000000002');
insert into public.beta_applications(user_id,status) values
 ('a1000000-0000-4000-8000-000000000001','approved'),('a1000000-0000-4000-8000-000000000002','pending');

set local role authenticated;
select set_config('request.jwt.claim.sub','a1000000-0000-4000-8000-000000000002',true);
do $$
begin
  perform public.save_beta_consumer_push('b1000000-0000-4000-8000-000000000001','ExpoPushToken[pending]',repeat('a',40),'Europe/Stockholm');
  raise exception 'Pending tester could subscribe';
exception when insufficient_privilege then null;
end;
$$;
select set_config('request.jwt.claim.sub','a1000000-0000-4000-8000-000000000001',true);
select public.save_beta_consumer_push('b1000000-0000-4000-8000-000000000001','ExpoPushToken[original]',repeat('a',40),'Europe/Stockholm');
select public.save_beta_consumer_push('b1000000-0000-4000-8000-000000000001','ExpoPushToken[rotated]',repeat('a',40),'Europe/Stockholm',22::smallint,7::smallint);
select public.save_beta_consumer_push('b1000000-0000-4000-8000-000000000002','ExpoPushToken[incompatible]',repeat('b',40),'Europe/Stockholm');
reset role;

insert into public.beta_ota_updates(eas_group_id,source_commit,runtime,apk_build,version,notes,published_at,android_update_id) values
 ('c1000000-0000-4000-8000-000000000001',repeat('c',40),repeat('a',40),1,'1.0.0','Exact',now(),'d1000000-0000-4000-8000-000000000001'),
 ('c1000000-0000-4000-8000-000000000002',repeat('d',40),repeat('a',40),1,'1.0.0','Legacy',now(),null);
do $$
begin
  if has_table_privilege('authenticated','public.beta_consumer_push_devices','select')
     or has_table_privilege('anon','public.beta_consumer_push_outbox','select') then
    raise exception 'Device data exposed to clients';
  end if;
  if (select count(*) from public.beta_consumer_push_outbox) <> 1 or not exists (
    select 1 from public.beta_consumer_push_outbox o join public.beta_consumer_push_devices d using(user_id,installation_id)
    where d.expo_token='ExpoPushToken[rotated]' and d.quiet_start=22 and d.quiet_end=7
  ) then raise exception 'Expected exactly one compatible, current subscription'; end if;
end;
$$;

do $$
declare job record;
begin
  update public.beta_consumer_push_devices set quiet_start=0,quiet_end=0;
  if exists (select 1 from public.claim_beta_consumer_push()) then raise exception 'Quiet hours ignored'; end if;
  update public.beta_consumer_push_devices set quiet_start=null,quiet_end=null;
  select * into strict job from public.claim_beta_consumer_push();
  if exists (select 1 from public.claim_beta_consumer_push()) then raise exception 'Concurrent claim duplicated a job'; end if;
  perform public.finish_beta_consumer_push(job.update_id,job.tester,job.installation,job.claim_id,job.token,'receipt','expo-test-ticket');
  update public.beta_consumer_push_devices set expo_token='ExpoPushToken[replacement]' where installation_id=job.installation;
  update public.beta_consumer_push_outbox set next_attempt_at=now();
  select * into strict job from public.claim_beta_consumer_push();
  if job.token<>'ExpoPushToken[rotated]' then raise exception 'Receipt lost original token identity'; end if;
  perform public.finish_beta_consumer_push(job.update_id,job.tester,job.installation,job.claim_id,job.token,'invalid_device');
  if not exists (select 1 from public.beta_consumer_push_devices where expo_token='ExpoPushToken[replacement]') then
    raise exception 'An old receipt removed the replacement token';
  end if;
end $$;

set local role authenticated;
select set_config('request.jwt.claim.sub','a1000000-0000-4000-8000-000000000002',true);
select public.remove_beta_consumer_push('b1000000-0000-4000-8000-000000000001');
reset role;
do $$ begin
  if (select count(*) from public.beta_consumer_push_outbox) <> 1 then raise exception 'Another account removed the subscription'; end if;
end $$;

set local role authenticated;
select set_config('request.jwt.claim.sub','a1000000-0000-4000-8000-000000000001',true);
select public.remove_beta_consumer_push('b1000000-0000-4000-8000-000000000001');
reset role;
do $$ begin
  if exists (select 1 from public.beta_consumer_push_outbox) then raise exception 'Unsubscribe left queued alerts'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','a1000000-0000-4000-8000-000000000001',true);
select set_config('test.push.old_key',public.save_beta_consumer_push(
 'b1000000-0000-4000-8000-000000000001','ExpoPushToken[first]',repeat('a',40),'Europe/Stockholm')::text,true);
select set_config('test.push.new_key',public.save_beta_consumer_push(
 'b1000000-0000-4000-8000-000000000001','ExpoPushToken[latest]',repeat('a',40),'Europe/Stockholm')::text,true);
set local role anon;
select public.revoke_beta_consumer_push('b1000000-0000-4000-8000-000000000001',current_setting('test.push.old_key')::uuid);
reset role;
do $$ begin
  if not exists (select 1 from public.beta_consumer_push_devices where expo_token='ExpoPushToken[latest]') then
    raise exception 'An obsolete revocation key removed the new subscription';
  end if;
end $$;
set local role anon;
select public.revoke_beta_consumer_push('b1000000-0000-4000-8000-000000000001',current_setting('test.push.new_key')::uuid);
select public.revoke_beta_consumer_push('b1000000-0000-4000-8000-000000000001',current_setting('test.push.new_key')::uuid);
reset role;
do $$ begin
  if exists (select 1 from public.beta_consumer_push_devices where expo_token='ExpoPushToken[latest]') then
    raise exception 'The current revocation key left the subscription active';
  end if;
end $$;
rollback;
