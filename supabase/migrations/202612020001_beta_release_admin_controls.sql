begin;

-- Keep the existing web mode controls and reserve artifact verification and
-- active candidate changes for the trusted Preview publication pipeline.
revoke update on public.beta_settings from authenticated;
grant update (mode, updated_at) on public.beta_settings to authenticated;
revoke insert, update, delete on public.beta_artifacts from authenticated;

create function public.manage_beta_artifact(candidate uuid, notes text, retire boolean)
returns void language plpgsql security definer set search_path = ''
as $$
declare
  active_candidate uuid;
begin
  if not public.is_beta_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if candidate is null or notes is null or char_length(notes) > 4000 or retire is null then
    raise exception 'Invalid candidate update' using errcode = '22023';
  end if;
  select active_artifact_id into strict active_candidate
    from public.beta_settings where singleton for update;
  if retire and candidate = active_candidate then
    raise exception 'The active candidate cannot be retired' using errcode = 'PT409';
  end if;
  update public.beta_artifacts
    set release_notes = notes, status = case when retire then 'retired'::public.beta_artifact_status else status end
    where id = candidate;
  if not found then raise exception 'APK candidate not found' using errcode = 'PT404'; end if;
end;
$$;
revoke all on function public.manage_beta_artifact(uuid,text,boolean) from public, anon, authenticated;
grant execute on function public.manage_beta_artifact(uuid,text,boolean) to authenticated;
commit;
