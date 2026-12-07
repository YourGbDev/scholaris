-- 0051_invariant_hardening_batch_a.sql
-- Phase 2 Batch A invariant counterexample fixes (database side).
--
-- I8  Under-18 guardian consent: re-check the whole invariant whenever any
--     input changes (birth_date, monthly_family_income, guardian_consent_at,
--     guardian name/relationship/mobile). Closes two bypasses of 0042:
--       * store income while birth_date is null/adult, then set a minor
--         birth_date afterwards;
--       * clear guardian_consent_at (or the guardian details) while income
--         stays stored.
--     Consent still requires guardian name, relationship and mobile, and the
--     consent time stays server-owned.
--
-- I9  Disbursements: clients lose direct INSERT on public.disbursements.
--     Admins record a disbursement through public.record_disbursement(), a
--     SECURITY DEFINER RPC that requires an ACTIVE admin (public.is_admin()),
--     locks the application row, requires status approved/awarded and that
--     scholarship_id/recipient_id match the application.
--
-- I11 Applications: the draft -> submitted transition repeats the insert
--     boundary of 0024 (scholarship active and deadline not passed), so a
--     draft can no longer be submitted after the scholarship closes.
--
-- Do not reapply blindly: inspect the live definitions first.

begin;
set local lock_timeout = '5s';

-- -----------------------------------------------------------------------------
-- I8. Guardian consent invariant
-- -----------------------------------------------------------------------------
create or replace function public.guard_minor_guardian_consent()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  is_minor boolean := new.birth_date is not null
    and new.birth_date > (current_date - interval '18 years');
  consent_changed boolean := tg_op = 'INSERT'
    or new.guardian_consent_at is distinct from old.guardian_consent_at;
  inputs_changed boolean := tg_op = 'INSERT'
    or (new.birth_date, new.monthly_family_income, new.guardian_consent_at,
        new.guardian_name, new.guardian_relationship, new.guardian_mobile)
       is distinct from
       (old.birth_date, old.monthly_family_income, old.guardian_consent_at,
        old.guardian_name, old.guardian_relationship, old.guardian_mobile);
begin
  -- Unrelated profile edits are not re-validated (legacy rows stay editable).
  if not inputs_changed then
    return new;
  end if;

  -- Recorded consent always carries the guardian's details; they cannot be
  -- cleared while consent stands.
  if new.guardian_consent_at is not null
     and (coalesce(trim(new.guardian_name), '') = ''
       or coalesce(trim(new.guardian_relationship), '') = ''
       or coalesce(trim(new.guardian_mobile), '') = '') then
    raise exception 'Guardian name, relationship and mobile are required for consent.'
      using errcode = '23514';
  end if;

  -- The server owns the consent timestamp; a client cannot backdate it.
  if consent_changed and new.guardian_consent_at is not null then
    new.guardian_consent_at := now();
  end if;

  -- Full invariant: a minor with a stored family income has recorded consent,
  -- regardless of which of the inputs changed.
  if is_minor and new.monthly_family_income is not null
     and new.guardian_consent_at is null then
    raise exception 'Guardian consent is required before a student under 18 shares family income.'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists guard_minor_guardian_consent on public.profiles;
create trigger guard_minor_guardian_consent
  before insert or update on public.profiles
  for each row execute function public.guard_minor_guardian_consent();

-- -----------------------------------------------------------------------------
-- I9. Disbursements: admin-only RPC instead of direct client inserts
-- -----------------------------------------------------------------------------
revoke insert on table public.disbursements from public, anon, authenticated;

create or replace function public.record_disbursement(
  p_application_id uuid,
  p_scholarship_id uuid,
  p_recipient_id uuid,
  p_amount numeric,
  p_status text default 'pending',
  p_payment_method text default null,
  p_reference_number text default null,
  p_notes text default null
) returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_app record;
  v_id uuid;
begin
  if v_actor is null or public.is_admin() is not true then
    raise exception 'Only an active administrator can record a disbursement.'
      using errcode = '42501';
  end if;

  select a.id, a.user_id, a.scholarship_id, a.status
    into v_app
    from public.applications a
   where a.id = p_application_id
   for update;
  if not found then
    raise exception 'Application not found.' using errcode = 'P0002';
  end if;

  if v_app.status not in ('approved', 'awarded') then
    raise exception 'Disbursements require an approved or awarded application.'
      using errcode = '23514';
  end if;
  if p_recipient_id is distinct from v_app.user_id then
    raise exception 'Disbursement recipient must be the applicant.'
      using errcode = '23514';
  end if;
  if p_scholarship_id is distinct from v_app.scholarship_id then
    raise exception 'Disbursement scholarship must match the application.'
      using errcode = '23514';
  end if;
  if p_status is null or p_status not in ('pending', 'released') then
    raise exception 'A new disbursement must be pending or released.'
      using errcode = '23514';
  end if;

  insert into public.disbursements (
    application_id, scholarship_id, recipient_id, amount, status,
    payment_method, reference_number, notes, released_by, released_at)
  values (
    v_app.id, v_app.scholarship_id, v_app.user_id, p_amount, p_status,
    nullif(trim(p_payment_method), ''), nullif(trim(p_reference_number), ''),
    nullif(trim(p_notes), ''),
    case when p_status = 'released' then v_actor end,
    case when p_status = 'released' then now() end)
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.record_disbursement(uuid, uuid, uuid, numeric, text, text, text, text)
  from public, anon;
grant execute on function public.record_disbursement(uuid, uuid, uuid, numeric, text, text, text, text)
  to authenticated;

-- -----------------------------------------------------------------------------
-- I11. draft -> submitted requires an active, open scholarship
-- (0026 definition, plus the open-scholarship check on submission).
-- -----------------------------------------------------------------------------
create or replace function public.guard_application_workflow() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_eligible_schools uuid[];
  v_student_school_id uuid;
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
  return new;
end;
$$;
revoke all on function public.guard_application_workflow() from public, anon, authenticated;

commit;
