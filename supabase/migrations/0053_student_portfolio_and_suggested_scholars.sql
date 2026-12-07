-- Student academic & portfolio showcase + Suggested Scholars (Tracks 2 and 3
-- of docs/plans/2026-12-07-ecosystem-ai-implementation-plan.md).
--
-- * Optional showcase columns on profiles: bio, portfolio_links,
--   showcase_items. Shape and https-only URLs are enforced by CHECK
--   constraints backed by immutable validators, so a client cannot store
--   javascript:, http:, or credential-bearing links.
-- * discoverable_by_sponsors (default false) is an explicit opt-in. RA 10173:
--   only students whose stored birth date proves they are 18 or older may opt
--   in. A NULL birth date fails closed. If a later edit makes the profile a
--   minor (or clears the birth date, or the role stops being student), the
--   flag is reset to false automatically.
-- * provider_applicant_profiles gains ONLY bio, portfolio_links and
--   showcase_items. Its row filter (admin, or a submitted non-draft,
--   non-withdrawn application the caller may review) is unchanged.
--   get_applicant_profile keeps its exact return shape but now names its
--   columns, because `select *` would break once the view grows.
-- * suggested_scholars_for_scholarship: verified providers who can review an
--   active, open scholarship see opted-in adult students who have not applied
--   and were never invited. Returned columns are academic/showcase only; the
--   filter uses only non-sensitive criteria (year level, course, region,
--   eligible schools). Income, disability and indigenous status are never
--   used or returned, so inclusion in the list reveals none of them.
-- * scholarship_invitations: written only through invite_scholar_to_scholarship
--   (owners: org admins and verified individual owners) and
--   respond_to_scholarship_invitation (the invited student). The invitation
--   row is the immutable record of who invited whom and when; clients have no
--   INSERT/UPDATE/DELETE grant. One invitation per student per scholarship
--   (a declined invitation is never re-sent), plus a per-inviter daily cap.
--
-- No backfill. Every existing row gets empty showcase data and opt-in false.

begin;
set local lock_timeout = '5s';

-- ---------------------------------------------------------------------------
-- 1. Validators (immutable, usable in CHECK constraints)
-- ---------------------------------------------------------------------------

