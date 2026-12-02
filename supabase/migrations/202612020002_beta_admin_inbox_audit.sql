begin;

create table public.beta_admin_inbox (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.beta_admins(user_id) on delete cascade,
  kind text not null check (kind in ('report', 'application')),
  report_id uuid references public.beta_reports(id) on delete cascade,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index beta_admin_inbox_recent on public.beta_admin_inbox (user_id, id desc);

create table public.beta_admin_notification_preferences (
  user_id uuid primary key references public.beta_admins(user_id) on delete cascade,
  report_push boolean not null default true,
  application_push boolean not null default true
);

create table public.beta_admin_audit_log (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  target_id uuid,
  summary jsonb not null default '{}',
  created_at timestamptz not null default now()
);

alter table public.beta_admin_inbox enable row level security;
alter table public.beta_admin_notification_preferences enable row level security;
alter table public.beta_admin_audit_log enable row level security;
revoke all on public.beta_admin_inbox, public.beta_admin_notification_preferences,
  public.beta_admin_audit_log from public, anon, authenticated;
grant select on public.beta_admin_inbox, public.beta_admin_notification_preferences,
  public.beta_admin_audit_log to authenticated;

create policy beta_admin_inbox_own on public.beta_admin_inbox for select to authenticated
using (user_id = (select auth.uid()) and (select public.is_beta_admin()));
create policy beta_admin_preferences_own on public.beta_admin_notification_preferences for select to authenticated
using (user_id = (select auth.uid()) and (select public.is_beta_admin()));
create policy beta_admin_audit_read on public.beta_admin_audit_log for select to authenticated
using ((select public.is_beta_admin()));

create function public.mark_beta_admin_inbox_read(notification bigint, read_through bigint default null)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_beta_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  update public.beta_admin_inbox set read_at = now()
  where user_id = auth.uid() and read_at is null
    and (id = notification or id <= read_through);
end;
$$;

create function public.set_beta_admin_push_preferences(reports boolean, applications boolean)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_beta_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if reports is null or applications is null then raise exception 'Invalid preferences' using errcode = '22023'; end if;
  insert into public.beta_admin_notification_preferences (user_id, report_push, application_push)
  values (auth.uid(), reports, applications)
  on conflict (user_id) do update set report_push = excluded.report_push, application_push = excluded.application_push;
  delete from public.beta_admin_push_outbox q using public.beta_admin_push_devices d
  where q.installation_id = d.installation_id and d.user_id = auth.uid()
    and q.state = 'send' and q.lease is null
    and ((q.kind = 'report' and not reports) or (q.kind = 'application' and not applications));
end;
$$;

create or replace function public.enqueue_beta_admin_push()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  event_kind text;
  report uuid;
begin
  if tg_table_name = 'beta_reports' then
    event_kind := 'report';
    report := new.id;
  elsif new.status = 'pending' then
    event_kind := 'application';
  else
    return new;
  end if;
  insert into public.beta_admin_inbox (user_id, kind, report_id)
    select a.user_id, event_kind, report from public.beta_admins a;
  insert into public.beta_admin_push_outbox (installation_id, report_id, kind)
    select d.installation_id, report, event_kind from public.beta_admin_push_devices d
    left join public.beta_admin_notification_preferences p on p.user_id = d.user_id
    where case when event_kind = 'report' then coalesce(p.report_push, true) else coalesce(p.application_push, true) end;
  return new;
end;
$$;

create function public.capture_beta_admin_audit()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_table_name = 'beta_applications' then
    if new.status is distinct from old.status then
      insert into public.beta_admin_audit_log (actor_id, action, target_id, summary)
      values (auth.uid(), 'application_review', new.user_id, jsonb_build_object('status', new.status));
    end if;
  elsif tg_table_name = 'beta_report_events' then
    insert into public.beta_admin_audit_log (actor_id, action, target_id, summary)
    values (new.actor_id, 'report_review', new.report_id,
      jsonb_build_object('status', new.new_status, 'priority', new.new_priority, 'replied', new.replied));
  elsif tg_table_name = 'beta_settings' then
    if new.mode is distinct from old.mode then
      insert into public.beta_admin_audit_log (actor_id, action, summary)
      values (auth.uid(), 'website_mode', jsonb_build_object('mode', new.mode));
    end if;
    if new.active_artifact_id is distinct from old.active_artifact_id then
      insert into public.beta_admin_audit_log (actor_id, action, target_id)
      values (auth.uid(), 'candidate_activation', new.active_artifact_id);
    end if;
  elsif tg_table_name = 'beta_artifacts' then
    if new.status is distinct from old.status or new.release_notes is distinct from old.release_notes then
      insert into public.beta_admin_audit_log (actor_id, action, target_id, summary)
      values (auth.uid(), 'candidate_edit', new.id, jsonb_build_object('status', new.status));
    end if;
  end if;
  return new;
end;
$$;

create trigger beta_audit_application after update on public.beta_applications
for each row execute function public.capture_beta_admin_audit();
create trigger beta_audit_report after insert on public.beta_report_events
for each row execute function public.capture_beta_admin_audit();
create trigger beta_audit_mode after update on public.beta_settings
for each row execute function public.capture_beta_admin_audit();
create trigger beta_audit_artifact after update on public.beta_artifacts
for each row execute function public.capture_beta_admin_audit();

revoke all on function public.mark_beta_admin_inbox_read(bigint,bigint),
  public.set_beta_admin_push_preferences(boolean,boolean), public.capture_beta_admin_audit() from public, anon, authenticated;
grant execute on function public.mark_beta_admin_inbox_read(bigint,bigint),
  public.set_beta_admin_push_preferences(boolean,boolean) to authenticated;
commit;
