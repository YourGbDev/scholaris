-- Replace the real agency name DOST-SEI on the demo provider accounts and
-- their listings with a fictional one (owner decision, November 10, 2026).
--
-- 0045 renamed the ownerless demo scholarships. A live check on November 10
-- found the real name still in provider-created data:
--   * 4 demo provider accounts (two of them approved) whose organization is
--     "Department of Science and Technology - SEI", and their 2 approved
--     verification records;
--   * 12 live listings with a DOST provider: "DOST-SEI Undergraduate
--     Scholarship (RA 7687)", "DOST-SEI STEM Leadership Grant 2026", and 10
--     leftover automated-test listings ("DISPOSABLE ACCEPTANCE ...") from
--     "DOST-SEI Acceptance Provider".
-- None of their descriptions mention DOST. Rows are renamed in place, so
-- criteria, amounts, deadlines, verification status and applications stay
-- intact. The test listings stay live; the owner removes placeholders later.
-- Everything rolls back if any DOST name is left in these columns.

begin;

update public.scholarships
   set title = 'Bagwis Science Scholarship'
 where created_by is not null
   and title = 'DOST-SEI Undergraduate Scholarship (RA 7687)';

update public.scholarships
   set title = 'Bagwis STEM Leadership Grant 2026'
 where created_by is not null
   and title = 'DOST-SEI STEM Leadership Grant 2026';

update public.scholarships
   set provider = 'Bagwis Science Foundation'
 where provider in ('DOST-SEI', 'Department of Science and Technology - SEI');

update public.scholarships
   set provider = 'Bagwis Acceptance Test Provider'
 where provider = 'DOST-SEI Acceptance Provider';

update public.profiles
   set organization = 'Bagwis Science Foundation'
 where organization = 'Department of Science and Technology - SEI';

update public.provider_verifications
   set org_name = 'Bagwis Science Foundation'
 where org_name = 'Department of Science and Technology - SEI';

do $$
declare
  pattern constant text :=
    '(\mDOST\M|Science\s+and\s+Technology|Science\s+Education\s+Institute|\m7687\M)';
  leftover int;
begin
  select (select count(*) from public.scholarships
           where title ~* pattern or provider ~* pattern)
       + (select count(*) from public.profiles where organization ~* pattern)
       + (select count(*) from public.provider_verifications where org_name ~* pattern)
    into leftover;
  if leftover > 0 then
    raise exception '% rows still use a DOST name. Nothing changed.', leftover;
  end if;
end
$$;

commit;

-- What changed, for a read-through.
select 'scholarship' as kind, title as name, provider as detail
  from public.scholarships
 where provider in ('Bagwis Science Foundation', 'Bagwis Acceptance Test Provider')
union all
select 'account', organization, to_jsonb(p) ->> 'email'
  from public.profiles p
 where organization = 'Bagwis Science Foundation'
union all
select 'verification', org_name, status::text
  from public.provider_verifications
 where org_name = 'Bagwis Science Foundation'
 order by 1, 2;
