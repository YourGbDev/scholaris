-- Ormoc City LGU pilot readiness (Track 6 of
-- docs/plans/2026-12-07-ecosystem-ai-implementation-plan.md).
--
-- * profiles.city_municipality already exists (0001). This migration adds
--   profiles.barangay and gives both residency columns the same rules:
--   optional, whitespace-trimmed/collapsed by a BEFORE trigger (blank becomes
--   NULL), at most 100 characters, no control characters.
-- * scholarships.required_cities / required_barangays: optional residency
--   restrictions. NULL or empty means "any". A BEFORE trigger trims entries,
--   drops blanks and case-insensitive duplicates, and stores an empty list as
--   NULL; a CHECK caps the list at 50 entries of at most 100 characters.
-- * provider_applicant_profiles gains ONLY barangay (city_municipality was
--   already exposed). Row filter, security_barrier and grants are unchanged.
--   get_applicant_profile keeps its explicit columns and exact return shape,
--   so it is not touched.
-- * suggested_scholars_for_scholarship additionally filters candidates by the
--   scholarship's required cities and barangays (case-insensitive, trimmed,
--   internal whitespace collapsed). Return shape is unchanged: residency is
--   used as a filter only and is never returned to scouting sponsors.
--
-- Matching note: barangay names repeat across cities (e.g. "Poblacion"), so
-- an LGU should set required_cities together with required_barangays. The two
-- restrictions are applied independently (AND).
--
-- The residency CHECK constraints on profiles are NOT VALID so legacy rows
-- cannot block the migration; every new insert/update is still checked (and
-- normalized by the trigger first). No backfill.

begin;
set local lock_timeout = '5s';

-- ---------------------------------------------------------------------------
-- 1. Normalization helpers
-- ---------------------------------------------------------------------------

