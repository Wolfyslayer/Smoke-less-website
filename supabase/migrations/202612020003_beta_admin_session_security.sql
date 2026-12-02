begin;

create table public.beta_admin_revoked_sessions (
  session_id uuid primary key references auth.sessions(id) on delete cascade,
  revoked_at timestamptz not null default now()
);
alter table public.beta_admin_revoked_sessions enable row level security;
revoke all on public.beta_admin_revoked_sessions from public, anon, authenticated;

-- A signed access JWT can outlive a revoked refresh session.
create or replace function public.is_beta_admin()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.beta_admins a
    join auth.sessions s on s.user_id = a.user_id
    where a.user_id = (select auth.uid())
      and s.id = case
        when (select auth.jwt() ->> 'session_id') ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
        then (select auth.jwt() ->> 'session_id')::uuid else null end
      and (s.not_after is null or s.not_after > now())
      and not exists (select 1 from public.beta_admin_revoked_sessions r where r.session_id = s.id)
  )
$$;

alter table public.beta_admin_push_devices add column session_id uuid
  references auth.sessions(id) on delete cascade;
create index beta_admin_push_devices_by_session on public.beta_admin_push_devices (session_id);

create or replace function public.register_beta_admin_push(installation uuid, token text)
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
  insert into public.beta_admin_push_devices (installation_id, user_id, expo_token, session_id)
    values (installation, auth.uid(), token, (auth.jwt() ->> 'session_id')::uuid)
    on conflict (installation_id) do update
      set expo_token = excluded.expo_token, session_id = excluded.session_id, registered_at = now()
      where beta_admin_push_devices.user_id = auth.uid();
  if not found then raise exception 'Installation belongs to another account' using errcode = '42501'; end if;
end;
$$;

create function public.list_beta_admin_push_devices()
returns table (installation_id uuid, registered_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select d.installation_id, d.registered_at
  from public.beta_admin_push_devices d
  where d.user_id = (select auth.uid()) and (select public.is_beta_admin())
  order by d.registered_at desc
$$;

create function public.revoke_beta_admin_device(installation uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  owner uuid := auth.uid();
  linked_session uuid;
begin
  if not public.is_beta_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select session_id into linked_session from public.beta_admin_push_devices
    where installation_id = installation and user_id = owner for update;
  if not found then return; end if;
  if linked_session = (auth.jwt() ->> 'session_id')::uuid then
    raise exception 'Use local sign-out for the current session' using errcode = 'PT409';
  end if;
  if linked_session is not null then
    insert into public.beta_admin_revoked_sessions(session_id) values (linked_session) on conflict do nothing;
    delete from public.beta_admin_push_devices where session_id = linked_session and user_id = owner;
  end if;
  delete from public.beta_admin_push_devices where installation_id = installation and user_id = owner;
end;
$$;

revoke all on function public.list_beta_admin_push_devices(), public.revoke_beta_admin_device(uuid) from public, anon, authenticated;
grant execute on function public.list_beta_admin_push_devices(), public.revoke_beta_admin_device(uuid) to authenticated;
commit;
