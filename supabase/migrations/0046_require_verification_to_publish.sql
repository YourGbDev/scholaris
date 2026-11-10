-- A scholarship can only go live for students once its owner's provider
-- verification is approved (November 10, 2026).
--
-- Before this, any account with role 'provider' could insert an active
-- scholarship (migration 0010); verification was only checked later, when an
-- individual sponsor reviewed applicants (0027). Students could therefore see
-- programs from providers nobody had checked.
--
-- The guard runs when a row BECOMES live: inserted with is_active = true, or
-- updated from inactive to active. Unverified providers can still save hidden
-- drafts and edit them. Existing live listings and edits to them are not
-- affected, so current demos keep working; hiding those is a separate decision.
-- Admins (is_admin()) and server-side maintenance (no signed-in user, such as
-- the SQL editor) are exempt. Rows with no owner (seed/demo data) are exempt.

begin;

create or replace function public.guard_scholarship_publish()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_active is true
     and new.created_by is not null
     and (tg_op = 'INSERT' or old.is_active is distinct from true)
     and auth.uid() is not null
     and not public.is_admin()
     and not exists (
       select 1 from public.provider_verifications v
        where v.user_id = new.created_by and v.status = 'approved')
  then
    raise exception 'Your provider account must be verified before you can publish a scholarship.'
      using errcode = '42501', hint = 'provider_not_verified';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_scholarship_publish() from public, anon, authenticated;

drop trigger if exists guard_scholarship_publish on public.scholarships;
create trigger guard_scholarship_publish
  before insert or update of is_active on public.scholarships
  for each row execute function public.guard_scholarship_publish();

commit;
