-- Verified-applicant scholarship reviews and the scoped student community
-- (Tracks 4 and 5 of docs/plans/2026-12-07-ecosystem-ai-implementation-plan.md).
--
-- Reviews (public.scholarship_reviews)
-- * Only an active student with a real, non-draft, non-withdrawn application
--   for the scholarship may review it, once. is_verified_scholar is computed
--   here (approved/awarded application), never taken from the client.
-- * Clients have no INSERT/UPDATE/DELETE grant; every write goes through a
--   SECURITY DEFINER RPC bound to auth.uid().
-- * Anonymity: the table itself is readable only by the author and active
--   platform admins, because student_id identifies the reviewer. Everyone
--   else reads published reviews through list_scholarship_reviews, which
--   returns no student or replier ids.
-- * scholarship_review_summary returns averages only once a scholarship has
--   at least five published reviews (fewer reviews could identify a reviewer
--   and are too few to be fair to the provider).
-- * Only the scholarship's owner (its organization's active org admin, or the
--   active individual owner), with an approved provider verification, may
--   post or replace the single public reply. Reviewers cannot reply.
-- * Only active platform admins (public.is_admin()) hide or restore reviews.
--
-- Community (public.community_posts)
-- * Text posts anchored to a curated topic and optionally a scholarship.
--   No direct messages exist anywhere in this schema.
-- * Every post starts 'pending' and is published only by an active platform
--   admin. is_verified_scholar is computed server-side.
-- * The table is readable only by the author and admins. The feed view
--   community_feed_posts exposes approved posts with a first-name label (or
--   'Scholar') and never any author id or profile field beyond that label.
--
-- Moderation and reply actions write an audit_logs entry in the same
-- transaction. No backfill. This file is local only until the designated
-- operator applies it.

begin;

set local lock_timeout = '5s';

-- ---------------------------------------------------------------------------
-- 1. Shared text validator
-- ---------------------------------------------------------------------------

-- Free text: no control characters other than tab, line feed and carriage
-- return (titles are checked separately for any control character).
create or replace function public.is_clean_multiline_text(p_text text)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select p_text is not null and p_text !~ '[\x01-\x08\x0B\x0C\x0E-\x1F\x7F]'
$$;

revoke all on function public.is_clean_multiline_text(text) from public, anon;
grant execute on function public.is_clean_multiline_text(text) to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Scholarship reviews
-- ---------------------------------------------------------------------------

