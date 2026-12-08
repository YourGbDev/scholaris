-- 0056_provider_security_hardening.sql
-- Provider Hardening Wave (database side). LOCAL ONLY until the designated
-- operator reviews it; inspect the live definitions before applying, and do
-- not reapply blindly.
--
-- H1  list_scholarship_reviews: other students' individual reviews are held
--     back until the scholarship has at least 5 published reviews, so a
--     provider (or anyone) cannot tie a lone review to the one or two
--     applicants they know. The caller always sees their own published
--     review. Same signature and return shape as 0055.
--
-- H2  guard_application_workflow: LGU residency (0054 required_cities /
--     required_barangays) is enforced on a direct 'submitted' INSERT and on
--     the draft -> submitted UPDATE, using public.place_matches. A profile
--     without the field never matches a restricted scholarship. Otherwise
--     identical to the 0051 definition.
--
-- H3  suggested_scholars_for_scholarship: only the scholarship OWNER (org
--     admin of the owning organization, or the verified individual owner)
--     may scout; org reviewers/evaluators are refused. full_name is masked to
--     the first given name until the student applies (anonymous scouting).
--     Same signature and return shape as 0054.
--
-- H4  disbursements: no Dart client code performs a direct UPDATE or DELETE
--     on public.disbursements (admins read through SELECT and write through
--     the SECURITY DEFINER public.record_disbursement RPC from 0051). Client
--     UPDATE/DELETE/TRUNCATE are revoked, and the 0016 role='admin' FOR ALL
--     policy is narrowed to a SELECT-only policy that uses public.is_admin()
--     (active admins only). Providers never had, and still have no, write
--     path. Recipients keep reading their own rows (0016 policy unchanged).

begin;
set local lock_timeout = '5s';

-- -----------------------------------------------------------------------------
-- H1. Reviews: k-anonymity threshold for individual reviews
-- -----------------------------------------------------------------------------
create or replace function public.list_scholarship_reviews(p_scholarship_id uuid)
returns table (
  id uuid, scholarship_id uuid, clarity_rating smallint, communication_rating smallint,
  process_rating smallint, tip_text text, is_verified_scholar boolean,
  provider_reply text, provider_replied_at timestamptz,
  created_at timestamptz, updated_at timestamptz, is_mine boolean)
language sql
stable
security definer
set search_path = ''
as $$
  select r.id, r.scholarship_id, r.clarity_rating, r.communication_rating,
    r.process_rating, r.tip_text, r.is_verified_scholar,
    r.provider_reply, r.provider_replied_at, r.created_at, r.updated_at,
    r.student_id = auth.uid()
  from public.scholarship_reviews r
  where auth.uid() is not null
    and r.scholarship_id = p_scholarship_id
    and r.status = 'published'
    and (
      r.student_id = auth.uid()
      or (select count(*) from public.scholarship_reviews c
          where c.scholarship_id = p_scholarship_id and c.status = 'published') >= 5
    )
  order by r.created_at desc, r.id
  limit 200
$$;

