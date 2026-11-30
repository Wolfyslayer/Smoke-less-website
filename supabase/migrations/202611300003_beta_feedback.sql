begin;

create table public.beta_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind text not null check (kind in ('bug', 'feedback')),
  title text not null check (char_length(btrim(title)) between 1 and 120),
  description text not null check (char_length(btrim(description)) between 1 and 5000),
  status text not null default 'open' check (status in ('open', 'in_progress', 'resolved', 'closed')),
  priority text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  created_at timestamptz not null default now()
);

create index beta_reports_reporter_recent on public.beta_reports (reporter_id, created_at desc, id desc);
create index beta_reports_recent on public.beta_reports (created_at desc, id desc);

create table public.beta_report_replies (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.beta_reports(id) on delete cascade,
  author_id uuid not null references auth.users(id),
  message text not null check (char_length(btrim(message)) between 1 and 5000),
  created_at timestamptz not null default now()
);

create index beta_report_replies_report_time on public.beta_report_replies (report_id, created_at, id);

alter table public.beta_reports enable row level security;
alter table public.beta_report_replies enable row level security;

revoke all on public.beta_reports, public.beta_report_replies from public, anon, authenticated;
grant select on public.beta_reports to authenticated;
grant insert (id, kind, title, description) on public.beta_reports to authenticated;
grant select (id, report_id, message, created_at) on public.beta_report_replies to authenticated;

create function public.has_approved_beta_access()
returns boolean language sql stable
set search_path = ''
as $$
  select exists (
    select 1 from public.beta_applications
    where user_id = (select auth.uid()) and status = 'approved'
  )
$$;
revoke all on function public.has_approved_beta_access() from public, anon, authenticated;
grant execute on function public.has_approved_beta_access() to authenticated;

create policy beta_reports_read on public.beta_reports for select to authenticated
using (
  (select public.is_beta_admin())
  or (reporter_id = (select auth.uid()) and (select public.has_approved_beta_access()))
);

create policy beta_reports_create on public.beta_reports for insert to authenticated
with check (
  reporter_id = (select auth.uid())
  and (select public.has_approved_beta_access())
);

create policy beta_report_replies_read on public.beta_report_replies for select to authenticated
using (exists (select 1 from public.beta_reports r where r.id = report_id));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('beta-report-screenshots', 'beta-report-screenshots', false, 5242880,
  array['image/png', 'image/jpeg', 'image/webp']);

create policy beta_report_screenshots_read on storage.objects for select to authenticated
using (
  bucket_id = 'beta-report-screenshots'
  and exists (
    select 1 from public.beta_reports r where r.id::text = split_part(name, '/', 1)
  )
);

create policy beta_report_screenshots_create on storage.objects for insert to authenticated
with check (
  bucket_id = 'beta-report-screenshots'
  and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(png|jpg|webp)$'
  and (select public.has_approved_beta_access())
  and exists (
    select 1 from public.beta_reports r
    where r.id::text = split_part(name, '/', 1)
      and r.reporter_id = (select auth.uid())
  )
);

commit;
