begin;

-- Approved internal invalidation signal. Never stores report identity/content.
create table public.realtime_revision (
  id boolean primary key default true check (id),
  revision bigint not null default 0 check (revision >= 0)
);
insert into public.realtime_revision(id) values (true);
alter table public.realtime_revision enable row level security;
revoke all on public.realtime_revision from public, anon, authenticated;
grant select on public.realtime_revision to authenticated;
create policy realtime_revision_read on public.realtime_revision
  for select to authenticated using (true);

create function public.bump_realtime_revision()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_table_name = 'reports' then
    if tg_op = 'UPDATE' and new.status is not distinct from old.status
        and new.assigned_to is not distinct from old.assigned_to then
      return null;
    end if;
  end if;
  update public.realtime_revision set revision = revision + 1 where id = true;
  return null;
end;
$$;
revoke all on function public.bump_realtime_revision() from public, anon, authenticated;
create trigger bump_realtime_revision after insert or update of status, assigned_to
  on public.reports for each row execute function public.bump_realtime_revision();
-- DELETE postgres_changes cannot be safely filtered; emit no deleted row payload.
create trigger deleted_comment_realtime_revision after delete on public.comments
  for each row execute function public.bump_realtime_revision();

-- Version publication setup; keep existing members and replica identities.
do $$
declare item text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
  foreach item in array array['reports','status_logs','comments','realtime_revision'] loop
    if not exists (select 1 from pg_publication_tables
        where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = item) then
      execute format('alter publication supabase_realtime add table public.%I',item);
    end if;
  end loop;
end;
$$;

commit;
