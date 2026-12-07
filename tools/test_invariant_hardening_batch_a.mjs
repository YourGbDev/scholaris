// Local PGlite checks for migration 0051 (I8 guardian consent, I9 disbursement
// RPC, I11 draft submission after close). Uses a minimal reproduction of the
// relevant live tables/grants; it is not a substitute for live verification.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';

const require = createRequire('C:/scholaris/scratch/cycle-testing/dummy.js');
const { PGlite } = require('@electric-sql/pglite');
const db = new PGlite();

const admin = '20000000-0000-0000-0000-000000000001';
const student = '20000000-0000-0000-0000-000000000002';
const disabledAdmin = '20000000-0000-0000-0000-000000000003';
const provider = '20000000-0000-0000-0000-000000000004';
const minor = '20000000-0000-0000-0000-000000000005';
const otherStudent = '20000000-0000-0000-0000-000000000006';
const openSch = '30000000-0000-0000-0000-000000000001';
const closedSch = '30000000-0000-0000-0000-000000000002';
const inactiveSch = '30000000-0000-0000-0000-000000000003';
const appApproved = '40000000-0000-0000-0000-000000000001';
const appSubmitted = '40000000-0000-0000-0000-000000000002';
const draftOpen = '40000000-0000-0000-0000-000000000003';
const draftClosed = '40000000-0000-0000-0000-000000000004';
const draftInactive = '40000000-0000-0000-0000-000000000005';

async function as(user, fn) {
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try { return await fn(); } finally { await db.exec('reset role'); }
}

let passed = 0;
async function check(name, fn) { await fn(); passed++; console.log(`ok - ${name}`); }

