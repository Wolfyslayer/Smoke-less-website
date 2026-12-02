insert into auth.users(id) values ('00000000-0000-0000-0000-000000000006');
insert into public.beta_admins(user_id) values ('00000000-0000-0000-0000-000000000006');

set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
select public.register_beta_admin_push('10000000-0000-0000-0000-000000000040','ExpoPushToken[inbox_01]');
select public.set_beta_admin_push_preferences(false,true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
insert into public.beta_reports(id, kind, title, description)
values ('10000000-0000-0000-0000-000000000041','bug','Inbox fixture','Private fixture text');

do $$
begin
  if exists (select 1 from public.beta_admin_inbox)
     or exists (select 1 from public.beta_admin_audit_log) then
    raise exception 'Non-admin can view administrative records';
  end if;
  begin
    perform public.set_beta_admin_push_preferences(true,true);
    raise exception 'Non-admin changed push preferences';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
do $$
declare
  notification bigint;
begin
  select id into strict notification from public.beta_admin_inbox
    where report_id = '10000000-0000-0000-0000-000000000041';
  perform public.mark_beta_admin_inbox_read(notification);
  perform public.review_beta_report('10000000-0000-0000-0000-000000000041',0,'resolved','high','Private reply');
  if not exists (select 1 from public.beta_admin_inbox where id = notification and read_at is not null) then
    raise exception 'Admin could not mark inbox item read';
  end if;
  if not exists (select 1 from public.beta_admin_audit_log
    where action = 'report_review' and summary = '{"status":"resolved","priority":"high","replied":true}') then
    raise exception 'Expected sanitized report audit missing';
  end if;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
do $$
begin
  if not exists (select 1 from public.beta_admin_inbox
    where report_id = '10000000-0000-0000-0000-000000000041' and read_at is null) then
    raise exception 'Marking an inbox item read affected another admin';
  end if;
end $$;

reset role;
do $$
begin
  if exists (select 1 from public.beta_admin_push_outbox where report_id = '10000000-0000-0000-0000-000000000041') then
    raise exception 'Disabled category still enqueued push';
  end if;
end $$;
