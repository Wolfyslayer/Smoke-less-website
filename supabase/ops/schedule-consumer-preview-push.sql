begin;
create extension if not exists pg_cron;
create extension if not exists pg_net;

do $$
begin
  if (select count(*) from vault.decrypted_secrets
      where name='CONSUMER_PUSH_WORKER_KEY' and length(decrypted_secret)>0) <> 1 then
    raise exception 'Vault must contain exactly one CONSUMER_PUSH_WORKER_KEY';
  end if;
  if exists (
    select 1 from cron.job
    where jobname <> 'smokeless-consumer-preview-push'
      and active and command ilike '%/functions/v1/beta-consumer-push%'
  ) then
    raise exception 'An active consumer push job already exists under a different name';
  end if;
end $$;

select cron.schedule('smokeless-consumer-preview-push','* * * * *',$job$
  select net.http_post(
    url := 'https://twbwxvtazortlxzxdvtt.supabase.co/functions/v1/beta-consumer-push',
    headers := jsonb_build_object('Authorization','Bearer ' || decrypted_secret, 'Content-Type','application/json'),
    body := '{}'::jsonb,
    timeout_milliseconds := 20000
  )
  from vault.decrypted_secrets
  where name='CONSUMER_PUSH_WORKER_KEY';
$job$);
commit;
