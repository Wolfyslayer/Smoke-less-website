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
  if (select public from storage.buckets where id = 'beta-report-screenshots') is distinct from false then
    raise exception 'Screenshot bucket is public or missing';
  end if;
end $$;

set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
insert into public.beta_reports(id, kind, title, description)
values ('10000000-0000-0000-0000-000000000001', 'bug', 'Example', 'Example description');
insert into storage.objects(bucket_id, name)
values ('beta-report-screenshots', '10000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000001.png');

do $$
begin
  if (select count(*) from public.beta_reports) <> 1
     or (select count(*) from storage.objects) <> 1 then
    raise exception 'Approved owner cannot read own report and screenshot';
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
     or exists (select message from public.beta_report_replies)
     or exists (select 1 from storage.objects) then
    raise exception 'Approved user accessed another user report, reply, or screenshot';
  end if;
  begin
    insert into storage.objects(bucket_id, name)
    values ('beta-report-screenshots', '10000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000002.png');
    raise exception 'Approved user attached to another user report';
  exception when insufficient_privilege then null;
  end;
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
     or (select count(message) from public.beta_report_replies) <> 1
     or (select count(*) from storage.objects) <> 1 then
    raise exception 'Admin cannot read report, reply, or screenshot';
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
     or exists (select message from public.beta_report_replies)
     or exists (select 1 from storage.objects) then
    raise exception 'Revoked user retains report access';
  end if;
  begin
    insert into public.beta_reports(kind, title, description) values ('feedback', 'Example', 'Example');
    raise exception 'Revoked user can create a report';
  exception when insufficient_privilege then null;
  end;
end $$;