try {
  await db.exec(`
    create role authenticated; create role anon; create role service_role;
    create schema auth;
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    create table public.profiles (
      id uuid primary key, role text, status text, school_id uuid,
      birth_date date, monthly_family_income numeric,
      guardian_name text, guardian_relationship text, guardian_mobile text,
      guardian_consent_at timestamptz, full_name text);
    create function public.is_admin() returns boolean language sql stable security definer set search_path = public as
      $$select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin' and status = 'active')$$;
    create table public.scholarships (id uuid primary key, is_active boolean, deadline date, eligible_school_ids uuid[]);
    create table public.applications (
      id uuid primary key, user_id uuid, scholarship_id uuid, status text,
      endorsed_by uuid, endorsed_at timestamptz, decided_by uuid, decided_at timestamptz);
    create function public.review_application(uuid,text,text,jsonb,text) returns void language sql as $$select$$;
    create table public.disbursements (
      id uuid primary key default gen_random_uuid(),
      application_id uuid not null references public.applications(id),
      scholarship_id uuid not null references public.scholarships(id),
      recipient_id uuid not null references public.profiles(id),
      amount numeric not null check (amount > 0),
      status text not null default 'pending' check (status in ('pending','released','failed','cancelled')),
      payment_method text, reference_number text, released_at timestamptz,
      released_by uuid, notes text, created_at timestamptz default now(), updated_at timestamptz default now());
    alter table public.disbursements enable row level security;
    create policy admins_full_access_disbursements on public.disbursements for all to authenticated
      using (public.is_admin()) with check (public.is_admin());
    create policy recipients_read_own on public.disbursements for select to authenticated using (recipient_id = auth.uid());
    grant usage on schema public, auth to authenticated, anon, service_role;
    -- Reproduce Supabase's broad default table grants.
    grant select, insert, update, delete on all tables in schema public to authenticated, anon;
    insert into public.profiles (id, role, status) values
      ('${admin}','admin','active'), ('${student}','student','active'),
      ('${disabledAdmin}','admin','deactivated'), ('${provider}','provider','active'),
      ('${minor}','student','active'), ('${otherStudent}','student','active');
    insert into public.scholarships values
      ('${openSch}', true, current_date + 10, null),
      ('${closedSch}', true, current_date - 1, null),
      ('${inactiveSch}', false, current_date + 10, null);
  `);
  // The guard trigger exists before 0051 (0024); attach the current definition after loading.
  await db.exec(await readFile(new URL('../supabase/migrations/0051_invariant_hardening_batch_a.sql', import.meta.url), 'utf8'));
  await db.exec(`
    create trigger guard_application_workflow before insert or update on public.applications
      for each row execute function public.guard_application_workflow();
    insert into public.applications (id, user_id, scholarship_id, status) values
      ('${appSubmitted}','${student}','${openSch}','submitted'),
      ('${draftOpen}','${student}','${openSch}','draft'),
      ('${draftClosed}','${student}','${closedSch}','draft'),
      ('${draftInactive}','${student}','${inactiveSch}','draft');
  `);
  // Seed an approved application as the review RPC would (bypass via owner session, trigger disabled).
  await db.exec(`alter table public.applications disable trigger guard_application_workflow;
    insert into public.applications (id, user_id, scholarship_id, status) values ('${appApproved}','${student}','${openSch}','approved');
    alter table public.applications enable trigger guard_application_workflow;`);

  // ---------------- I8 ----------------
  const minorBirth = "current_date - interval '16 years'";
  await check('I8: adult can store income without consent', async () => {
    await db.exec(`update public.profiles set birth_date = current_date - interval '20 years', monthly_family_income = 20000 where id = '${otherStudent}'`);
  });
  await check('I8: minor cannot store income without consent', async () => {
    await db.exec(`update public.profiles set birth_date = ${minorBirth} where id = '${minor}'`);
    await assert.rejects(() => db.exec(`update public.profiles set monthly_family_income = 10000 where id = '${minor}'`), /Guardian consent is required/);
  });
  await check('I8: setting a minor birth_date after income is blocked', async () => {
    await assert.rejects(() => db.exec(`update public.profiles set birth_date = ${minorBirth} where id = '${otherStudent}'`), /Guardian consent is required/);
    await db.exec(`update public.profiles set monthly_family_income = 20000 where id = '${otherStudent}'`); // unchanged adult row stays editable
  });
  await check('I8: consent requires guardian name, relationship and mobile', async () => {
    await assert.rejects(() => db.exec(`update public.profiles set guardian_consent_at = now(), guardian_name = 'Ana', guardian_relationship = 'Mother' where id = '${minor}'`), /Guardian name, relationship and mobile/);
    await assert.rejects(() => db.exec(`update public.profiles set guardian_consent_at = now(), guardian_name = ' ', guardian_relationship = 'Mother', guardian_mobile = '0917' where id = '${minor}'`), /Guardian name, relationship and mobile/);
  });
  await check('I8: consent with guardian details allows income; time is server-owned', async () => {
    await db.exec(`update public.profiles set guardian_consent_at = '2000-01-01', guardian_name = 'Ana', guardian_relationship = 'Mother', guardian_mobile = '09171234567' where id = '${minor}'`);
    const { rows } = await db.query(`select guardian_consent_at > now() - interval '1 minute' as fresh from public.profiles where id = $1`, [minor]);
    assert.equal(rows[0].fresh, true);
    await db.exec(`update public.profiles set monthly_family_income = 10000 where id = '${minor}'`);
  });
  await check('I8: clearing consent while income remains is blocked', async () => {
    await assert.rejects(() => db.exec(`update public.profiles set guardian_consent_at = null where id = '${minor}'`), /Guardian consent is required/);
  });
  await check('I8: clearing guardian mobile or name while consent stands is blocked', async () => {
    await assert.rejects(() => db.exec(`update public.profiles set guardian_mobile = null where id = '${minor}'`), /Guardian name, relationship and mobile/);
    await assert.rejects(() => db.exec(`update public.profiles set guardian_name = '' where id = '${minor}'`), /Guardian name, relationship and mobile/);
  });
  await check('I8: clearing income and consent together is allowed', async () => {
    await db.exec(`update public.profiles set monthly_family_income = null, guardian_consent_at = null where id = '${minor}'`);
  });
  await check('I8: insert of a minor with income and no consent is blocked', async () => {
    await assert.rejects(() => db.exec(`insert into public.profiles (id, role, status, birth_date, monthly_family_income) values (gen_random_uuid(), 'student', 'active', ${minorBirth}, 5000)`), /Guardian consent is required/);
  });

  // ---------------- I9 ----------------
  const rpc = (app, sch, rec, amount = 5000, status = 'pending') =>
    db.query('select public.record_disbursement($1,$2,$3,$4,$5,$6,$7,$8) as id', [app, sch, rec, amount, status, 'gcash', 'REF-1', null]);
  await check('I9: direct client INSERT is denied even for an active admin', async () => {
    await as(admin, () => assert.rejects(() => db.query(
      'insert into public.disbursements (application_id, scholarship_id, recipient_id, amount) values ($1,$2,$3,$4)',
      [appApproved, openSch, student, 100]), /permission denied/));
  });
  await check('I9: non-admins, disabled admins and anon cannot call the RPC', async () => {
    for (const user of [student, provider, disabledAdmin]) {
      await as(user, () => assert.rejects(() => rpc(appApproved, openSch, student), /active administrator/));
    }
    await as(null, () => assert.rejects(() => rpc(appApproved, openSch, student), /permission denied|active administrator/));
  });
  await check('I9: admin cannot disburse a non-approved application', async () => {
    await as(admin, () => assert.rejects(() => rpc(appSubmitted, openSch, student), /approved or awarded/));
  });
  await check('I9: recipient and scholarship must match the application', async () => {
    await as(admin, () => assert.rejects(() => rpc(appApproved, openSch, otherStudent), /recipient must be the applicant/));
    await as(admin, () => assert.rejects(() => rpc(appApproved, closedSch, student), /scholarship must match/));
  });
  await check('I9: missing application is rejected', async () => {
    await as(admin, () => assert.rejects(() => rpc('49999999-0000-0000-0000-000000000000', openSch, student), /Application not found/));
  });
  await check('I9: active admin records pending and released disbursements', async () => {
    const pending = await as(admin, () => rpc(appApproved, openSch, student));
    assert.ok(pending.rows[0].id);
    const released = await as(admin, () => rpc(appApproved, openSch, student, 2500, 'released'));
    const { rows } = await db.query('select status, released_by, released_at is not null as has_time, payment_method from public.disbursements where id = $1', [released.rows[0].id]);
    assert.deepEqual(rows[0], { status: 'released', released_by: admin, has_time: true, payment_method: 'gcash' });
  });
  await check('I9: invalid initial status is rejected', async () => {
    await as(admin, () => assert.rejects(() => rpc(appApproved, openSch, student, 100, 'cancelled'), /pending or released/));
  });

  // ---------------- I11 ----------------
  const submit = (id) => db.query("update public.applications set status = 'submitted' where id = $1 returning id", [id]);
  await check('I11: draft cannot be submitted after the deadline', async () => {
    await as(student, () => assert.rejects(() => submit(draftClosed), /scholarship is closed/));
  });
  await check('I11: draft cannot be submitted when the scholarship is inactive', async () => {
    await as(student, () => assert.rejects(() => submit(draftInactive), /scholarship is closed/));
  });
  await check('I11: draft for an open scholarship can still be submitted', async () => {
    const { rows } = await as(student, () => submit(draftOpen));
    assert.equal(rows.length, 1);
  });
  await check('I11: withdrawing a closed draft is still allowed', async () => {
    const { rows } = await as(student, () => db.query("update public.applications set status = 'withdrawn' where id = $1 returning id", [draftClosed]));
    assert.equal(rows.length, 1);
  });

  console.log(`\n${passed} checks passed`);
} finally {
  await db.close();
}
