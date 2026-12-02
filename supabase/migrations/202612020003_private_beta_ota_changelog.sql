begin;

create table public.beta_ota_updates (
  eas_group_id uuid primary key,
  source_commit text not null check (source_commit ~ '^[0-9a-f]{40}$'),
  runtime text not null check (runtime ~ '^[0-9a-f]{40,64}$'),
  apk_build integer not null check (apk_build > 0),
  version text not null check (char_length(version) between 1 and 100),
  notes text not null check (char_length(btrim(notes)) between 1 and 4000),
  published_at timestamptz not null,
  unique (source_commit, runtime)
);

alter table public.beta_ota_updates enable row level security;
revoke all on public.beta_ota_updates from public, anon, authenticated;
grant select, insert on public.beta_ota_updates to service_role;

-- The public changelog exposes only release notes and version information.
create view public.beta_ota_changelog as
select eas_group_id as id, apk_build, version, notes, published_at
from public.beta_ota_updates;

revoke all on public.beta_ota_changelog from public;
grant select on public.beta_ota_changelog to anon, authenticated;

commit;