create table if not exists public.scholarship_reviews (
  id uuid primary key default gen_random_uuid(),
  scholarship_id uuid not null references public.scholarships(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  clarity_rating smallint not null check (clarity_rating between 1 and 5),
  communication_rating smallint not null check (communication_rating between 1 and 5),
  process_rating smallint not null check (process_rating between 1 and 5),
  tip_text text check (tip_text is null or (
    char_length(tip_text) between 1 and 400
    and tip_text = btrim(tip_text)
    and public.is_clean_multiline_text(tip_text))),
  is_verified_scholar boolean not null default false,
  status text not null default 'published' check (status in ('published', 'hidden')),
  provider_reply text check (provider_reply is null or (
    char_length(provider_reply) between 1 and 400
    and provider_reply = btrim(provider_reply)
    and public.is_clean_multiline_text(provider_reply))),
  provider_replied_by uuid references public.profiles(id) on delete set null,
  provider_replied_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (scholarship_id, student_id),
  check ((provider_reply is null) = (provider_replied_at is null))
);

create index if not exists scholarship_reviews_scholarship_idx
  on public.scholarship_reviews (scholarship_id, status, created_at desc);
create index if not exists scholarship_reviews_student_idx
  on public.scholarship_reviews (student_id);

alter table public.scholarship_reviews enable row level security;
revoke all on public.scholarship_reviews from public, anon, authenticated;
grant select on public.scholarship_reviews to authenticated;

drop policy if exists scholarship_reviews_read on public.scholarship_reviews;
create policy scholarship_reviews_read on public.scholarship_reviews
  for select to authenticated using (
    student_id = (select auth.uid()) or public.is_admin()
  );

comment on table public.scholarship_reviews is
  'Verified-applicant reviews. Written only through submit/reply/moderate RPCs; read publicly via list_scholarship_reviews.';

-- 2a. Submit ---------------------------------------------------------------

create or replace function public.submit_scholarship_review(
  p_scholarship_id uuid,
  p_clarity integer,
  p_communication integer,
  p_process integer,
  p_tip_text text default null)
returns public.scholarship_reviews
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_tip text := nullif(btrim(coalesce(p_tip_text, '')), '');
  v_verified boolean;
  v_row public.scholarship_reviews;
begin
  if v_actor is null or not exists (
       select 1 from public.profiles p
       where p.id = v_actor and p.role = 'student' and p.status = 'active') then
    raise exception 'Only students can review scholarships.' using errcode = '42501';
  end if;
  if not exists (
       select 1 from public.applications a
       where a.user_id = v_actor and a.scholarship_id = p_scholarship_id
         and a.status in ('submitted', 'under_review', 'approved', 'awarded', 'rejected')) then
    raise exception 'You can review a scholarship after you submit an application to it.'
      using errcode = '42501';
  end if;
  if p_clarity is null or p_communication is null or p_process is null
     or p_clarity not between 1 and 5
     or p_communication not between 1 and 5
     or p_process not between 1 and 5 then
    raise exception 'Each rating must be from 1 to 5.' using errcode = '22023';
  end if;
  if v_tip is not null and (char_length(v_tip) > 400 or not public.is_clean_multiline_text(v_tip)) then
    raise exception 'Tips are limited to 400 characters of plain text.' using errcode = '22023';
  end if;

  v_verified := exists (
    select 1 from public.applications a
    where a.user_id = v_actor and a.scholarship_id = p_scholarship_id
      and a.status in ('approved', 'awarded'));

  insert into public.scholarship_reviews (
    scholarship_id, student_id, clarity_rating, communication_rating,
    process_rating, tip_text, is_verified_scholar)
  values (p_scholarship_id, v_actor, p_clarity, p_communication,
    p_process, v_tip, v_verified)
  on conflict (scholarship_id, student_id) do nothing
  returning * into v_row;

  if v_row.id is null then
    raise exception 'You have already reviewed this scholarship.' using errcode = '23505';
  end if;
  return v_row;
end;
$$;

revoke all on function public.submit_scholarship_review(uuid, integer, integer, integer, text) from public, anon;
grant execute on function public.submit_scholarship_review(uuid, integer, integer, integer, text) to authenticated;

-- 2b. Owner reply ----------------------------------------------------------

-- True when the caller owns the scholarship: the active org admin of the
-- owning organization, or the active individual owner; in both cases the
-- owner's provider verification must be approved. Reviewers are excluded.
create or replace function public.is_scholarship_owner(p_scholarship_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.scholarships s
    join public.profiles o on o.id = s.created_by
    where s.id = p_scholarship_id
      and auth.uid() is not null
      and (
        public.organization_role(s.created_by) is not distinct from 'org_admin'
        or (s.created_by = auth.uid() and o.role = 'provider'
            and o.provider_type = 'individual' and o.status = 'active'))
      and exists (select 1 from public.provider_verifications v
                  where v.user_id = s.created_by and v.status = 'approved'))
$$;

revoke all on function public.is_scholarship_owner(uuid) from public, anon;
grant execute on function public.is_scholarship_owner(uuid) to authenticated;

create or replace function public.reply_to_scholarship_review(p_review_id uuid, p_reply text)
returns public.scholarship_reviews
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_reply text := nullif(btrim(coalesce(p_reply, '')), '');
  v_review public.scholarship_reviews;
begin
  select * into v_review from public.scholarship_reviews r
   where r.id = p_review_id for update;
  if v_actor is null or v_review.id is null
     or public.is_scholarship_owner(v_review.scholarship_id) is not true then
    raise exception 'You cannot reply to this review.' using errcode = '42501';
  end if;
  if v_review.status <> 'published' then
    raise exception 'This review is not published.' using errcode = '22023';
  end if;
  if v_reply is null then
    raise exception 'Write a reply first.' using errcode = '22023';
  end if;
  if char_length(v_reply) > 400 or not public.is_clean_multiline_text(v_reply) then
    raise exception 'Replies are limited to 400 characters of plain text.' using errcode = '22023';
  end if;

  update public.scholarship_reviews r
     set provider_reply = v_reply,
         provider_replied_by = v_actor,
         provider_replied_at = now(),
         updated_at = now()
   where r.id = p_review_id
  returning * into v_review;

  insert into public.audit_logs (actor_id, actor_role, action, target_type, target_id, details)
  values (v_actor, 'provider', 'SCHOLARSHIP_REVIEW_REPLIED', 'scholarship_review',
    p_review_id::text, jsonb_build_object('scholarship_id', v_review.scholarship_id));

  return v_review;
end;
$$;

revoke all on function public.reply_to_scholarship_review(uuid, text) from public, anon;
grant execute on function public.reply_to_scholarship_review(uuid, text) to authenticated;

-- 2c. Admin moderation -----------------------------------------------------

create or replace function public.moderate_scholarship_review(p_review_id uuid, p_status text)
returns public.scholarship_reviews
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_review public.scholarship_reviews;
begin
  if v_actor is null or public.is_admin() is not true then
    raise exception 'Only administrators can moderate reviews.' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('published', 'hidden') then
    raise exception 'Choose published or hidden.' using errcode = '22023';
  end if;

  update public.scholarship_reviews r
     set status = p_status, updated_at = now()
   where r.id = p_review_id
  returning * into v_review;
  if v_review.id is null then
    raise exception 'Review not found.' using errcode = 'P0002';
  end if;

  insert into public.audit_logs (actor_id, actor_role, action, target_type, target_id, details)
  values (v_actor, 'admin', 'SCHOLARSHIP_REVIEW_MODERATED', 'scholarship_review',
    p_review_id::text, jsonb_build_object('status', p_status,
      'scholarship_id', v_review.scholarship_id));

  return v_review;
end;
$$;

revoke all on function public.moderate_scholarship_review(uuid, text) from public, anon;
grant execute on function public.moderate_scholarship_review(uuid, text) to authenticated;

-- 2d. Public, anonymous reads ----------------------------------------------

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
  order by r.created_at desc, r.id
  limit 200
$$;

revoke all on function public.list_scholarship_reviews(uuid) from public, anon;
grant execute on function public.list_scholarship_reviews(uuid) to authenticated;

create or replace function public.scholarship_review_summary(p_scholarship_id uuid)
returns table (
  review_count integer, verified_count integer,
  avg_clarity numeric, avg_communication numeric, avg_process numeric, avg_overall numeric)
language sql
stable
security definer
set search_path = ''
as $$
  with published as (
    select r.* from public.scholarship_reviews r
    where auth.uid() is not null
      and r.scholarship_id = p_scholarship_id and r.status = 'published'
  ), agg as (
    select count(*)::integer as n,
      count(*) filter (where is_verified_scholar)::integer as v,
      avg(clarity_rating) as c, avg(communication_rating) as m, avg(process_rating) as p,
      avg((clarity_rating + communication_rating + process_rating) / 3.0) as o
    from published
  )
  select n, v,
    case when n >= 5 then round(c, 2) end,
    case when n >= 5 then round(m, 2) end,
    case when n >= 5 then round(p, 2) end,
    case when n >= 5 then round(o, 2) end
  from agg
$$;

revoke all on function public.scholarship_review_summary(uuid) from public, anon;
grant execute on function public.scholarship_review_summary(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Community posts
-- ---------------------------------------------------------------------------

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  scholarship_id uuid references public.scholarships(id) on delete set null,
  topic text not null check (topic in
    ('dost', 'ched', 'ormoc_lgu', 'document_guides', 'interview_tips', 'general')),
  title text not null check (
    char_length(title) between 3 and 120 and title = btrim(title) and title !~ '[[:cntrl:]]'),
  body text not null check (
    char_length(body) between 10 and 1000 and body = btrim(body)
    and public.is_clean_multiline_text(body)),
  is_verified_scholar boolean not null default false,
  moderation_status text not null default 'pending'
    check (moderation_status in ('pending', 'approved', 'rejected')),
  moderated_by uuid references public.profiles(id) on delete set null,
  moderated_at timestamptz,
  moderation_note text check (moderation_note is null or (
    char_length(moderation_note) between 1 and 280
    and public.is_clean_multiline_text(moderation_note))),
  created_at timestamptz not null default now()
);

create index if not exists community_posts_feed_idx
  on public.community_posts (moderation_status, topic, created_at desc);
create index if not exists community_posts_author_idx
  on public.community_posts (author_id, created_at desc);
create index if not exists community_posts_scholarship_idx
  on public.community_posts (scholarship_id) where scholarship_id is not null;

alter table public.community_posts enable row level security;
revoke all on public.community_posts from public, anon, authenticated;
grant select on public.community_posts to authenticated;

drop policy if exists community_posts_read on public.community_posts;
create policy community_posts_read on public.community_posts
  for select to authenticated using (
    author_id = (select auth.uid()) or public.is_admin()
  );

comment on table public.community_posts is
  'Moderated student tips and experiences. Written only through create/moderate RPCs; read publicly via community_feed_posts.';

create or replace function public.create_community_post(
  p_topic text, p_title text, p_body text, p_scholarship_id uuid default null)
returns public.community_posts
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_title text := btrim(coalesce(p_title, ''));
  v_body text := btrim(coalesce(p_body, ''));
  v_verified boolean;
  v_row public.community_posts;
begin
  -- Lock the author's profile so the daily cap is checked consistently.
  perform 1 from public.profiles p
   where p.id = v_actor and p.role = 'student' and p.status = 'active'
   for update;
  if v_actor is null or not found then
    raise exception 'Only students can post in the community.' using errcode = '42501';
  end if;
  if p_topic is null or p_topic not in
     ('dost', 'ched', 'ormoc_lgu', 'document_guides', 'interview_tips', 'general') then
    raise exception 'Choose a community topic.' using errcode = '22023';
  end if;
  if char_length(v_title) not between 3 and 120 or v_title ~ '[[:cntrl:]]' then
    raise exception 'Titles need 3 to 120 characters on one line.' using errcode = '22023';
  end if;
  if char_length(v_body) not between 10 and 1000 or not public.is_clean_multiline_text(v_body) then
    raise exception 'Posts need 10 to 1000 characters of plain text.' using errcode = '22023';
  end if;
  if p_scholarship_id is not null
     and not exists (select 1 from public.scholarships s where s.id = p_scholarship_id) then
    raise exception 'Scholarship not found.' using errcode = '22023';
  end if;
  if (select count(*) from public.community_posts c
      where c.author_id = v_actor and c.created_at > now() - interval '1 day') >= 10 then
    raise exception 'You have reached today''s post limit. Try again tomorrow.'
      using errcode = '54000';
  end if;

  v_verified := exists (
    select 1 from public.applications a
    where a.user_id = v_actor and a.status in ('approved', 'awarded')
      and (p_scholarship_id is null or a.scholarship_id = p_scholarship_id));

  insert into public.community_posts (
    author_id, scholarship_id, topic, title, body, is_verified_scholar, moderation_status)
  values (v_actor, p_scholarship_id, p_topic, v_title, v_body, v_verified, 'pending')
  returning * into v_row;
  return v_row;
end;
$$;

revoke all on function public.create_community_post(text, text, text, uuid) from public, anon;
grant execute on function public.create_community_post(text, text, text, uuid) to authenticated;

create or replace function public.moderate_community_post(
  p_post_id uuid, p_status text, p_note text default null)
returns public.community_posts
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_row public.community_posts;
begin
  if v_actor is null or public.is_admin() is not true then
    raise exception 'Only administrators can moderate posts.' using errcode = '42501';
  end if;
  if p_status is null or p_status not in ('approved', 'rejected') then
    raise exception 'Choose approved or rejected.' using errcode = '22023';
  end if;
  if v_note is not null and (char_length(v_note) > 280 or not public.is_clean_multiline_text(v_note)) then
    raise exception 'Moderation notes are limited to 280 characters.' using errcode = '22023';
  end if;

  update public.community_posts c
     set moderation_status = p_status,
         moderated_by = v_actor,
         moderated_at = now(),
         moderation_note = v_note
   where c.id = p_post_id
  returning * into v_row;
  if v_row.id is null then
    raise exception 'Post not found.' using errcode = 'P0002';
  end if;

  insert into public.audit_logs (actor_id, actor_role, action, target_type, target_id, details)
  values (v_actor, 'admin', 'COMMUNITY_POST_MODERATED', 'community_post',
    p_post_id::text, jsonb_build_object('status', p_status));

  return v_row;
end;
$$;

revoke all on function public.moderate_community_post(uuid, text, text) from public, anon;
grant execute on function public.moderate_community_post(uuid, text, text) to authenticated;

-- Privacy-safe feed: approved posts by active authors, with only a first-name
-- label. Owned by the migration role so it can read the label without
-- granting clients any access to profiles or the posts table.
create or replace view public.community_feed_posts with (security_barrier = true) as
select c.id, c.scholarship_id, s.title as scholarship_title, c.topic, c.title, c.body,
  c.is_verified_scholar,
  coalesce(nullif(left(split_part(btrim(coalesce(p.full_name, '')), ' ', 1), 40), ''),
    'Scholar') as author_label,
  c.created_at,
  c.author_id = auth.uid() as is_mine
from public.community_posts c
join public.profiles p on p.id = c.author_id
left join public.scholarships s on s.id = c.scholarship_id
where auth.uid() is not null
  and c.moderation_status = 'approved'
  and p.status = 'active';

revoke all on public.community_feed_posts from public, anon, authenticated;
grant select on public.community_feed_posts to authenticated;

comment on view public.community_feed_posts is
  'Approved community posts with a first-name author label only. No ids or other profile fields.';

commit;
