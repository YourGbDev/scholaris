-- =============================================================================
-- Scholaris - 0057: Atomic platform-admin award
--
-- The admin "Confirm award" dialog used four separate client calls
-- (record_disbursement, a direct applications UPDATE, a direct
-- application_status_history INSERT and a direct notifications INSERT). Since
-- 0024 clients have no INSERT on status history or notifications, so those
-- writes failed silently and the status update could fail after the
-- disbursement had already been created.
--
-- A1  public.disbursements gets one row per application
--     (disbursements_one_per_application_idx). Creation fails loudly if the
--     live table already holds duplicates; resolve those before applying.
-- A2  public.award_application(...) performs the whole award in one
--     transaction: active-admin check bound to auth.uid(), row lock on the
--     application, approved-only, positive amount, one released disbursement,
--     approved -> awarded, status history and the student notification.
--     Any failure rolls every write back.
-- =============================================================================

begin;
set local lock_timeout = '5s';

-- -----------------------------------------------------------------------------
-- A1. One disbursement per application
-- -----------------------------------------------------------------------------
create unique index if not exists disbursements_one_per_application_idx
  on public.disbursements (application_id);

-- -----------------------------------------------------------------------------
-- A2. Atomic award RPC
-- -----------------------------------------------------------------------------
create or replace function public.award_application(
  p_application_id uuid,
  p_amount numeric,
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
  v_title text;
  v_disbursement_id uuid;
begin
  if v_actor is null or public.is_admin() is not true then
    raise exception 'Only an active administrator can award a scholarship.'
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

  if v_app.status is distinct from 'approved' then
    raise exception 'Only an approved application can be awarded.'
      using errcode = '23514';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'The award amount must be greater than zero.'
      using errcode = '22023';
  end if;

  begin
    insert into public.disbursements (
      application_id, scholarship_id, recipient_id, amount, status,
      payment_method, reference_number, notes, released_by, released_at)
    values (
      v_app.id, v_app.scholarship_id, v_app.user_id, p_amount, 'released',
      nullif(trim(p_payment_method), ''), nullif(trim(p_reference_number), ''),
      nullif(trim(p_notes), ''), v_actor, now())
    returning id into v_disbursement_id;
  exception when unique_violation then
    raise exception 'A disbursement has already been recorded for this application.'
      using errcode = '23505';
  end;

  update public.applications
     set status = 'awarded', updated_at = now()
   where id = v_app.id;

  insert into public.application_status_history (
    application_id, changed_by, from_status, to_status, remarks)
  values (
    v_app.id, v_actor, 'approved', 'awarded',
    'Award officially confirmed and disbursement released by administrator');

  select s.title into v_title from public.scholarships s where s.id = v_app.scholarship_id;

  insert into public.notifications (user_id, title, message, type, target_id)
  values (
    v_app.user_id,
    'Scholarship Officially Awarded',
    'Congratulations! Your grant for "' || coalesce(v_title, 'your scholarship')
      || '" has been officially confirmed by the administration.',
    'application_update',
    v_app.id::text);

  return v_disbursement_id;
end;
$$;

revoke all on function public.award_application(uuid, numeric, text, text, text)
  from public, anon;
grant execute on function public.award_application(uuid, numeric, text, text, text)
  to authenticated;

commit;