revoke all on function public.list_scholarship_reviews(uuid) from public, anon;
grant execute on function public.list_scholarship_reviews(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- H2. Application workflow guard: LGU residency on submission
-- (0051 definition plus the residency checks).
-- -----------------------------------------------------------------------------
create or replace function public.guard_application_workflow() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_eligible_schools uuid[];
  v_student_school_id uuid;
  v_required_cities text[];
  v_required_barangays text[];
  v_city text;
  v_barangay text;
begin
  if current_user = pg_catalog.pg_get_userbyid((select proowner from pg_catalog.pg_proc
    where oid = 'public.review_application(uuid,text,text,jsonb,text)'::regprocedure)) then return new; end if;
  if TG_OP = 'INSERT' then
    if new.endorsed_by is not null or new.endorsed_at is not null or new.decided_by is not null or new.decided_at is not null then
      raise exception 'Workflow fields are server-managed' using errcode = '42501';
    end if;

    -- School eligibility check on direct student insert (if inserted as 'submitted')
    if new.status = 'submitted' then
      select s.eligible_school_ids into v_eligible_schools
      from public.scholarships s where s.id = new.scholarship_id;

      if v_eligible_schools is not null and array_length(v_eligible_schools, 1) > 0 then
        select p.school_id into v_student_school_id
        from public.profiles p where p.id = new.user_id;

        if v_student_school_id is null or not (v_student_school_id = any(v_eligible_schools)) then
          raise exception 'School eligibility requirement not met. This scholarship is restricted to designated partner institutions.'
            using errcode = 'P0003';
        end if;
      end if;
    end if;
  else
    if (new.id, new.user_id, new.scholarship_id, new.endorsed_by, new.endorsed_at, new.decided_by, new.decided_at)
      is distinct from (old.id, old.user_id, old.scholarship_id, old.endorsed_by, old.endorsed_at, old.decided_by, old.decided_at) then
      raise exception 'Ownership and workflow fields are immutable' using errcode = '42501';
    end if;
    if new.status is distinct from old.status and not (
      (old.user_id = auth.uid() and ((old.status = 'draft' and new.status = 'submitted')
        or (old.status in ('draft','submitted','under_review') and new.status = 'withdrawn')))
      or (public.is_admin() and old.status = 'approved' and new.status = 'awarded')
    ) then raise exception 'Use the authorized workflow action' using errcode = '42501'; end if;

    if old.status = 'draft' and new.status = 'submitted' then
      -- Same boundary as the student insert policy (0024): the scholarship
      -- must still be active and its deadline (a date) not yet passed.
      if not exists (
        select 1 from public.scholarships s
         where s.id = new.scholarship_id
           and s.is_active is true
           and s.deadline >= current_date
      ) then
        raise exception 'This scholarship is closed. Drafts cannot be submitted after the deadline or once the listing is inactive.'
          using errcode = 'P0004';
      end if;

      -- School eligibility check on student submitting draft ('draft' -> 'submitted')
      select s.eligible_school_ids into v_eligible_schools
      from public.scholarships s where s.id = new.scholarship_id;

      if v_eligible_schools is not null and array_length(v_eligible_schools, 1) > 0 then
        select p.school_id into v_student_school_id
        from public.profiles p where p.id = new.user_id;

        if v_student_school_id is null or not (v_student_school_id = any(v_eligible_schools)) then
          raise exception 'School eligibility requirement not met. This scholarship is restricted to designated partner institutions.'
            using errcode = 'P0003';
        end if;
      end if;
    end if;
  end if;

  -- LGU residency (0054) on a direct 'submitted' insert or draft -> submitted.
  if (TG_OP = 'INSERT' and new.status = 'submitted')
     or (TG_OP = 'UPDATE' and old.status = 'draft' and new.status = 'submitted') then
    select s.required_cities, s.required_barangays
      into v_required_cities, v_required_barangays
      from public.scholarships s where s.id = new.scholarship_id;

    if coalesce(cardinality(v_required_cities), 0) > 0
       or coalesce(cardinality(v_required_barangays), 0) > 0 then
      select p.city_municipality, p.barangay into v_city, v_barangay
        from public.profiles p where p.id = new.user_id;

      if public.place_matches(v_city, v_required_cities) is not true
         or public.place_matches(v_barangay, v_required_barangays) is not true then
        raise exception 'Residency requirement not met. This scholarship is restricted to residents of specific cities or barangays.'
          using errcode = 'P0005', hint = 'residency_requirement_not_met';
      end if;
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.guard_application_workflow() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- H3. Suggested scholars: owner-only, first-name-only
-- -----------------------------------------------------------------------------
create or replace function public.suggested_scholars_for_scholarship(p_scholarship_id uuid)
returns table (
  id uuid, full_name text, school text, course text, year_level int,
  gpa numeric, gpa_scale text, region text, bio text,
  portfolio_links jsonb, showcase_items jsonb)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s public.scholarships;
begin
  if auth.uid() is null
     or public.scholarship_scouting_role(p_scholarship_id) is distinct from 'owner' then
    raise exception 'Suggested scholars are unavailable for this scholarship.'
      using errcode = '42501';
  end if;
  select * into s from public.scholarships where scholarships.id = p_scholarship_id;

  return query
  select p.id,
    -- Anonymous scouting: first given name only until the student applies.
    coalesce(nullif(left(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), 40), ''), 'Scholar'),
    p.school, p.course, p.year_level::int,
    p.gpa::numeric, p.gpa_scale, p.region, p.bio,
    p.portfolio_links, p.showcase_items
  from public.profiles p
  where p.role = 'student'
    and p.status = 'active'
    and p.discoverable_by_sponsors is true
    and public.is_adult_birth_date(p.birth_date)
    and p.id <> auth.uid()
    -- Non-sensitive criteria only (NULL/empty means "any").
    and (s.required_year_levels is null or cardinality(s.required_year_levels) = 0
         or p.year_level = any(s.required_year_levels))
    and (s.required_courses is null or cardinality(s.required_courses) = 0
         or p.course = any(s.required_courses))
    and (s.location_restriction is null or p.region = s.location_restriction)
    and (s.eligible_school_ids is null or cardinality(s.eligible_school_ids) = 0
         or p.school_id = any(s.eligible_school_ids))
    -- LGU residency (0054): a student without the field never matches a
    -- restricted scholarship.
    and public.place_matches(p.city_municipality, s.required_cities) is true
    and public.place_matches(p.barangay, s.required_barangays) is true
    and not exists (select 1 from public.applications a
                    where a.user_id = p.id and a.scholarship_id = p_scholarship_id
                      and a.status <> 'withdrawn')
    and not exists (select 1 from public.scholarship_invitations i
                    where i.student_id = p.id and i.scholarship_id = p_scholarship_id)
  order by p.updated_at desc nulls last, p.id
  limit 200;
end;
$$;
revoke all on function public.suggested_scholars_for_scholarship(uuid) from public, anon;
grant execute on function public.suggested_scholars_for_scholarship(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- H4. Disbursements: no direct client UPDATE/DELETE; admin SELECT only
-- -----------------------------------------------------------------------------
revoke update, delete, truncate on table public.disbursements from public, anon, authenticated;

drop policy if exists "admins_full_access_disbursements" on public.disbursements;
drop policy if exists admins_read_disbursements on public.disbursements;
create policy admins_read_disbursements
  on public.disbursements
  for select
  to authenticated
  using ((select public.is_admin()) is true);

commit;
