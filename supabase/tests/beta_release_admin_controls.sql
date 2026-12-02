insert into public.beta_artifacts (id, storage_path, version, version_code, package_name, sha256, signing_certificate_sha256, status, verified_at)
values ('10000000-0000-0000-0000-000000000030', 'preview/1/active.apk', '1.0.0', 1, 'com.smokeless.app.preview', repeat('a',64), repeat('b',64), 'verified', now()),
       ('10000000-0000-0000-0000-000000000031', 'preview/2/candidate.apk', '2.0.0', 2, 'com.smokeless.app.preview', repeat('a',64), repeat('b',64), 'verified', now());
update public.beta_settings set active_artifact_id = '10000000-0000-0000-0000-000000000030' where singleton;

set role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
do $$
begin
  update public.beta_settings set mode = 'closed', updated_at = now() where singleton;
  if not found then raise exception 'Admin website mode change failed'; end if;
  begin
    update public.beta_settings set mode = 'release' where singleton;
    raise exception 'Expected release lock rejection' using errcode = 'ZZ001';
  exception when raise_exception then null;
  end;
  begin
    update public.beta_settings set active_artifact_id = '10000000-0000-0000-0000-000000000031' where singleton;
    raise exception 'Admin bypassed candidate activation';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.beta_artifacts set status = 'verified';
    raise exception 'Admin bypassed candidate verification';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.manage_beta_artifact('10000000-0000-0000-0000-000000000030', 'notes', true);
    raise exception 'Retired active candidate';
  exception when sqlstate 'PT409' then null;
  end;
  perform public.manage_beta_artifact('10000000-0000-0000-0000-000000000031','reviewed',true);
  if not exists (select 1 from public.beta_artifacts where id = '10000000-0000-0000-0000-000000000031'
    and status = 'retired' and release_notes = 'reviewed') then
    raise exception 'Admin could not retire inactive candidate';
  end if;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
do $$
begin
  begin
    perform public.manage_beta_artifact('10000000-0000-0000-0000-000000000031','denied',false);
    raise exception 'Non-admin updated candidate';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- Supabase grants its trusted service role table access through default privileges.
grant select, update on public.beta_settings to service_role;
grant select, insert, update on public.beta_artifacts to service_role;
grant select on public.beta_applications to service_role;
update public.beta_settings set mode = 'beta' where singleton;
set role service_role;
do $$
declare
  object_path text := 'preview/3/' || repeat('c', 64) || '.apk';
begin
  perform public.activate_smoke_less_beta_r2(object_path, '3.0.0', 3, repeat('c', 64), repeat('d', 64), 'Verified Preview');
  if public.smoke_less_beta_r2_download('00000000-0000-0000-0000-000000000002') is distinct from object_path then
    raise exception 'Trusted R2 publication did not activate an approved download';
  end if;
  if public.smoke_less_beta_r2_download('00000000-0000-0000-0000-000000000001') is not null then
    raise exception 'Revoked tester could download an APK';
  end if;
end $$;
reset role;
