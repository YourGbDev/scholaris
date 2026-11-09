-- =============================================================================
-- Migration 0041: application_verifications
-- A reviewer (org evaluator, org admin, or individual provider) records that
-- they checked an applicant's declared income or a supporting document. Each
-- record keeps who verified it and when. Removing a verification revokes it
-- (revoked_by / revoked_at) instead of deleting, so the history is kept.
-- Writes go only through set_application_verification(); reads through RLS or
-- get_application_verifications(), which adds the verifier's name.
-- Apply after 0040.
-- =============================================================================
begin;

create table public.application_verifications (
  id             uuid        primary key default gen_random_uuid(),
  application_id uuid        not null references public.applications(id) on delete cascade,
  item_kind      text        not null check (item_kind in ('document', 'income')),
  document_id    uuid        references public.application_documents(id) on delete cascade,
  verified_by    uuid        not null references public.profiles(id),
  verified_at    timestamptz not null default now(),
  note           text        check (note is null or char_length(note) <= 500),
  revoked_by     uuid        references public.profiles(id),
  revoked_at     timestamptz,
  check ((item_kind = 'document') = (document_id is not null)),
  check ((revoked_by is null) = (revoked_at is null))
);

-- At most one active verification per item.
create unique index application_verifications_one_active
  on public.application_verifications (
    application_id,
    item_kind,
    coalesce(document_id, '00000000-0000-0000-0000-000000000000'::uuid)
  )
  where revoked_at is null;

create index idx_application_verifications_app_id
  on public.application_verifications (application_id);

alter table public.application_verifications enable row level security;
revoke all on public.application_verifications from public, anon, authenticated;
grant select on public.application_verifications to authenticated;

-- Reviewers of the scholarship (and admins) can read; students cannot yet.
create policy verification_reviewer_read on public.application_verifications
  for select to authenticated using (
    public.is_admin() or exists (
      select 1 from public.applications a
      where a.id = application_id
        and a.status not in ('draft', 'withdrawn')
        and public.can_review_scholarship(a.scholarship_id)
    )
  );

-- Active verifications for one application, with the verifier's name.
create function public.get_application_verifications(p_application_id uuid)
returns table (
  id uuid,
  item_kind text,
  document_id uuid,
  verified_by uuid,
  verifier_name text,
  verified_at timestamptz,
  note text
)
language sql stable security definer set search_path = '' as $$
  select v.id, v.item_kind, v.document_id, v.verified_by, p.full_name,
         v.verified_at, v.note
  from public.application_verifications v
  join public.applications a on a.id = v.application_id
  left join public.profiles p on p.id = v.verified_by
  where v.application_id = p_application_id
    and v.revoked_at is null
    and (
      public.is_admin()
      or (a.status not in ('draft', 'withdrawn')
          and public.can_review_scholarship(a.scholarship_id))
    )
  order by v.verified_at
$$;
revoke all on function public.get_application_verifications(uuid) from public, anon;
grant execute on function public.get_application_verifications(uuid) to authenticated;

-- Mark (p_verified = true) or unmark an item. Only people who can review the
-- scholarship (org admins, org reviewers, verified individual providers), never
-- the applicant, and only before a decision.
create function public.set_application_verification(
  p_application_id uuid,
  p_item_kind text,
  p_document_id uuid,
  p_verified boolean,
  p_note text default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  a public.applications;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_item_kind is null or p_item_kind not in ('document', 'income')
     or ((p_item_kind = 'document') <> (p_document_id is not null)) then
    raise exception 'Unsupported verification item';
  end if;
  if p_note is not null and char_length(p_note) > 500 then
    raise exception 'Verification note is too long';
  end if;

  select * into a from public.applications where id = p_application_id for update;
  if not found then
    raise exception 'Application unavailable' using errcode = '42501';
  end if;
  -- can_review_scholarship covers org admins, org reviewers and verified
  -- individual providers (0027); finance members are excluded.
  if not public.can_review_scholarship(a.scholarship_id)
     or a.user_id = auth.uid() then
    raise exception 'Application unavailable' using errcode = '42501';
  end if;
  if a.status not in ('submitted', 'under_review') then
    raise exception 'Verification is closed once a decision is recorded';
  end if;
  if p_item_kind = 'document' and not exists (
    select 1 from public.application_documents d
    where d.id = p_document_id and d.application_id = a.id
  ) then
    raise exception 'Document unavailable' using errcode = '42501';
  end if;

  if p_verified then
    insert into public.application_verifications
      (application_id, item_kind, document_id, verified_by, note)
    values (a.id, p_item_kind, p_document_id, auth.uid(), nullif(trim(p_note), ''))
    on conflict do nothing;
  else
    update public.application_verifications
       set revoked_by = auth.uid(), revoked_at = now()
     where application_id = a.id
       and item_kind = p_item_kind
       and document_id is not distinct from p_document_id
       and revoked_at is null;
  end if;
end;
$$;
revoke all on function public.set_application_verification(uuid, text, uuid, boolean, text)
  from public, anon;
grant execute on function public.set_application_verification(uuid, text, uuid, boolean, text)
  to authenticated;

commit;
