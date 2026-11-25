-- Phase 9: approved webhook function/triggers. No table/column/RLS changes.
begin;
create extension if not exists pg_net with schema extensions;
create extension if not exists supabase_vault with schema vault;

create or replace function public.dispatch_report_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  endpoint text;
  webhook_secret text;
begin
  -- No push for initial Baru log; reports INSERT notifies admins instead.
  if tg_table_name = 'status_logs' and new.status = 'baru' then
    return new;
  end if;
  if tg_table_name = 'reports' and tg_op = 'UPDATE' then
    if new.assigned_to is null or new.assigned_to is not distinct from old.assigned_to then
      return new;
    end if;
  end if;

  select decrypted_secret into endpoint from vault.decrypted_secrets
    where name = 'ecospot_push_url';
  select decrypted_secret into webhook_secret from vault.decrypted_secrets
    where name = 'ecospot_push_webhook_secret';
  -- Setup can be completed later without blocking the existing reporting flow.
  if endpoint is null or webhook_secret is null or webhook_secret = '' then
    return new;
  end if;
  if endpoint !~ '^https://[a-z0-9-]+[.]supabase[.]co/functions/v1/send-push$' then
    raise warning 'URL webhook EcoSpot belum valid; notifikasi dilewati.';
    return new;
  end if;
  perform net.http_post(
    url := endpoint,
    headers := jsonb_build_object('Content-Type', 'application/json',
      'x-ecospot-webhook-secret', webhook_secret),
    body := jsonb_build_object('type', tg_op, 'table', tg_table_name,
      'schema', tg_table_schema, 'record', to_jsonb(new),
      'old_record', case when tg_op = 'UPDATE' then to_jsonb(old) else null end),
    timeout_milliseconds := 30000
  );
  return new;
exception when others then
  -- Push is best effort; delivery failure must not roll back a valid status change.
  -- Deliberately avoid SQLERRM (it could include secret request headers).
  raise warning 'Webhook EcoSpot belum dapat dijadwalkan; periksa konfigurasi notifikasi.';
  return new;
end;
$$;
revoke all on function public.dispatch_report_push() from public, anon, authenticated;

create trigger push_report_created after insert on public.reports
for each row execute function public.dispatch_report_push();

create trigger push_report_assigned after update of assigned_to on public.reports
for each row when (new.assigned_to is distinct from old.assigned_to)
execute function public.dispatch_report_push();

create trigger push_status_changed after insert on public.status_logs
for each row execute function public.dispatch_report_push();

commit;
