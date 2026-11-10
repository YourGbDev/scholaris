-- Senior high students, the basis of the entered grade, and recorded guardian
-- consent for students under 18 (owner-approved November 10, 2026).
--
-- * year_level keeps 1-5 for college and adds 11 and 12 for senior high.
--   SHS students store their strand in the existing `course` column so the
--   current course matching and provider views keep working unchanged.
-- * gpa_basis says WHICH grades the student entered (for example an incoming
--   1st-year enters the Grade 12 final average, not college grades).
-- * guardian_* columns record the guardian's name, relationship and mobile
--   and when the student confirmed consent. This is recorded, not verified.
--   They are NOT added to provider_applicant_profiles or any provider RPC.
-- * Defense in depth: a student under 18 cannot store a family income until
--   guardian consent is recorded, and the consent time is set by the server.

begin;
set local lock_timeout = '5s';

alter table public.profiles add column if not exists gpa_basis text;
alter table public.profiles add column if not exists guardian_name text;
alter table public.profiles add column if not exists guardian_relationship text;
alter table public.profiles add column if not exists guardian_mobile text;
alter table public.profiles add column if not exists guardian_consent_at timestamptz;

alter table public.profiles add constraint profiles_gpa_basis_valid
  check (gpa_basis is null or gpa_basis in (
    'g10_final', 'g11_final', 'g12_final', 'shs_latest_term',
    'college_latest_term', 'college_cumulative'));

-- NOT VALID: existing rows are not rechecked; every new write is.
alter table public.profiles add constraint profiles_year_level_valid
  check (year_level is null or year_level between 1 and 5 or year_level in (11, 12))
  not valid;

alter table public.profiles add constraint profiles_guardian_fields_length
  check (coalesce(length(guardian_name), 0) <= 120
     and coalesce(length(guardian_relationship), 0) <= 40
     and coalesce(length(guardian_mobile), 0) <= 20);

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
  income_changed boolean := tg_op = 'INSERT'
    or new.monthly_family_income is distinct from old.monthly_family_income;
begin
  -- The server owns the consent timestamp; a client cannot backdate it.
  if consent_changed and new.guardian_consent_at is not null then
    if coalesce(trim(new.guardian_name), '') = ''
       or coalesce(trim(new.guardian_relationship), '') = ''
       or coalesce(trim(new.guardian_mobile), '') = '' then
      raise exception 'Guardian name, relationship and mobile are required for consent.';
    end if;
    new.guardian_consent_at := now();
  end if;

  if is_minor and income_changed and new.monthly_family_income is not null
     and new.guardian_consent_at is null then
    raise exception 'Guardian consent is required before a student under 18 shares family income.';
  end if;
  return new;
end;
$$;

drop trigger if exists guard_minor_guardian_consent on public.profiles;
create trigger guard_minor_guardian_consent
  before insert or update on public.profiles
  for each row execute function public.guard_minor_guardian_consent();

comment on column public.profiles.gpa_basis is
  'Which grades the student entered: g10_final, g11_final, g12_final, shs_latest_term, college_latest_term or college_cumulative.';
comment on column public.profiles.guardian_consent_at is
  'When the student recorded that their guardian agreed (server time). Recorded, not verified. Never exposed to providers.';

commit;
