begin;

insert into storage.buckets (id, name, public, allowed_mime_types)
values ('smoke-less-beta', 'smoke-less-beta', false, array['application/vnd.android.package-archive']);

-- Existing browser roles cannot select objects from this bucket, even if a
-- permissive Storage policy is added elsewhere in the project.
create policy smoke_less_beta_private_objects on storage.objects
as restrictive for all to anon, authenticated
using (bucket_id <> 'smoke-less-beta')
with check (bucket_id <> 'smoke-less-beta');

create function public.activate_smoke_less_beta(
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
     or object_path is distinct from ('preview/' || build_number || '/' || apk_sha256 || '.apk')
     or not exists (select 1 from storage.objects where bucket_id = 'smoke-less-beta' and name = object_path) then
    raise exception 'Invalid or missing Preview object';
  end if;
  select active_artifact_id into strict current_id from public.beta_settings where singleton for update;
  select version_code into current_build from public.beta_artifacts where id = current_id;
  if current_build >= build_number then
    if exists (select 1 from public.beta_artifacts where id = current_id
      and storage_path = object_path and status = 'verified') then
      return;
    end if;
    raise exception 'An equal or newer Preview is active';
  end if;
  insert into public.beta_artifacts (
    storage_path, version, version_code, package_name, sha256,
    signing_certificate_sha256, release_notes, status, verified_at
  ) values (
    object_path, app_version, build_number, 'com.smokeless.app.preview', apk_sha256,
    certificate_sha256, notes, 'verified', now()
  ) returning id into candidate_id;
  update public.beta_settings set active_artifact_id = candidate_id, updated_at = now() where singleton;
end;
$$;

create function public.smoke_less_beta_download(tester uuid)
returns text language sql stable security invoker set search_path = ''
as $$
  select a.storage_path
  from public.beta_settings s join public.beta_artifacts a on a.id = s.active_artifact_id
  where s.singleton and s.mode = 'beta' and a.status = 'verified'
    and a.package_name = 'com.smokeless.app.preview'
    and a.storage_path = ('preview/' || a.version_code || '/' || a.sha256 || '.apk')
    and exists (select 1 from public.beta_applications where user_id = tester and status = 'approved')
$$;

revoke all on function public.activate_smoke_less_beta(text,text,integer,text,text,text) from public, anon, authenticated;
revoke all on function public.smoke_less_beta_download(uuid) from public, anon, authenticated;
grant execute on function public.activate_smoke_less_beta(text,text,integer,text,text,text) to service_role;
grant execute on function public.smoke_less_beta_download(uuid) to service_role;
commit;
