-- Follow-up to 0047: the real agency name DOST-SEI was still in text that
-- students or providers see (checked live, November 10, 2026):
--   * 2 decision remarks in application history ("... approved by DOST-SEI
--     Executive Director.");
--   * 1 notification naming the old "DOST-SEI STEM Leadership Grant 2026";
--   * 2 demo provider profiles: display name "DOST Scholarship Office" and
--     school "DOST-SEI".
-- Left as they are on purpose: the demo login email dost.provider@scholaris.ph
-- (changing it changes how that account signs in) and login/audit log
-- history, which records what happened at the time.

begin;

update public.application_status_history
   set remarks = replace(remarks, 'DOST-SEI', 'Bagwis Science Foundation')
 where remarks like '%DOST-SEI%';

update public.notifications
   set message = replace(message, 'DOST-SEI STEM Leadership Grant 2026',
                                  'Bagwis STEM Leadership Grant 2026')
 where message like '%DOST-SEI STEM Leadership Grant 2026%';

update public.profiles
   set full_name = 'Bagwis Scholarship Office'
 where full_name = 'DOST Scholarship Office';

update public.profiles
   set school = 'Bagwis Science Foundation'
 where school = 'DOST-SEI';

do $$
declare
  pattern constant text := '(\mDOST\M|Science\s+Education\s+Institute|\m7687\M)';
  leftover int;
begin
  select (select count(*) from public.application_status_history where remarks ~* pattern)
       + (select count(*) from public.notifications where message ~* pattern)
       + (select count(*) from public.profiles
           where full_name ~* pattern or school ~* pattern)
    into leftover;
  if leftover > 0 then
    raise exception '% rows still use a DOST name. Nothing changed.', leftover;
  end if;
end
$$;

commit;

select 'remark' as kind, remarks as value from public.application_status_history
 where remarks like '%Bagwis Science Foundation%'
union all
select 'notification', message from public.notifications
 where message like '%Bagwis STEM Leadership Grant 2026%'
union all
select 'profile', full_name || ' / ' || coalesce(school, '') from public.profiles
 where full_name = 'Bagwis Scholarship Office' or school = 'Bagwis Science Foundation';
