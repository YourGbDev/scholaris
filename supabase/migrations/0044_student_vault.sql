-- Student Vault v1 (November 10, 2026).
--
-- A student saves a document once and reuses it across applications.
--
-- * public.student_documents: one row per saved file, owner-only RLS.
--   Rows are soft-deleted (deleted_at); there is no DELETE policy.
-- * Private storage bucket `student_vault`, objects at
--   <user_id>/<uuid>.<ext>. The bucket enforces the 5 MB cap and the
--   pdf/jpeg/png/heic allow-list on the server; the table repeats both.
-- * An object can only be uploaded for a live row the student owns with the
--   same path, so every stored file passes the row rules below.
-- * Students under 18 (profiles.birth_date) cannot store an `income_proof`
--   until profiles.guardian_consent_at is set: the same rule migration 0042
--   applies to monthly_family_income.
-- * Attaching a Vault file to an application is done by the client as a
--   storage COPY into the existing private `application_documents` bucket
--   (folder = application id) plus a normal application_documents row. The
--   existing student insert and provider read policies (0017-0019, 0024)
--   apply unchanged, and deleting from the Vault never touches the copy.
--   This migration does not change application_documents at all.
--
-- Not applied automatically: paste into the Supabase SQL editor.
-- Nothing here drops or rewrites existing data.

begin;
set local lock_timeout = '5s';

create table if not exists public.student_documents (
  id           uuid        primary key default gen_random_uuid(),
  user_id      uuid        not null references public.profiles(id) on delete cascade,
  kind         text        not null,
  label        text        not null,
  storage_path text        not null,
  size_bytes   bigint      not null,
  mime         text        not null,
  created_at   timestamptz not null default now(),
  deleted_at   timestamptz,
  constraint student_documents_kind_valid check (kind in (
    'transcript', 'report_card', 'coe', 'income_proof', 'id', 'other')),
  constraint student_documents_label_valid check (
    length(btrim(label)) between 1 and 120),
  constraint student_documents_size_valid check (
    size_bytes > 0 and size_bytes <= 5242880),
  constraint student_documents_mime_valid check (mime in (
    'application/pdf', 'image/jpeg', 'image/png', 'image/heic')),
  -- <user_id>/<uuid>.<ext>, extension matching the mime type.
  constraint student_documents_path_valid check (
    storage_path ~ ('^' || user_id::text
      || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.'
      || case mime
           when 'application/pdf' then 'pdf'
           when 'image/jpeg' then 'jpg'
           when 'image/png' then 'png'
           when 'image/heic' then 'heic'
         end || '$')),
  constraint student_documents_path_unique unique (storage_path)
);

create index if not exists idx_student_documents_owner_live
  on public.student_documents (user_id, created_at desc)
  where deleted_at is null;

alter table public.student_documents enable row level security;

revoke all on public.student_documents from anon;
revoke delete, truncate on public.student_documents from authenticated;
grant select, insert, update on public.student_documents to authenticated;

drop policy if exists student_documents_owner_select on public.student_documents;
create policy student_documents_owner_select on public.student_documents
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists student_documents_owner_insert on public.student_documents;
create policy student_documents_owner_insert on public.student_documents
  for insert to authenticated
  with check (user_id = auth.uid() and deleted_at is null);

drop policy if exists student_documents_owner_update on public.student_documents;
create policy student_documents_owner_update on public.student_documents
  for update to authenticated
  using (user_id = auth.uid() and deleted_at is null)
  with check (user_id = auth.uid());

-- Row rules: server-owned timestamps, immutable file facts, one-way soft
-- delete, and the under-18 income-proof consent rule.
create or replace function public.guard_student_document()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  owner_birth date;
  owner_consent timestamptz;
  kind_changed boolean := tg_op = 'INSERT' or new.kind is distinct from old.kind;
begin
  if tg_op = 'INSERT' then
    new.created_at := now();
    new.deleted_at := null;
  else
    if new.user_id is distinct from old.user_id
       or new.storage_path is distinct from old.storage_path
       or new.size_bytes is distinct from old.size_bytes
       or new.mime is distinct from old.mime
       or new.created_at is distinct from old.created_at then
      raise exception 'A saved document''s file cannot be changed. Upload a new one instead.';
    end if;
    if old.deleted_at is not null then
      raise exception 'This document was deleted.';
    end if;
    if new.deleted_at is not null then
      new.deleted_at := now();
    end if;
  end if;

  if kind_changed and new.kind = 'income_proof' and new.deleted_at is null then
    select p.birth_date, p.guardian_consent_at
      into owner_birth, owner_consent
      from public.profiles p
     where p.id = new.user_id;
    if owner_birth is not null
       and owner_birth > (current_date - interval '18 years')
       and owner_consent is null then
      raise exception 'Guardian consent is required before a student under 18 saves proof of income.';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_student_document() from public;

drop trigger if exists guard_student_document on public.student_documents;
create trigger guard_student_document
  before insert or update on public.student_documents
  for each row execute function public.guard_student_document();

-- Private bucket with server-enforced size and type limits.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('student_vault', 'student_vault', false, 5242880,
        array['application/pdf', 'image/jpeg', 'image/png', 'image/heic'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Owner-only object access. Upload also needs the matching live row, so the
-- row checks above (kind, size, mime, minor consent) gate every object.
drop policy if exists student_vault_owner_insert on storage.objects;
create policy student_vault_owner_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'student_vault'
    and (storage.foldername(name))[1] = auth.uid()::text
    and exists (
      select 1 from public.student_documents d
       where d.storage_path = objects.name
         and d.user_id = auth.uid()
         and d.deleted_at is null));

drop policy if exists student_vault_owner_select on storage.objects;
create policy student_vault_owner_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'student_vault'
    and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists student_vault_owner_delete on storage.objects;
create policy student_vault_owner_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'student_vault'
    and (storage.foldername(name))[1] = auth.uid()::text);

-- No UPDATE policy: objects are never overwritten or moved.

comment on table public.student_documents is
  'Student Vault: files a student saved once to reuse across applications. Owner-only; soft-deleted. Attaching copies the file into application_documents.';

notify pgrst, 'reload schema';
commit;
