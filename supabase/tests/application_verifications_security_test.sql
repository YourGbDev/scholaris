-- =============================================================================
-- Migration 0041 Security Regression Suite: application_verifications
-- File: supabase/tests/application_verifications_security_test.sql
--
-- Run as a database superuser after applying 0041. All fixtures roll back.
-- Checks: a reviewer can verify income and a document; the applicant, a
-- finance member and another organization cannot; a document from another
-- application is refused; un-verifying revokes (keeps history); verification
-- closes after a decision; get_application_verifications returns the name.
-- =============================================================================

begin;

create temporary table test_results (
  test_vector text primary key,
  status text not null,
  details text
);
grant all on test_results to authenticated;

do $$
declare
  v_org uuid := 'a1111111-0000-0000-0000-000000000001';
  v_rev uuid := 'a1111111-0000-0000-0000-000000000002';
  v_fin uuid := 'a1111111-0000-0000-0000-000000000003';
  v_other uuid := 'b2222222-0000-0000-0000-000000000001';
  v_student uuid := 'c3333333-0000-0000-0000-000000000001';
  v_grant uuid := 'd4444444-0000-0000-0000-000000000001';
  v_app uuid := 'e5555555-0000-0000-0000-000000000001';
  v_app2 uuid := 'e5555555-0000-0000-0000-000000000002';
  v_doc uuid := 'f6666666-0000-0000-0000-000000000001';
  v_doc_other uuid := 'f6666666-0000-0000-0000-000000000002';
begin
  insert into auth.users (id, email) values
    (v_org, 'ver-org@example.test'), (v_rev, 'ver-rev@example.test'),
    (v_fin, 'ver-fin@example.test'), (v_other, 'ver-other@example.test'),
    (v_student, 'ver-student@example.test');
  insert into public.profiles (id, full_name, email, role, status) values
    (v_org, 'Verification Org', 'ver-org@example.test', 'provider', 'active'),
    (v_rev, 'Marco Reviewer', 'ver-rev@example.test', 'provider', 'active'),
    (v_fin, 'Fina Finance', 'ver-fin@example.test', 'provider', 'active'),
    (v_other, 'Other Org', 'ver-other@example.test', 'provider', 'active'),
    (v_student, 'Sofia Student', 'ver-student@example.test', 'student', 'active')
  on conflict (id) do update set full_name = excluded.full_name, role = excluded.role, status = excluded.status;
  insert into public.organization_memberships (user_id, organization_id, role, active) values
    (v_org, v_org, 'org_admin', true),
    (v_rev, v_org, 'reviewer', true),
    (v_fin, v_org, 'finance', true),
    (v_other, v_other, 'org_admin', true);
  insert into public.scholarships (id, title, created_by, deadline, is_active) values
    (v_grant, 'Verification Grant', v_org, now() + interval '30 days', true);
  insert into public.applications (id, user_id, scholarship_id, status) values
    (v_app, v_student, v_grant, 'submitted'),
    (v_app2, v_student, v_grant, 'submitted');
  insert into public.application_documents (id, application_id, document_type, file_name, file_path) values
    (v_doc, v_app, 'transcript', 'Transcript.pdf', v_app || '/Transcript.pdf'),
    (v_doc_other, v_app2, 'transcript', 'Other.pdf', v_app2 || '/Other.pdf');
end;
$$;

-- Reviewer verifies income and a document.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'a1111111-0000-0000-0000-000000000002', true);
do $$
begin
  perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, true);
  perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'document', 'f6666666-0000-0000-0000-000000000001', true);
  -- Idempotent: verifying again does not duplicate.
  perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, true);
  if (select count(*) from public.get_application_verifications('e5555555-0000-0000-0000-000000000001')) = 2
     and exists (select 1 from public.get_application_verifications('e5555555-0000-0000-0000-000000000001')
                 where verifier_name = 'Marco Reviewer') then
    insert into test_results values ('V1 reviewer verifies income + document', 'PASS', '2 active rows, verifier named');
  else
    raise exception 'V1 failed';
  end if;
end;
$$;

-- A document from another application is refused.
do $$
begin
  begin
    perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'document', 'f6666666-0000-0000-0000-000000000002', true);
    raise exception 'V2 failed: foreign document accepted';
  exception when insufficient_privilege then
    insert into test_results values ('V2 foreign document refused', 'PASS', null);
  end;
end;
$$;

-- Un-verify revokes and keeps history.
do $$
begin
  perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, false);
  if (select count(*) from public.get_application_verifications('e5555555-0000-0000-0000-000000000001')) = 1 then
    insert into test_results values ('V3 un-verify removes active income check', 'PASS', null);
  else
    raise exception 'V3 failed';
  end if;
end;
$$;
reset role;
do $$
begin
  if exists (select 1 from public.application_verifications
             where application_id = 'e5555555-0000-0000-0000-000000000001'
               and item_kind = 'income' and revoked_at is not null) then
    insert into test_results values ('V4 revoked row kept for history', 'PASS', null);
  else
    raise exception 'V4 failed';
  end if;
end;
$$;

-- The applicant, finance and another organization cannot verify.
set local role authenticated;
select set_config('request.jwt.claim.sub', 'c3333333-0000-0000-0000-000000000001', true);
do $$
begin
  begin
    perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, true);
    raise exception 'V5 failed: applicant verified own claim';
  exception when insufficient_privilege then
    insert into test_results values ('V5 applicant refused', 'PASS', null);
  end;
end;
$$;
select set_config('request.jwt.claim.sub', 'a1111111-0000-0000-0000-000000000003', true);
do $$
begin
  begin
    perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, true);
    raise exception 'V6 failed: finance verified';
  exception when insufficient_privilege then
    insert into test_results values ('V6 finance refused', 'PASS', null);
  end;
end;
$$;
select set_config('request.jwt.claim.sub', 'b2222222-0000-0000-0000-000000000001', true);
do $$
begin
  begin
    perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, true);
    raise exception 'V7 failed: other organization verified';
  exception when insufficient_privilege then
    insert into test_results values ('V7 other organization refused', 'PASS', null);
  end;
  if (select count(*) from public.get_application_verifications('e5555555-0000-0000-0000-000000000001')) = 0 then
    insert into test_results values ('V8 other organization reads nothing', 'PASS', null);
  else
    raise exception 'V8 failed';
  end if;
end;
$$;
reset role;

-- Verification closes once a decision is recorded.
update public.applications set status = 'approved' where id = 'e5555555-0000-0000-0000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'a1111111-0000-0000-0000-000000000002', true);
do $$
begin
  begin
    perform public.set_application_verification('e5555555-0000-0000-0000-000000000001', 'income', null, true);
    raise exception 'V9 failed: verified after decision';
  exception when raise_exception then
    -- Same SQLSTATE as the failure raise above, so check the message.
    if sqlerrm like 'Verification is closed%' then
      insert into test_results values ('V9 closed after decision', 'PASS', null);
    else
      raise;
    end if;
  end;
end;
$$;
reset role;

select test_vector, status, details from test_results order by test_vector;

rollback;
