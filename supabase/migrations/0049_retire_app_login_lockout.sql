-- Close the shared login lockout (owner decision, November 10, 2026).
--
-- The app reported failed logins to the server (record_login_failure) and
-- read a shared lockout from it (get_login_lockout_status). Anyone could
-- report fake failures for another person's email and lock them out of the
-- app on every device (0043 slowed that to one report per 5 seconds; three
-- reports = 5 minutes, five = an hour). The lockout was also only enforced
-- inside the app, so it did little against password guessing: that is
-- stopped by Supabase Auth itself (Turnstile CAPTCHA enforced server-side on
-- every sign-in, plus per-IP rate limits). A real server-side lockout (the
-- Password Verification Attempt hook) needs the Team plan.
--
-- The app keeps its per-device lockout (3 wrong passwords on a phone pause
-- sign-in on that phone), which nobody else can trigger. Clients can no
-- longer report failures or read lockout status. Successful sign-ins are
-- still recorded (record_login_success, own email only) for the admin view.

begin;

revoke all on function public.record_login_failure(text) from public, anon, authenticated;
revoke all on function public.get_login_lockout_status(text) from public, anon, authenticated;

-- Nobody stays locked out from earlier fake or real failures.
delete from public.login_attempts
 where success = false
   and attempt_time > now() - interval '2 hours';

commit;

-- Check: both should be false.
select has_function_privilege('anon', 'public.record_login_failure(text)', 'execute') as anon_can_report_failure,
       has_function_privilege('anon', 'public.get_login_lockout_status(text)', 'execute') as anon_can_read_lockout;
