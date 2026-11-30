#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Only a disposable local database is used. Supabase Auth and Storage supply
# these interfaces in a deployed project. This test exercises PostgreSQL policies.
container=$(docker run --detach --rm --network none -e POSTGRES_HOST_AUTH_METHOD=trust postgres:17-alpine)
trap 'docker stop "$container" >/dev/null' EXIT
for attempt in {1..30}; do
  if docker exec "$container" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

{
  cat <<'SQL'
create role anon;
create role authenticated;
create schema auth;
grant usage on schema auth to authenticated;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
create schema storage;
create table storage.buckets (
  id text primary key, name text not null, public boolean not null,
  file_size_limit integer, allowed_mime_types text[]
);
create table storage.objects (
  bucket_id text references storage.buckets(id), name text,
  primary key (bucket_id, name)
);
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant select, insert on storage.objects to authenticated;
SQL
  cat supabase/migrations/202611170001_beta_portal.sql
  cat supabase/migrations/202611170002_release_lock.sql
  cat supabase/migrations/202611300003_beta_feedback.sql
  cat supabase/tests/beta_feedback.sql
} | docker exec -i "$container" psql -U postgres -v ON_ERROR_STOP=1 -q
