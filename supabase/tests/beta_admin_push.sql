reset role;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
do $$
begin
  begin
    perform public.register_beta_admin_push('10000000-0000-0000-0000-000000000010', 'ExpoPushToken[abc123]');
    raise exception 'Unprivileged device registered';
  exception when insufficient_privilege then null;
  end;
  if has_function_privilege(current_user, 'public.claim_beta_admin_push(integer)', 'EXECUTE') then
    raise exception 'Unprivileged caller can claim push work';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
select public.register_beta_admin_push('10000000-0000-0000-0000-000000000010', 'ExpoPushToken[abc123]');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);
insert into public.beta_reports (id, kind, title, description)
values ('10000000-0000-0000-0000-000000000020', 'feedback', 'Queued', 'Approved reporter');
select public.unregister_beta_admin_push('10000000-0000-0000-0000-000000000010');

reset role;
set role service_role;
do $$
declare
  job record;
begin
  select * into job from public.claim_beta_admin_push(10);
  if not found or job.token <> 'ExpoPushToken[abc123]' or
    job.report_id <> '10000000-0000-0000-0000-000000000020' or job.kind <> 'report' then
    raise exception 'Expected report notification was not queued';
  end if;
  if exists (select 1 from public.claim_beta_admin_push(10)) then
    raise exception 'Leased work was returned twice';
  end if;
  perform public.complete_beta_admin_push(job.id, job.lease, job.token, 'receipt', 'ticket-1');
end $$;

reset role;
update public.beta_admin_push_outbox set next_attempt_at = now() where state = 'receipt';
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
select public.register_beta_admin_push('10000000-0000-0000-0000-000000000010', 'ExpoPushToken[rotated]');
reset role;
set role service_role;
do $$
declare
  job record;
begin
  select * into job from public.claim_beta_admin_push(10);
  if not found or job.ticket <> 'ticket-1' or job.token <> 'ExpoPushToken[abc123]' then
    raise exception 'Receipt no longer refers to the original token';
  end if;
  perform public.complete_beta_admin_push(job.id, job.lease, job.token, 'invalid_device', null);
end $$;

reset role;
do $$
begin
  if not exists (select 1 from public.beta_admin_push_devices where expo_token = 'ExpoPushToken[rotated]') then
    raise exception 'Old push receipt deleted the replacement token';
  end if;
  if exists (select 1 from public.beta_admin_push_outbox) then
    raise exception 'Invalid device delivery retained';
  end if;
end $$;

set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
select public.unregister_beta_admin_push('10000000-0000-0000-0000-000000000010');
reset role;
do $$
begin
  if exists (select 1 from public.beta_admin_push_devices) then
    raise exception 'Unregistered installation retained';
  end if;
end $$;

-- Exercise the application trigger through the same authenticated insert as the website.
insert into auth.users(id) values ('00000000-0000-0000-0000-000000000005');
update public.beta_settings set mode = 'beta' where singleton;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
select public.register_beta_admin_push('10000000-0000-0000-0000-000000000010', 'ExpoPushToken[abc123]');
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000005', false);
insert into public.beta_applications(user_id) values ('00000000-0000-0000-0000-000000000005');
reset role;
set role service_role;
do $$
declare
  job record;
begin
  select * into job from public.claim_beta_admin_push(10);
  if not found or job.kind <> 'application' or job.report_id is not null or
     job.token <> 'ExpoPushToken[abc123]' then
    raise exception 'New application did not queue the expected admin notification';
  end if;
end $$;
reset role;
