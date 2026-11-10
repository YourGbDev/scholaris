-- Security Advisor follow-ups (November 10, 2026).
--
-- 1. reset_demo_student() deleted the demo student's applications and could be
--    called by anyone, signed in or not. Only the SQL editor / service role may
--    run it now.
-- 2. login_attempts accepted direct inserts from anyone with any email and any
--    `success` value. A fake success=true row reset the lockout counter (lockout
--    bypass), and fake failures locked out other people's accounts.
--    * Successes are recorded only by record_login_success(), for the signed-in
--      user's own email, so the counter cannot be reset by someone else.
--    * Failures are recorded only by record_login_failure(), which accepts at
--      most one failure per email every 5 seconds. This slows, but cannot
--      fully stop, someone deliberately locking out another account; that
--      needs a server-side login function that checks CAPTCHA itself.
-- 3. Four functions get a fixed search_path (Security Advisor warning).

begin;

-- 1. Demo reset: no client access.
do $$
begin
  if to_regprocedure('public.reset_demo_student()') is not null then
    revoke all on function public.reset_demo_student() from public, anon, authenticated;
  end if;
end $$;

-- 2. Login attempts: no direct client writes.
drop policy if exists "Anyone can insert login attempts via service" on public.login_attempts;
revoke insert, update, delete, truncate on public.login_attempts from public, anon, authenticated;

create or replace function public.record_login_failure(p_email text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text := lower(trim(coalesce(p_email, '')));
begin
  if length(v_email) = 0 or length(v_email) > 254 or position('@' in v_email) = 0 then
    return;
  end if;
  -- Serialize per email so the 5-second window cannot be raced.
  perform pg_advisory_xact_lock(hashtext('login_failure:' || v_email));
  if exists (
    select 1 from public.login_attempts
    where email = v_email and success = false
      and attempt_time > now() - interval '5 seconds'
  ) then
    return;
  end if;
  insert into public.login_attempts (email, success, attempt_time)
  values (v_email, false, now());
end;
$$;

create or replace function public.record_login_success()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text := lower(trim(coalesce(auth.jwt() ->> 'email', '')));
begin
  if auth.uid() is null or v_email = '' then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  insert into public.login_attempts (email, success, attempt_time)
  values (v_email, true, now());
end;
$$;

revoke all on function public.record_login_failure(text) from public;
grant execute on function public.record_login_failure(text) to anon, authenticated;
revoke all on function public.record_login_success() from public, anon;
grant execute on function public.record_login_success() to authenticated;

-- 3. Fixed search_path for flagged functions (bodies unchanged).
do $$
declare f text;
begin
  foreach f in array array[
    'public.set_updated_at()',
    'public.log_disbursement_audit()',
    'public.guard_scholarship_capacity()',
    'public.guard_safety_report_evidence_delete()'
  ] loop
    if to_regprocedure(f) is not null then
      execute format('alter function %s set search_path = public', f);
    end if;
  end loop;
end $$;

commit;
