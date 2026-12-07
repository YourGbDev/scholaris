-- Apply after 0050 (0051 ships separately from Batch A; 0052 does not depend on it).
-- Performance only: adds indexes and rewrites the applications SELECT policies so
-- auth.uid() / is_admin() are evaluated once per statement (InitPlan) instead of
-- once per row. Authorization semantics are unchanged: same roles, same
-- predicates, same permissive + restrictive structure. ALTER POLICY is used so
-- there is no window without a policy.
--
-- Note: plain CREATE INDEX takes a short write lock on the table. Fine for the
-- current table sizes; run in a quiet moment from the SQL editor.
begin;

-- 1. Indexes -----------------------------------------------------------------
create index if not exists applications_user_id_updated_at_idx
  on public.applications (user_id, updated_at desc);
create index if not exists applications_scholarship_id_active_idx
  on public.applications (scholarship_id)
  where status not in ('draft', 'withdrawn');
create index if not exists scholarships_created_by_idx
  on public.scholarships (created_by);
create index if not exists scholarships_deadline_active_idx
  on public.scholarships (deadline)
  where is_active;

-- 2. applications SELECT policies: InitPlan-friendly ----------------------------
do $$
begin
  -- Owner read (0001). No TO clause, as originally created.
  if exists (select 1 from pg_policies where schemaname = 'public'
      and tablename = 'applications' and policyname = 'Applications are selectable by owner') then
    alter policy "Applications are selectable by owner" on public.applications
      using ((select auth.uid()) = user_id);
  else
    create policy "Applications are selectable by owner" on public.applications
      for select using ((select auth.uid()) = user_id);
  end if;

  -- Platform admin read (0009).
  if exists (select 1 from pg_policies where schemaname = 'public'
      and tablename = 'applications' and policyname = 'Admins can select all applications') then
    alter policy "Admins can select all applications" on public.applications
      using ((select public.is_admin()));
  else
    create policy "Admins can select all applications" on public.applications
      for select to authenticated using ((select public.is_admin()));
  end if;
end
$$;

-- Organization read (0024): row-dependent, so unchanged apart from predicate order.
alter policy application_org_read on public.applications
  using (
    status not in ('draft', 'withdrawn') and public.can_review_scholarship(scholarship_id)
  );

-- Restrictive read boundary (0024): kept to cap any legacy permissive policy on
-- live databases. Cheap InitPlan branches first; the per-row org check last.
alter policy application_org_read_boundary on public.applications
  using (
    user_id = (select auth.uid()) or (select public.is_admin()) or
    (status not in ('draft', 'withdrawn') and public.can_review_scholarship(scholarship_id))
  );

commit;
