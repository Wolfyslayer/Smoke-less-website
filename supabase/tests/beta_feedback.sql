-- Run against a disposable database with the existing beta migration and feedback migration.
insert into auth.users(id) values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002'),
  ('00000000-0000-0000-0000-000000000003'),
  ('00000000-0000-0000-0000-000000000004');
insert into public.beta_applications(user_id, status) values
  ('00000000-0000-0000-0000-000000000001', 'approved'),
  ('00000000-0000-0000-0000-000000000002', 'approved'),
  ('00000000-0000-0000-0000-000000000003', 'pending');
insert into public.beta_admins(user_id) values ('00000000-0000-0000-0000-000000000004');

do $$
begin
  if has_table_privilege('anon', 'public.beta_reports', 'select') then
    raise exception 'Anonymous users can read reports';
  end if;
end $$;

set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
insert into public.beta_reports(id, kind, title, description)
values ('10000000-0000-0000-0000-000000000001', 'bug', 'Example', 'Example description');

do $$
begin
  if (select count(*) from public.beta_reports) <> 1 then
    raise exception 'Approved owner cannot read own report';
  end if;
  begin
    insert into public.beta_reports(reporter_id, kind, title, description)
    values ('00000000-0000-0000-0000-000000000002', 'bug', 'Example', 'Example');
    raise exception 'Approved user impersonated another reporter';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.beta_reports set status = 'resolved';
    raise exception 'Reporter can mutate status';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
insert into public.beta_report_replies(report_id, author_id, message)
values ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000004', 'Reply');

set role authenticated;
do $$
begin
  if (select count(message) from public.beta_report_replies) <> 1 then
    raise exception 'Owner cannot read own reply';
  end if;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);
do $$
begin
  if exists (select 1 from public.beta_reports)
     or exists (select message from public.beta_report_replies) then
    raise exception 'Approved user accessed another user report or reply';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', false);
do $$
begin
  begin
    insert into public.beta_reports(kind, title, description) values ('bug', 'Example', 'Example');
    raise exception 'Pending user can create a report';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
do $$
begin
  if (select count(*) from public.beta_reports) <> 1
     or (select count(message) from public.beta_report_replies) <> 1 then
    raise exception 'Admin cannot read report or reply';
  end if;
end $$;

reset role;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
update public.beta_applications set status = 'revoked' where user_id = '00000000-0000-0000-0000-000000000001';
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
do $$
begin
  if exists (select 1 from public.beta_reports)
     or exists (select message from public.beta_report_replies) then
    raise exception 'Revoked user retains report access';
  end if;
  begin
    insert into public.beta_reports(kind, title, description) values ('feedback', 'Example', 'Example');
    raise exception 'Revoked user can create a report';
  exception when insufficient_privilege then null;
  end;
end $$;

-- The report author has been revoked by the preceding cases.
do $$
begin
  begin
    perform public.review_beta_report('10000000-0000-0000-0000-000000000001', 0, 'resolved', 'high', 'Unauthorized');
    raise exception 'Reporter reviewed a report';
  exception when insufficient_privilege then null;
  end;
  if exists (select 1 from public.beta_report_events) then
    raise exception 'Non-admin read report events';
  end if;
end $$;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
do $$
declare
  current_revision integer;
begin
  current_revision := public.review_beta_report('10000000-0000-0000-0000-000000000001', 0, 'resolved', 'high', 'Verified reply');
  if current_revision <> 1
    or not exists (select 1 from public.beta_reports where revision = 1 and status = 'resolved' and priority = 'high')
    or not exists (select 1 from public.beta_report_events where old_status = 'open' and new_status = 'resolved' and replied)
    or not exists (select message from public.beta_report_replies where message = 'Verified reply') then
    raise exception 'Review was not recorded atomically';
  end if;
  begin
    perform public.review_beta_report('10000000-0000-0000-0000-000000000001', 0, 'closed', 'urgent', 'Stale reply');
    raise exception 'Stale review was recorded';
  exception when sqlstate 'PT409' then null;
  end;
  if (select count(*) from public.beta_report_events) <> 1
    or exists (select message from public.beta_report_replies where message = 'Stale reply') then
    raise exception 'Stale review changed history';
  end if;
end $$;
