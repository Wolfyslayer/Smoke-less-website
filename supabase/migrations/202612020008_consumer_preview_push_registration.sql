begin;
create function public.allocate_beta_consumer_push()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.beta_applications where user_id=auth.uid() and status='approved'
  ) then raise exception 'Approved beta account required' using errcode='42501'; end if;
  return jsonb_build_object('install',gen_random_uuid(),'key',gen_random_uuid());
end;
$$;
create function public.activate_beta_consumer_push(
  install uuid, device_key uuid, push_token text, app_runtime text, zone text,
  start_hour smallint default null,end_hour smallint default null
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if device_key is null then raise exception 'A device key is required' using errcode='22023'; end if;
  perform public.save_beta_consumer_push_device(install,push_token,app_runtime,zone,start_hour,end_hour);
  update public.beta_consumer_push_devices
  set revoke_key_hash=sha256(convert_to(device_key::text,'UTF8'))
  where user_id=auth.uid() and installation_id=install;
end;
$$;
revoke all on function public.allocate_beta_consumer_push(),
  public.activate_beta_consumer_push(uuid,uuid,text,text,text,smallint,smallint) from public,anon,authenticated;
grant execute on function public.allocate_beta_consumer_push(),
  public.activate_beta_consumer_push(uuid,uuid,text,text,text,smallint,smallint) to authenticated;
create function public.refresh_beta_consumer_push(
  install uuid, device_key uuid, zone text,start_hour smallint default null,end_hour smallint default null,
  push_token text default null,app_runtime text default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if zone is null or char_length(zone)>100 or not exists (
    select 1 from pg_catalog.pg_timezone_names where name=zone
  ) then raise exception 'Invalid time zone' using errcode='22023'; end if;
  update public.beta_consumer_push_devices d
  set time_zone=zone,quiet_start=start_hour,quiet_end=end_hour,renewed_at=now(),
      expo_token=coalesce(push_token,d.expo_token),runtime=coalesce(app_runtime,d.runtime)
  where d.installation_id=install and d.revoke_key_hash=sha256(convert_to(device_key::text,'UTF8'))
    and exists (select 1 from public.beta_applications a where a.user_id=d.user_id and a.status='approved');
  return found;
end;
$$;
revoke all on function public.refresh_beta_consumer_push(uuid,uuid,text,smallint,smallint,text,text) from public,anon,authenticated;
grant execute on function public.refresh_beta_consumer_push(uuid,uuid,text,smallint,smallint,text,text) to anon,authenticated;
commit;
