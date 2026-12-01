begin;

alter table public.beta_reports add column revision integer not null default 0;

create table public.beta_report_events (
  id bigint generated always as identity primary key,
  report_id uuid not null references public.beta_reports(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  old_status text not null,
  new_status text not null,
  old_priority text not null,
  new_priority text not null,
  replied boolean not null,
  created_at timestamptz not null default now()
);
create index beta_report_events_by_report on public.beta_report_events (report_id, id desc);
alter table public.beta_report_events enable row level security;
revoke all on public.beta_report_events from public, anon, authenticated;
grant select on public.beta_report_events to authenticated;
create policy beta_report_events_admin_read on public.beta_report_events for select to authenticated
using ((select public.is_beta_admin()));

create function public.review_beta_report(
  target_report uuid, expected_revision integer, next_status text, next_priority text, reply_text text
)
returns integer
language plpgsql security definer
set search_path = ''
as $$
declare
  original public.beta_reports;
  actor uuid := auth.uid();
  reply_message text := pg_catalog.btrim(coalesce(reply_text, ''));
begin
  if actor is null or not public.is_beta_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if next_status is null or next_status not in ('open', 'in_progress', 'resolved', 'closed')
    or next_priority is null or next_priority not in ('low', 'normal', 'high', 'urgent')
    or pg_catalog.char_length(reply_message) > 5000 then
    raise exception 'Invalid report review' using errcode = '22023';
  end if;

  select * into original from public.beta_reports where id = target_report for update;
  if not found or original.revision is distinct from expected_revision then
    raise exception 'Report is missing or its revision changed' using errcode = 'PT409';
  end if;
  if original.status = next_status and original.priority = next_priority and reply_message = '' then
    return original.revision;
  end if;
  update public.beta_reports
    set status = next_status, priority = next_priority, revision = original.revision + 1
    where id = target_report;
  if reply_message <> '' then
    insert into public.beta_report_replies (report_id, author_id, message)
      values (target_report, actor, reply_message);
  end if;
  insert into public.beta_report_events
    (report_id, actor_id, old_status, new_status, old_priority, new_priority, replied)
    values (target_report, actor, original.status, next_status, original.priority, next_priority, reply_message <> '');
  return original.revision + 1;
end;
$$;
revoke all on function public.review_beta_report(uuid, integer, text, text, text) from public, anon, authenticated;
grant execute on function public.review_beta_report(uuid, integer, text, text, text) to authenticated;

commit;
