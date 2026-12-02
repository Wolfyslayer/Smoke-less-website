#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Only a disposable local database is used. Supabase Auth supplies
# this interface in a deployed project. This test exercises PostgreSQL policies.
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
create role service_role bypassrls;
create schema storage;
create table storage.buckets (id text primary key, name text, public boolean, allowed_mime_types text[]);
create table storage.objects (bucket_id text);
create schema auth;
grant usage on schema auth to authenticated;
create table auth.users (id uuid primary key);
create table auth.sessions (
  id uuid primary key, user_id uuid not null references auth.users(id) on delete cascade, not_after timestamptz
);
create function auth.jwt() returns jsonb language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb
$$;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

SQL
  cat supabase/migrations/202611170001_beta_portal.sql
  cat supabase/migrations/202611170002_release_lock.sql
  cat supabase/migrations/202611300001_private_beta_apk.sql
  cat supabase/migrations/202611300002_private_beta_r2.sql
  cat supabase/migrations/202611300003_beta_feedback.sql
  cat supabase/migrations/202611300004_beta_report_review.sql
  cat supabase/migrations/202612010001_beta_admin_push.sql
  cat supabase/migrations/202612020001_beta_release_admin_controls.sql
  cat supabase/tests/beta_feedback.sql
  cat supabase/tests/beta_admin_push.sql
  cat supabase/tests/beta_release_admin_controls.sql
  cat supabase/migrations/202612020002_beta_admin_inbox_audit.sql
  cat supabase/tests/beta_admin_inbox_audit.sql
  cat supabase/migrations/202612020003_beta_admin_session_security.sql
  cat supabase/tests/beta_admin_session_security.sql
} | docker exec -i "$container" psql -U postgres -v ON_ERROR_STOP=1 -q
