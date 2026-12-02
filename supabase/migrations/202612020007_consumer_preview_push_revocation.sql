begin;
alter table public.beta_consumer_push_devices add column revoke_key_hash bytea unique;

alter function public.save_beta_consumer_push(uuid,text,text,text,smallint,smallint)
  rename to save_beta_consumer_push_device;
revoke all on function public.save_beta_consumer_push_device(uuid,text,text,text,smallint,smallint)
  from public,anon,authenticated;

create function public.save_beta_consumer_push(
  install uuid, push_token text, app_runtime text, zone text,
  start_hour smallint default null, end_hour smallint default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare revoke_key uuid := gen_random_uuid();
begin
  perform public.save_beta_consumer_push_device(install,push_token,app_runtime,zone,start_hour,end_hour);
  update public.beta_consumer_push_devices
  set revoke_key_hash=sha256(convert_to(revoke_key::text,'UTF8'))
  where user_id=auth.uid() and installation_id=install;
  return revoke_key;
end;
$$;
revoke all on function public.save_beta_consumer_push(uuid,text,text,text,smallint,smallint) from public,anon,authenticated;
grant execute on function public.save_beta_consumer_push(uuid,text,text,text,smallint,smallint) to authenticated;

-- The registration key authorizes only revocation. A repeated request is safe
-- after a lost response and returns the same result as an unknown key.
create function public.revoke_beta_consumer_push(install uuid, revoke_key uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.beta_consumer_push_devices
   where installation_id=install and revoke_key_hash=sha256(convert_to(revoke_key::text,'UTF8'));
$$;
revoke all on function public.revoke_beta_consumer_push(uuid,uuid) from public,anon,authenticated;
grant execute on function public.revoke_beta_consumer_push(uuid,uuid) to anon,authenticated;
commit;
