begin;

create table public.beta_consumer_push_devices (
  user_id uuid not null references auth.users(id) on delete cascade,
  installation_id uuid not null,
  expo_token text not null unique check (expo_token ~ '^(ExponentPushToken|ExpoPushToken)\[[A-Za-z0-9_-]{1,180}\]$'),
  runtime text not null check (runtime ~ '^[0-9a-f]{40,64}$'),
  time_zone text not null,
  quiet_start smallint check (quiet_start between 0 and 23),
  quiet_end smallint check (quiet_end between 0 and 23),
  renewed_at timestamptz not null default now(),
  primary key (user_id, installation_id),
  check ((quiet_start is null) = (quiet_end is null))
);
create index beta_consumer_push_runtime on public.beta_consumer_push_devices(runtime);

create table public.beta_consumer_push_outbox (
  android_update_id uuid not null references public.beta_ota_updates(android_update_id) on delete cascade,
  user_id uuid not null,
  installation_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (android_update_id, user_id, installation_id),
  foreign key (user_id, installation_id)
    references public.beta_consumer_push_devices(user_id, installation_id) on delete cascade
);

alter table public.beta_consumer_push_devices enable row level security;
alter table public.beta_consumer_push_outbox enable row level security;
revoke all on public.beta_consumer_push_devices, public.beta_consumer_push_outbox from public, anon, authenticated;
grant select on public.beta_consumer_push_devices, public.beta_consumer_push_outbox to service_role;

create function public.save_beta_consumer_push(
  install uuid, push_token text, app_runtime text, zone text,
  start_hour smallint default null, end_hour smallint default null
) returns void language plpgsql security definer set search_path = '' as $$
declare tester uuid := auth.uid();
begin
  if tester is null or not exists (
    select 1 from public.beta_applications where user_id = tester and status = 'approved'
  ) then raise exception 'Approved beta account required' using errcode = '42501'; end if;
  if zone is null or char_length(zone) > 100 or not exists (
    select 1 from pg_catalog.pg_timezone_names where name = zone
  ) then raise exception 'Invalid time zone' using errcode = '22023'; end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(tester::text, 0));
  if not exists (
    select 1 from public.beta_consumer_push_devices where user_id = tester and installation_id = install
  ) and (select count(*) from public.beta_consumer_push_devices where user_id = tester) >= 10 then
    raise exception 'Too many registered devices' using errcode = '22023';
  end if;
  insert into public.beta_consumer_push_devices
    (user_id, installation_id, expo_token, runtime, time_zone, quiet_start, quiet_end)
  values (tester, install, push_token, app_runtime, zone, start_hour, end_hour)
  on conflict (user_id, installation_id) do update set
    expo_token = excluded.expo_token, runtime = excluded.runtime, time_zone = excluded.time_zone,
    quiet_start = excluded.quiet_start, quiet_end = excluded.quiet_end, renewed_at = now();
end;
$$;

create function public.remove_beta_consumer_push(install uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.beta_consumer_push_devices where user_id = auth.uid() and installation_id = install;
$$;

revoke all on function public.save_beta_consumer_push(uuid,text,text,text,smallint,smallint),
  public.remove_beta_consumer_push(uuid) from public, anon, authenticated;
grant execute on function public.save_beta_consumer_push(uuid,text,text,text,smallint,smallint),
  public.remove_beta_consumer_push(uuid) to authenticated;

create function public.queue_beta_consumer_push()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.android_update_id is not null then
    insert into public.beta_consumer_push_outbox (android_update_id,user_id,installation_id)
    select new.android_update_id,d.user_id,d.installation_id
    from public.beta_consumer_push_devices d
    join public.beta_applications a on a.user_id = d.user_id and a.status = 'approved'
    where d.runtime = new.runtime and d.renewed_at >= now() - interval '30 days'
    on conflict do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.queue_beta_consumer_push() from public, anon, authenticated;
create trigger queue_beta_consumer_push after insert on public.beta_ota_updates
for each row execute function public.queue_beta_consumer_push();

commit;