-- Trim and collapse internal whitespace; blank becomes NULL. Case is kept.
create or replace function public.clean_place_name(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select nullif(btrim(regexp_replace(p_value, '[[:space:]]+', ' ', 'g')), '')
$$;

-- Comparison key: cleaned and lower-cased. NULL for blank input.
create or replace function public.place_name_key(p_value text)
returns text
language sql
immutable
set search_path = ''
as $$
  select lower(public.clean_place_name(p_value))
$$;

-- Cleaned, de-duplicated (case-insensitive, first spelling wins) list;
-- NULL when nothing is left.
create or replace function public.clean_place_list(p_values text[])
returns text[]
language sql
immutable
set search_path = ''
as $$
  select case when count(*) = 0 then null else array_agg(v order by first_pos) end
  from (
    select (array_agg(public.clean_place_name(x) order by ord))[1] as v, min(ord) as first_pos
    from unnest(p_values) with ordinality as u(x, ord)
    where public.clean_place_name(x) is not null
    group by public.place_name_key(x)
  ) d
$$;

create or replace function public.is_valid_place_name(p_value text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_value is null or (
    char_length(p_value) between 1 and 100
    and p_value = btrim(p_value)
    and p_value !~ '[[:cntrl:]]')
$$;

create or replace function public.is_valid_place_list(p_values text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_values is null or (
    cardinality(p_values) <= 50
    and array_position(p_values, null) is null
    and not exists (select 1 from unnest(p_values) x
                    where not public.is_valid_place_name(x)))
$$;

-- True when the restriction is unset or [p_value] matches one entry.
create or replace function public.place_matches(p_value text, p_allowed text[])
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_allowed is null or cardinality(p_allowed) = 0
    or exists (select 1 from unnest(p_allowed) a
               where public.place_name_key(a) = public.place_name_key(p_value))
$$;

revoke all on function public.clean_place_name(text) from public, anon;
revoke all on function public.place_name_key(text) from public, anon;
revoke all on function public.clean_place_list(text[]) from public, anon;
revoke all on function public.is_valid_place_name(text) from public, anon;
revoke all on function public.is_valid_place_list(text[]) from public, anon;
revoke all on function public.place_matches(text, text[]) from public, anon;
grant execute on function public.clean_place_name(text) to authenticated;
grant execute on function public.place_name_key(text) to authenticated;
grant execute on function public.clean_place_list(text[]) to authenticated;
grant execute on function public.is_valid_place_name(text) to authenticated;
grant execute on function public.is_valid_place_list(text[]) to authenticated;
grant execute on function public.place_matches(text, text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Student residency on profiles
-- ---------------------------------------------------------------------------

alter table public.profiles add column if not exists city_municipality text;
alter table public.profiles add column if not exists barangay text;

alter table public.profiles drop constraint if exists profiles_city_municipality_valid;
alter table public.profiles add constraint profiles_city_municipality_valid
  check (public.is_valid_place_name(city_municipality)) not valid;
alter table public.profiles drop constraint if exists profiles_barangay_valid;
alter table public.profiles add constraint profiles_barangay_valid
  check (public.is_valid_place_name(barangay)) not valid;

comment on column public.profiles.city_municipality is
  'Optional city/municipality of residence (trimmed, <= 100 chars). Visible to reviewing providers.';
comment on column public.profiles.barangay is
  'Optional barangay of residence (trimmed, <= 100 chars). Visible to reviewing providers for LGU residency programs.';

create or replace function public.normalize_profile_residency()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.city_municipality := public.clean_place_name(new.city_municipality);
  new.barangay := public.clean_place_name(new.barangay);
  return new;
end;
$$;
revoke all on function public.normalize_profile_residency() from public, anon, authenticated;

drop trigger if exists normalize_profile_residency on public.profiles;
-- Fires on every write (not only when these columns change) so a legacy row
-- with an untrimmed value is cleaned by its next unrelated update instead of
-- failing the CHECK.
create trigger normalize_profile_residency
  before insert or update on public.profiles
  for each row execute function public.normalize_profile_residency();

-- ---------------------------------------------------------------------------
-- 3. Residency restrictions on scholarships
-- ---------------------------------------------------------------------------

alter table public.scholarships add column if not exists required_cities text[];
alter table public.scholarships add column if not exists required_barangays text[];

alter table public.scholarships drop constraint if exists scholarships_required_cities_valid;
alter table public.scholarships add constraint scholarships_required_cities_valid
  check (public.is_valid_place_list(required_cities));
alter table public.scholarships drop constraint if exists scholarships_required_barangays_valid;
alter table public.scholarships add constraint scholarships_required_barangays_valid
  check (public.is_valid_place_list(required_barangays));

comment on column public.scholarships.required_cities is
  'Optional residency restriction: allowed cities/municipalities (case-insensitive). NULL = any city.';
comment on column public.scholarships.required_barangays is
  'Optional residency restriction: allowed barangays (case-insensitive). NULL = any barangay. Pair with required_cities.';

create or replace function public.normalize_scholarship_residency()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.required_cities := public.clean_place_list(new.required_cities);
  new.required_barangays := public.clean_place_list(new.required_barangays);
  return new;
end;
$$;
revoke all on function public.normalize_scholarship_residency() from public, anon, authenticated;

drop trigger if exists normalize_scholarship_residency on public.scholarships;
create trigger normalize_scholarship_residency
  before insert or update of required_cities, required_barangays on public.scholarships
  for each row execute function public.normalize_scholarship_residency();

-- ---------------------------------------------------------------------------
-- 4. Provider applicant view: append ONLY barangay
-- ---------------------------------------------------------------------------

-- Same columns, order and row filter as 0053; barangay is appended.
-- CREATE OR REPLACE keeps the existing grants.
create or replace view public.provider_applicant_profiles with (security_barrier = true) as
select p.id, p.full_name, p.school, p.course, p.year_level, p.gpa, p.region,
  p.province, p.city_municipality, p.setup_complete, p.monthly_family_income,
  p.bio, p.portfolio_links, p.showcase_items, p.barangay
from public.profiles p where public.is_admin() or exists (
  select 1 from public.applications a where a.user_id = p.id
    and a.status not in ('draft', 'withdrawn') and public.can_review_scholarship(a.scholarship_id));

-- ---------------------------------------------------------------------------
-- 5. Suggested scholars: residency filter (same signature and return shape)
-- ---------------------------------------------------------------------------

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
  if auth.uid() is null or public.scholarship_scouting_role(p_scholarship_id) is null then
    raise exception 'Suggested scholars are unavailable for this scholarship.'
      using errcode = '42501';
  end if;
  select * into s from public.scholarships where scholarships.id = p_scholarship_id;

  return query
  select p.id, p.full_name, p.school, p.course, p.year_level::int,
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

commit;
