begin;

create table public.beta_admin_push_devices (
  installation_id uuid primary key,
  user_id uuid not null references public.beta_admins(user_id) on delete cascade,
  expo_token text not null unique,
  registered_at timestamptz not null default now()
);

create table public.beta_admin_push_outbox (
  id bigint generated always as identity primary key,
  installation_id uuid not null references public.beta_admin_push_devices(installation_id) on delete cascade,
  report_id uuid references public.beta_reports(id) on delete cascade,
  kind text not null check (kind in ('report', 'application')),
  state text not null default 'send' check (state in ('send', 'receipt', 'done', 'failed')),
  attempts integer not null default 0,
  ticket text,
  sent_token text,
  next_attempt_at timestamptz not null default now(),
  lease uuid
);

create index beta_admin_push_due on public.beta_admin_push_outbox (state, next_attempt_at, id);
alter table public.beta_admin_push_devices enable row level security;
alter table public.beta_admin_push_outbox enable row level security;
revoke all on public.beta_admin_push_devices, public.beta_admin_push_outbox from public, anon, authenticated;

create function public.register_beta_admin_push(installation uuid, token text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_beta_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if installation is null or token is null or length(token) > 160
    or token !~ '^(ExpoPushToken|ExponentPushToken)\[[A-Za-z0-9_-]+\]$' then
    raise exception 'Invalid push installation' using errcode = '22023';
  end if;
  insert into public.beta_admin_push_devices (installation_id, user_id, expo_token)
    values (installation, auth.uid(), token)
    on conflict (installation_id) do update set expo_token = excluded.expo_token, registered_at = now()
    where beta_admin_push_devices.user_id = auth.uid();
  if not found then raise exception 'Installation belongs to another account' using errcode = '42501'; end if;
end;
$$;

create function public.unregister_beta_admin_push(installation uuid)
returns void language sql security definer set search_path = ''
as $$
  delete from public.beta_admin_push_devices
  where installation_id = installation and user_id = auth.uid()
$$;

create function public.enqueue_beta_admin_push()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_table_name = 'beta_reports' then
    insert into public.beta_admin_push_outbox (installation_id, report_id, kind)
      select installation_id, new.id, 'report' from public.beta_admin_push_devices;
  elsif new.status = 'pending' then
    insert into public.beta_admin_push_outbox (installation_id, kind)
      select installation_id, 'application' from public.beta_admin_push_devices;
  end if;
  return new;
end;
$$;

create trigger beta_report_push after insert on public.beta_reports
for each row execute function public.enqueue_beta_admin_push();
create trigger beta_application_push after insert on public.beta_applications
for each row execute function public.enqueue_beta_admin_push();

create function public.claim_beta_admin_push(limit_rows integer)
returns table (id bigint, lease uuid, token text, report_id uuid, kind text, state text, ticket text)
language sql security definer set search_path = ''
as $$
  with exhausted as (
    update public.beta_admin_push_outbox
    set state = 'failed', lease = null, ticket = null, sent_token = null
    where state in ('send', 'receipt') and attempts >= 6 and next_attempt_at <= now()
  ), due as (
    select q.id from public.beta_admin_push_outbox q
    where q.state in ('send', 'receipt') and q.attempts < 6 and q.next_attempt_at <= now()
    order by q.next_attempt_at, q.id
    limit least(greatest(coalesce(limit_rows, 0), 0), 20)
    for update skip locked
  ), claimed as (
    update public.beta_admin_push_outbox q
    set lease = gen_random_uuid(), attempts = q.attempts + 1, next_attempt_at = now() + interval '2 minutes'
    from due where q.id = due.id returning q.*
  )
  select q.id, q.lease, coalesce(q.sent_token, d.expo_token), q.report_id, q.kind, q.state, q.ticket
  from claimed q join public.beta_admin_push_devices d using (installation_id)
$$;

create function public.complete_beta_admin_push(
  job_id bigint, job_lease uuid, delivered_token text, outcome text, expo_ticket text
)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  job public.beta_admin_push_outbox;
begin
  select * into job from public.beta_admin_push_outbox where id = job_id and lease = job_lease for update;
  if not found then return; end if;
  case outcome
    when 'invalid_device' then
      delete from public.beta_admin_push_devices
      where installation_id = job.installation_id and expo_token = delivered_token;
      delete from public.beta_admin_push_outbox where id = job_id;
    when 'receipt' then
      if job.state <> 'send' or expo_ticket is null then raise exception 'Invalid receipt transition'; end if;
      update public.beta_admin_push_outbox set state = 'receipt', ticket = expo_ticket, sent_token = delivered_token, attempts = 0,
        lease = null, next_attempt_at = now() + interval '15 minutes' where id = job_id;
    when 'done', 'failed' then
      update public.beta_admin_push_outbox set state = outcome, lease = null, ticket = null, sent_token = null where id = job_id;
    when 'retry' then
      update public.beta_admin_push_outbox
      set state = case when job.attempts >= 6 then 'failed' else job.state end,
          ticket = case when job.attempts >= 6 then null else job.ticket end,
          sent_token = case when job.attempts >= 6 then null else job.sent_token end,
          lease = null,
          next_attempt_at = now() + (1 << least(job.attempts - 1, 5)) * interval '1 minute'
      where id = job_id;
    else raise exception 'Invalid push outcome';
  end case;
end;
$$;

revoke all on function public.register_beta_admin_push(uuid,text), public.unregister_beta_admin_push(uuid),
  public.enqueue_beta_admin_push(), public.claim_beta_admin_push(integer),
  public.complete_beta_admin_push(bigint,uuid,text,text,text) from public, anon, authenticated;
grant execute on function public.register_beta_admin_push(uuid,text), public.unregister_beta_admin_push(uuid) to authenticated;
grant execute on function public.claim_beta_admin_push(integer),
  public.complete_beta_admin_push(bigint,uuid,text,text,text) to service_role;
commit;
