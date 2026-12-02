begin;
alter table public.beta_consumer_push_outbox
  add column state text not null default 'queued' check (state in ('queued','sending','receipt','done','failed')),
  add column next_attempt_at timestamptz not null default now(),
  add column lease uuid,
  add column ticket text,
  add column attempted_token text,
  add column attempts integer not null default 0;
create index beta_consumer_push_ready on public.beta_consumer_push_outbox(next_attempt_at)
  where state in ('queued','receipt');

create function public.claim_beta_consumer_push()
returns table(update_id uuid, tester uuid, installation uuid, claim_id uuid, token text, receipt_id text)
language sql security definer set search_path = '' as $$
  with selected as (
    select o.android_update_id,o.user_id,o.installation_id,d.expo_token
    from public.beta_consumer_push_outbox o
    join public.beta_consumer_push_devices d using(user_id,installation_id)
    join public.beta_applications a on a.user_id=o.user_id and a.status='approved'
    join public.beta_ota_updates u on u.android_update_id=o.android_update_id and u.runtime=d.runtime
    cross join lateral (select extract(hour from now() at time zone d.time_zone) as local_hour) clock
    where o.state in ('queued','receipt') and o.next_attempt_at<=now()
      and o.created_at >= now()-interval '24 hours' and o.attempts<12
      and d.renewed_at >= now()-interval '30 days'
      and (o.state='receipt' or d.quiet_start is null
        or (d.quiet_start<d.quiet_end and (clock.local_hour<d.quiet_start or clock.local_hour>=d.quiet_end))
        or (d.quiet_start>d.quiet_end and clock.local_hour>=d.quiet_end and clock.local_hour<d.quiet_start))
    order by o.next_attempt_at
    limit 10 for update of o skip locked
  )
  update public.beta_consumer_push_outbox o
  set state=case when o.state='queued' then 'sending' else 'receipt' end,
      attempted_token=case when o.state='queued' then s.expo_token else o.attempted_token end,
      lease=gen_random_uuid(),next_attempt_at=now()+interval '5 minutes',attempts=o.attempts+1
  from selected s
  where (o.android_update_id,o.user_id,o.installation_id)=(s.android_update_id,s.user_id,s.installation_id)
  returning o.android_update_id,o.user_id,o.installation_id,o.lease,o.attempted_token,o.ticket;
$$;

create function public.finish_beta_consumer_push(
  update_id uuid,tester uuid,installation uuid,claim_id uuid,delivered_token text,outcome text,receipt_id text default null
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if outcome not in ('receipt','done','failed','retry','invalid_device') or
     (outcome='receipt' and (receipt_id is null or char_length(receipt_id)>200)) then
    raise exception 'Invalid delivery outcome';
  end if;
  update public.beta_consumer_push_outbox o
  set state=case
    when outcome='receipt' then 'receipt'
    when outcome='retry' and o.ticket is null then 'queued'
    when outcome='retry' then 'receipt'
    when outcome='done' then 'done'
    else 'failed'
  end, ticket=coalesce(receipt_id,o.ticket), lease=null, next_attempt_at=now()+interval '15 minutes'
  where (o.android_update_id,o.user_id,o.installation_id,o.lease)=(update_id,tester,installation,claim_id);
  if found and outcome='invalid_device' then
    delete from public.beta_consumer_push_devices d
    where d.user_id=tester and d.installation_id=installation and d.expo_token=delivered_token;
  end if;
end;
$$;
revoke all on function public.claim_beta_consumer_push(),
  public.finish_beta_consumer_push(uuid,uuid,uuid,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.claim_beta_consumer_push(),
  public.finish_beta_consumer_push(uuid,uuid,uuid,uuid,text,text,text) to service_role;
commit;
