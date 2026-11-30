begin;

alter table public.beta_artifacts add column storage_provider text
  not null default 'supabase' check (storage_provider in ('supabase', 'r2'));

create function public.activate_smoke_less_beta_r2(
  object_path text, app_version text, build_number integer,
  apk_sha256 text, certificate_sha256 text, notes text
) returns void language plpgsql security invoker set search_path = ''
as $$
declare
  current_id uuid;
  current_build integer;
  candidate_id uuid;
begin
  if build_number is null or build_number <= 0 or apk_sha256 is null
     or object_path is distinct from ('preview/' || build_number || '/' || apk_sha256 || '.apk') then
    raise exception 'Invalid Preview object path';
  end if;
  select active_artifact_id into strict current_id from public.beta_settings where singleton for update;
  select version_code into current_build from public.beta_artifacts where id = current_id;
  if current_build >= build_number then
    if exists (select 1 from public.beta_artifacts where id = current_id
      and storage_path = object_path and status = 'verified') then
      update public.beta_artifacts set storage_provider = 'r2' where id = current_id;
      return;
    end if;
    raise exception 'An equal or newer Preview is active';
  end if;
  insert into public.beta_artifacts (
    storage_path, version, version_code, package_name, sha256,
    signing_certificate_sha256, release_notes, status, verified_at, storage_provider
  ) values (
    object_path, app_version, build_number, 'com.smokeless.app.preview', apk_sha256,
    certificate_sha256, notes, 'verified', now(), 'r2'
  ) returning id into candidate_id;
  update public.beta_settings set active_artifact_id = candidate_id, updated_at = now() where singleton;
end;
$$;

create function public.smoke_less_beta_r2_download(tester uuid)
returns text language sql stable security invoker set search_path = ''
as $$
  select a.storage_path
  from public.beta_settings s join public.beta_artifacts a on a.id = s.active_artifact_id
  where s.singleton and s.mode = 'beta' and a.status = 'verified'
    and a.storage_provider = 'r2' and a.package_name = 'com.smokeless.app.preview'
    and a.storage_path = ('preview/' || a.version_code || '/' || a.sha256 || '.apk')
    and exists (select 1 from public.beta_applications where user_id = tester and status = 'approved')
$$;

revoke all on function public.activate_smoke_less_beta_r2(text,text,integer,text,text,text) from public, anon, authenticated;
revoke all on function public.smoke_less_beta_r2_download(uuid) from public, anon, authenticated;
grant execute on function public.activate_smoke_less_beta_r2(text,text,integer,text,text,text) to service_role;
grant execute on function public.smoke_less_beta_r2_download(uuid) to service_role;
commit;