-- https:// only, no whitespace/control characters, no userinfo (user@host),
-- a dotted host, at most 300 characters.
create or replace function public.is_safe_https_url(p_url text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_url is not null
    and char_length(p_url) between 12 and 300
    and p_url !~ '[[:space:][:cntrl:]<>"\\]'
    and p_url ~ '^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+(:[0-9]{1,5})?([/?#].*)?$'
$$;

create or replace function public.is_valid_portfolio_links(p_links jsonb)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  item jsonb;
  label text;
begin
  if p_links is null or jsonb_typeof(p_links) <> 'array' then return false; end if;
  if jsonb_array_length(p_links) > 8 then return false; end if;
  for item in select value from jsonb_array_elements(p_links) loop
    if jsonb_typeof(item) <> 'object' then return false; end if;
    if exists (select 1 from jsonb_object_keys(item) k where k not in ('label', 'url')) then
      return false;
    end if;
    if jsonb_typeof(item -> 'label') is distinct from 'string'
       or jsonb_typeof(item -> 'url') is distinct from 'string' then
      return false;
    end if;
    label := item ->> 'label';
    if char_length(btrim(label)) not between 1 and 40 or label ~ '[[:cntrl:]]' then
      return false;
    end if;
    if not public.is_safe_https_url(item ->> 'url') then return false; end if;
  end loop;
  return true;
end;
$$;

create or replace function public.is_valid_showcase_items(p_items jsonb)
returns boolean
language plpgsql
immutable
set search_path = ''
as $$
declare
  item jsonb;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' then return false; end if;
  if jsonb_array_length(p_items) > 12 then return false; end if;
  for item in select value from jsonb_array_elements(p_items) loop
    if jsonb_typeof(item) <> 'object' then return false; end if;
    if exists (select 1 from jsonb_object_keys(item) k
               where k not in ('type', 'title', 'subtitle', 'period', 'url')) then
      return false;
    end if;
    if (item ->> 'type') is null
       or jsonb_typeof(item -> 'type') <> 'string'
       or (item ->> 'type') not in ('project', 'achievement', 'organization') then
      return false;
    end if;
    if jsonb_typeof(item -> 'title') is distinct from 'string'
       or char_length(btrim(item ->> 'title')) not between 1 and 80
       or (item ->> 'title') ~ '[[:cntrl:]]' then
      return false;
    end if;
    if item ? 'subtitle' and jsonb_typeof(item -> 'subtitle') <> 'null' and (
         jsonb_typeof(item -> 'subtitle') <> 'string'
         or char_length(item ->> 'subtitle') > 120
         or (item ->> 'subtitle') ~ '[[:cntrl:]]') then
      return false;
    end if;
    if item ? 'period' and jsonb_typeof(item -> 'period') <> 'null' and (
         jsonb_typeof(item -> 'period') <> 'string'
         or char_length(item ->> 'period') > 40
         or (item ->> 'period') ~ '[[:cntrl:]]') then
      return false;
    end if;
    if item ? 'url' and jsonb_typeof(item -> 'url') <> 'null' and (
         jsonb_typeof(item -> 'url') <> 'string'
         or not public.is_safe_https_url(item ->> 'url')) then
      return false;
    end if;
  end loop;
  return true;
end;
$$;

revoke all on function public.is_safe_https_url(text) from public, anon;
revoke all on function public.is_valid_portfolio_links(jsonb) from public, anon;
revoke all on function public.is_valid_showcase_items(jsonb) from public, anon;
grant execute on function public.is_safe_https_url(text) to authenticated;
grant execute on function public.is_valid_portfolio_links(jsonb) to authenticated;
grant execute on function public.is_valid_showcase_items(jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Showcase columns and opt-in flag
-- ---------------------------------------------------------------------------

alter table public.profiles add column if not exists bio text;
alter table public.profiles add column if not exists portfolio_links jsonb not null default '[]'::jsonb;
alter table public.profiles add column if not exists showcase_items jsonb not null default '[]'::jsonb;
alter table public.profiles add column if not exists discoverable_by_sponsors boolean not null default false;

alter table public.profiles add constraint profiles_bio_length
  check (bio is null or (char_length(bio) <= 280 and bio !~ '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]'));
alter table public.profiles add constraint profiles_portfolio_links_valid
  check (public.is_valid_portfolio_links(portfolio_links));
alter table public.profiles add constraint profiles_showcase_items_valid
  check (public.is_valid_showcase_items(showcase_items));

comment on column public.profiles.bio is
  'Optional short aspiration/bio (<= 280 chars). Shown to reviewing providers and, if opted in, to verified sponsors.';
comment on column public.profiles.portfolio_links is
  'Optional array of {label, url} (https only, max 8).';
comment on column public.profiles.showcase_items is
  'Optional array of {type: project|achievement|organization, title, subtitle, period, url} (max 12).';
comment on column public.profiles.discoverable_by_sponsors is
  'Explicit opt-in to Suggested Scholars. Adults (birth_date proves 18+) students only; reset automatically otherwise.';

-- ---------------------------------------------------------------------------
-- 3. RA 10173 minor protection for the opt-in
-- ---------------------------------------------------------------------------

create or replace function public.is_adult_birth_date(p_birth_date date)
returns boolean
language sql
stable
set search_path = ''
as $$
  select p_birth_date is not null
    and p_birth_date <= (current_date - interval '18 years')::date
$$;
revoke all on function public.is_adult_birth_date(date) from public, anon;
grant execute on function public.is_adult_birth_date(date) to authenticated;

create or replace function public.guard_sponsor_discoverability()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  eligible boolean := public.is_adult_birth_date(new.birth_date)
    and new.role is not distinct from 'student';
  newly_enabled boolean := new.discoverable_by_sponsors is true
    and (tg_op = 'INSERT' or old.discoverable_by_sponsors is not true);
begin
  if new.discoverable_by_sponsors is true and not eligible then
    if newly_enabled then
      raise exception 'Only students aged 18 or older can be discoverable by sponsors.'
        using errcode = '42501', hint = 'discoverability_requires_adult_student';
    end if;
    -- Previously opted in, but an edit made the profile ineligible
    -- (birth date cleared or now under 18, or role changed): fail safe.
    new.discoverable_by_sponsors := false;
  end if;
  return new;
end;
$$;
revoke all on function public.guard_sponsor_discoverability() from public, anon, authenticated;

drop trigger if exists guard_sponsor_discoverability on public.profiles;
create trigger guard_sponsor_discoverability
  before insert or update on public.profiles
  for each row execute function public.guard_sponsor_discoverability();

-- ---------------------------------------------------------------------------
-- 4. Provider applicant view: add ONLY the three showcase columns
-- ---------------------------------------------------------------------------

-- Same columns, order and row filter as 0024 (re-created by 0028); the three
-- showcase columns are appended. CREATE OR REPLACE keeps the existing grants.
create or replace view public.provider_applicant_profiles with (security_barrier = true) as
select p.id, p.full_name, p.school, p.course, p.year_level, p.gpa, p.region,
  p.province, p.city_municipality, p.setup_complete, p.monthly_family_income,
  p.bio, p.portfolio_links, p.showcase_items
from public.profiles p where public.is_admin() or exists (
  select 1 from public.applications a where a.user_id = p.id
    and a.status not in ('draft', 'withdrawn') and public.can_review_scholarship(a.scholarship_id));

-- Unchanged signature and result; explicit columns instead of `select *`.
create or replace function public.get_applicant_profile(p_user_id uuid)
returns table (id uuid, full_name text, school text, course text, year_level int,
  gpa numeric, region text, province text, city_municipality text, setup_complete boolean, monthly_family_income numeric)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name, p.school, p.course, p.year_level, p.gpa, p.region,
    p.province, p.city_municipality, p.setup_complete, p.monthly_family_income
  from public.provider_applicant_profiles p where p.id = p_user_id
$$;

-- ---------------------------------------------------------------------------
-- 5. Scouting authority
-- ---------------------------------------------------------------------------

-- 'owner' (org admin of the owning organization, or the verified individual
-- owner), 'reviewer' (active org reviewer), or NULL. NULL as well unless the
-- scholarship is active, still accepting applications (deadline today or
-- later, matching the application insert boundary) and its owner's provider
-- verification is approved.
create or replace function public.scholarship_scouting_role(p_scholarship_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when public.organization_role(s.created_by) = 'org_admin' then 'owner'
    when public.organization_role(s.created_by) = 'reviewer' then 'reviewer'
    when s.created_by = auth.uid()
      and o.role = 'provider' and o.provider_type = 'individual' and o.status = 'active'
      then 'owner'
  end
  from public.scholarships s
  join public.profiles o on o.id = s.created_by
  where s.id = p_scholarship_id
    and auth.uid() is not null
    and s.is_active is true
    and s.deadline >= current_date
    and exists (select 1 from public.provider_verifications v
                where v.user_id = s.created_by and v.status = 'approved')
$$;
revoke all on function public.scholarship_scouting_role(uuid) from public, anon;
grant execute on function public.scholarship_scouting_role(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 6. Invitations
-- ---------------------------------------------------------------------------

create table if not exists public.scholarship_invitations (
  id uuid primary key default gen_random_uuid(),
  scholarship_id uuid not null references public.scholarships(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  invited_by uuid not null references public.profiles(id),
  message text check (message is null or char_length(message) between 1 and 280),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check ((status = 'pending') = (responded_at is null))
);

create unique index if not exists scholarship_invitations_one_pending
  on public.scholarship_invitations (scholarship_id, student_id)
  where status = 'pending';
create index if not exists scholarship_invitations_student_idx
  on public.scholarship_invitations (student_id, created_at desc);
create index if not exists scholarship_invitations_inviter_idx
  on public.scholarship_invitations (invited_by, created_at desc);

alter table public.scholarship_invitations enable row level security;
revoke all on public.scholarship_invitations from public, anon, authenticated;
grant select on public.scholarship_invitations to authenticated;

drop policy if exists scholarship_invitations_read on public.scholarship_invitations;
create policy scholarship_invitations_read on public.scholarship_invitations
  for select to authenticated using (
    student_id = (select auth.uid())
    or public.is_admin()
    or public.can_review_scholarship(scholarship_id)
  );

comment on table public.scholarship_invitations is
  'Official "Invite to apply" records. Written only by invite_scholar_to_scholarship and respond_to_scholarship_invitation.';

-- ---------------------------------------------------------------------------
-- 7. Suggested scholars (privacy-safe reverse matching candidates)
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

-- ---------------------------------------------------------------------------
-- 8. Invite and respond
-- ---------------------------------------------------------------------------

create or replace function public.invite_scholar_to_scholarship(
  p_scholarship_id uuid, p_student_id uuid, p_message text default null)
returns public.scholarship_invitations
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_message text := nullif(btrim(coalesce(p_message, '')), '');
  v_title text;
  v_row public.scholarship_invitations;
begin
  if v_actor is null or public.scholarship_scouting_role(p_scholarship_id) is distinct from 'owner' then
    raise exception 'You cannot send invitations for this scholarship.' using errcode = '42501';
  end if;
  if char_length(v_message) > 280 then
    raise exception 'Invitation messages are limited to 280 characters.' using errcode = '22023';
  end if;
  -- Serialize invitations to the same student so the checks below and the
  -- insert see one consistent state.
  perform 1 from public.profiles p
   where p.id = p_student_id
     and p.role = 'student' and p.status = 'active'
     and p.discoverable_by_sponsors is true
     and public.is_adult_birth_date(p.birth_date)
   for update;
  if not found then
    raise exception 'This student is not available for invitations.' using errcode = '42501';
  end if;
  if exists (select 1 from public.applications a
             where a.user_id = p_student_id and a.scholarship_id = p_scholarship_id
               and a.status <> 'withdrawn') then
    raise exception 'This student has already applied to this scholarship.' using errcode = '23505';
  end if;
  if exists (select 1 from public.scholarship_invitations i
             where i.student_id = p_student_id and i.scholarship_id = p_scholarship_id) then
    raise exception 'This student was already invited to this scholarship.' using errcode = '23505';
  end if;
  if (select count(*) from public.scholarship_invitations i
      where i.invited_by = v_actor and i.created_at > now() - interval '24 hours') >= 50 then
    raise exception 'Daily invitation limit reached. Try again tomorrow.' using errcode = '54000';
  end if;

  begin
    insert into public.scholarship_invitations(scholarship_id, student_id, invited_by, message)
    values (p_scholarship_id, p_student_id, v_actor, v_message)
    returning * into v_row;
  exception when unique_violation then
    raise exception 'This student was already invited to this scholarship.' using errcode = '23505';
  end;

  select s.title into v_title from public.scholarships s where s.id = p_scholarship_id;
  insert into public.notifications(user_id, title, message, target_id, type)
  values (p_student_id, 'You''re invited to apply',
    coalesce(v_title, 'A scholarship') || ' invited you to apply. Open the invitation to view the scholarship and decide.',
    p_scholarship_id::text, 'scholarship_invitation');
  return v_row;
end;
$$;
revoke all on function public.invite_scholar_to_scholarship(uuid, uuid, text) from public, anon;
grant execute on function public.invite_scholar_to_scholarship(uuid, uuid, text) to authenticated;

create or replace function public.respond_to_scholarship_invitation(
  p_invitation_id uuid, p_status text)
returns public.scholarship_invitations
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_row public.scholarship_invitations;
begin
  if p_status is null or p_status not in ('accepted', 'declined') then
    raise exception 'Choose accept or decline.' using errcode = '22023';
  end if;
  select * into v_row from public.scholarship_invitations i
   where i.id = p_invitation_id for update;
  if not found or auth.uid() is null or v_row.student_id is distinct from auth.uid() then
    raise exception 'Invitation unavailable.' using errcode = '42501';
  end if;
  if v_row.status <> 'pending' then
    raise exception 'This invitation was already answered.' using errcode = '40001';
  end if;
  update public.scholarship_invitations i
     set status = p_status, responded_at = now()
   where i.id = p_invitation_id
  returning * into v_row;
  return v_row;
end;
$$;
revoke all on function public.respond_to_scholarship_invitation(uuid, text) from public, anon;
grant execute on function public.respond_to_scholarship_invitation(uuid, text) to authenticated;

commit;
