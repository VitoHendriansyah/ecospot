begin;

-- P2: computed on read, no writable score column or caller-supplied user id.
-- Invoker rights retain table RLS; the explicit UID filter further restricts
-- admin/public-report readers to their own aggregate too.
create or replace function public.reporter_stats()
returns table (
  reporter_id uuid,
  total_points bigint,
  verified_reports bigint,
  earned_badges text[],
  next_badge text,
  remaining_reports bigint
)
language sql stable security invoker set search_path = '' as $$
  with own_reports as (
    select r.status,
      (select count(*) from public.report_supports s
       where s.report_id = r.id and s.user_id <> r.reporter_id) as other_supports
    from public.reports r
    where r.reporter_id = (select auth.uid()) and r.status <> 'ditolak'
  ), totals as (
    select count(*) filter (where status in ('diverifikasi','diproses','selesai')) as verified,
      coalesce(sum(
        case when status in ('diverifikasi','diproses','selesai') then 10 else 0 end
        + case when status = 'selesai' then 5 else 0 end
        + least(other_supports, 20)
      ), 0)::bigint as points
    from own_reports
  )
  select (select auth.uid()), points, verified,
    array_remove(array[
      case when verified >= 1 then 'pelapor_pertama' end,
      case when verified >= 5 then 'pelapor_aktif' end,
      case when verified >= 15 then 'penjaga_lingkungan' end
    ]::text[], null),
    case when verified < 1 then 'pelapor_pertama'
         when verified < 5 then 'pelapor_aktif'
         when verified < 15 then 'penjaga_lingkungan' end,
    case when verified < 1 then 1 - verified
         when verified < 5 then 5 - verified
         when verified < 15 then 15 - verified else 0 end
  from totals where (select auth.uid()) is not null;
$$;

revoke all on function public.reporter_stats() from public, anon;
grant execute on function public.reporter_stats() to authenticated;

comment on function public.reporter_stats() is
  'Own reporter achievements from current reports and supports; rejected=0, verified+=10, completed bonus=5, other supports capped at20 per non-rejected report.';

commit;
