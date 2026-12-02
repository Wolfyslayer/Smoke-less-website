begin;

-- Keep older group-only entries available to the existing public changelog.
alter table public.beta_ota_updates
  add column android_update_id uuid unique;

create view public.beta_android_ota_changelog as
select android_update_id, apk_build, version, notes, published_at
from public.beta_ota_updates
where android_update_id is not null;

revoke all on public.beta_android_ota_changelog from public, anon, authenticated;
grant select on public.beta_android_ota_changelog to anon, authenticated;

commit;
