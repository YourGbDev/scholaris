// Local PGlite checks for migration 0057 (atomic public.award_application).
// Uses a minimal reproduction of the relevant live tables/grants, loads the
// 0051 workflow guard and record_disbursement, then 0057. It is not a
// substitute for live verification against the remote project.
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
const sch = '30000000-0000-0000-0000-000000000001';
const appApproved = '40000000-0000-0000-0000-000000000001';
const appSubmitted = '40000000-0000-0000-0000-000000000002';
const appAtomic = '40000000-0000-0000-0000-000000000003';
const appPrior = '40000000-0000-0000-0000-000000000004';
const missing = '49999999-0000-0000-0000-000000000000';

async function as(user, fn) {
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try { return await fn(); } finally { await db.exec('reset role'); }
}

let passed = 0;
async function check(name, fn) { await fn(); passed++; console.log(`ok - ${name}`); }

const award = (app, amount = 5000) =>
  db.query('select public.award_application($1,$2,$3,$4,$5) as id', [app, amount, 'gcash', ' REF-1 ', '']);

async function state(app) {
  const { rows: [a] } = await db.query('select status from public.applications where id = $1', [app]);
  const { rows: [d] } = await db.query('select count(*)::int as n from public.disbursements where application_id = $1', [app]);
  const { rows: [h] } = await db.query('select count(*)::int as n from public.application_status_history where application_id = $1', [app]);
  const { rows: [n] } = await db.query('select count(*)::int as n from public.notifications where target_id = $1', [app]);
  return { status: a.status, disbursements: d.n, history: h.n, notifications: n.n };
}

try {
  await db.exec(`
    create role authenticated; create role anon; create role service_role;
    create schema auth;
    create table auth.users (id uuid primary key);
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    create table public.profiles (
      id uuid primary key, role text, status text, school_id uuid,
      birth_date date, monthly_family_income numeric,
      guardian_name text, guardian_relationship text, guardian_mobile text,
      guardian_consent_at timestamptz, full_name text);
    create function public.is_admin() returns boolean language sql stable security definer set search_path = public as
      $$select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin' and status = 'active')$$;
    create table public.scholarships (id uuid primary key, title text, is_active boolean, deadline date, eligible_school_ids uuid[]);
    create table public.applications (
      id uuid primary key, user_id uuid, scholarship_id uuid,
      status text check (status in ('draft','submitted','under_review','approved','rejected','withdrawn','awarded')),
      endorsed_by uuid, endorsed_at timestamptz, decided_by uuid, decided_at timestamptz,
      updated_at timestamptz default now());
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
    create table public.application_status_history (
      id uuid primary key default gen_random_uuid(),
      application_id uuid not null references public.applications(id) on delete cascade,
      changed_by uuid not null references auth.users(id),
      from_status text not null, to_status text not null, remarks text,
      created_at timestamptz not null default now());
    create table public.notifications (
      id uuid primary key default gen_random_uuid(),
      user_id uuid not null references auth.users(id),
      title text not null, message text not null,
      type text not null default 'application_update', target_id text,
      is_read boolean not null default false, created_at timestamptz not null default now());
    alter table public.disbursements enable row level security;
    alter table public.application_status_history enable row level security;
    alter table public.notifications enable row level security;
    alter table public.applications enable row level security;
    create policy apps_read on public.applications for select to authenticated using (true);
    create policy apps_update on public.applications for update to authenticated using (true) with check (true);
    grant usage on schema public, auth to authenticated, anon, service_role;
    -- Reproduce Supabase's broad default table grants, then the live revokes (0024).
    grant select, insert, update, delete on all tables in schema public to authenticated, anon;
    revoke insert, update, delete on public.application_status_history, public.notifications from public, anon, authenticated;
    insert into auth.users (id) values ('${admin}'), ('${student}'), ('${disabledAdmin}'), ('${provider}');
    insert into public.profiles (id, role, status) values
      ('${admin}','admin','active'), ('${student}','student','active'),
      ('${disabledAdmin}','admin','deactivated'), ('${provider}','provider','active');
    insert into public.scholarships (id, title, is_active, deadline) values ('${sch}', 'Bayanihan Grant', true, current_date + 10);
  `);
  await db.exec(await readFile(new URL('../supabase/migrations/0051_invariant_hardening_batch_a.sql', import.meta.url), 'utf8'));
  await db.exec(`
    create trigger guard_application_workflow before insert or update on public.applications
      for each row execute function public.guard_application_workflow();
    alter table public.applications disable trigger guard_application_workflow;
    insert into public.applications (id, user_id, scholarship_id, status) values
      ('${appApproved}','${student}','${sch}','approved'),
      ('${appSubmitted}','${student}','${sch}','submitted'),
      ('${appAtomic}','${student}','${sch}','approved'),
      ('${appPrior}','${student}','${sch}','approved');
    alter table public.applications enable trigger guard_application_workflow;
  `);
  // A disbursement recorded before 0057 through record_disbursement (0051).
  await as(admin, () => db.query(
    'select public.record_disbursement($1,$2,$3,$4,$5,$6,$7,$8)',
    [appPrior, sch, student, 1000, 'pending', 'gcash', null, null]));
  await db.exec(await readFile(new URL('../supabase/migrations/0057_award_application_rpc.sql', import.meta.url), 'utf8'));

  await check('index: disbursements_one_per_application_idx is unique on application_id', async () => {
    const { rows } = await db.query(`select indexdef from pg_indexes where indexname = 'disbursements_one_per_application_idx'`);
    assert.equal(rows.length, 1);
    assert.match(rows[0].indexdef, /UNIQUE INDEX .* \(application_id\)/);
  });
  await check('grants: anon and PUBLIC lack EXECUTE; authenticated has it', async () => {
    const { rows: [r] } = await db.query(`select
      has_function_privilege('anon', 'public.award_application(uuid,numeric,text,text,text)', 'execute') as anon,
      has_function_privilege('authenticated', 'public.award_application(uuid,numeric,text,text,text)', 'execute') as authed`);
    assert.deepEqual(r, { anon: false, authed: true });
  });
  await check('denial: student, provider and disabled admin cannot award', async () => {
    for (const user of [student, provider, disabledAdmin]) {
      await as(user, () => assert.rejects(() => award(appApproved), (e) => e.code === '42501' && /active administrator/.test(e.message)));
    }
    assert.deepEqual(await state(appApproved), { status: 'approved', disbursements: 0, history: 0, notifications: 0 });
  });
  await check('denial: anon cannot execute', async () => {
    await as(null, () => assert.rejects(() => award(appApproved), /permission denied/));
  });
  await check('denial: direct client approved -> awarded by a student is blocked by the guard', async () => {
    await as(student, () => assert.rejects(() => db.query(
      "update public.applications set status = 'awarded' where id = $1", [appApproved]), /authorized workflow action/));
  });
  await check('rejection: missing application (P0002)', async () => {
    await as(admin, () => assert.rejects(() => award(missing), (e) => e.code === 'P0002'));
  });
  await check('rejection: non-approved application (23514)', async () => {
    await as(admin, () => assert.rejects(() => award(appSubmitted), (e) => e.code === '23514' && /approved application/.test(e.message)));
    assert.deepEqual(await state(appSubmitted), { status: 'submitted', disbursements: 0, history: 0, notifications: 0 });
  });
  await check('rejection: zero, negative and null amounts (22023)', async () => {
    for (const amount of [0, -100, null]) {
      await as(admin, () => assert.rejects(() => award(appApproved, amount), (e) => e.code === '22023'));
    }
    assert.deepEqual(await state(appApproved), { status: 'approved', disbursements: 0, history: 0, notifications: 0 });
  });
  await check('success: active admin award commits status, disbursement, history and notification', async () => {
    const { rows: [{ id }] } = await as(admin, () => award(appApproved, 7500));
    assert.ok(id);
    assert.deepEqual(await state(appApproved), { status: 'awarded', disbursements: 1, history: 1, notifications: 1 });
    const { rows: [d] } = await db.query(
      'select id, status, amount::text as amount, released_by, released_at is not null as released, recipient_id, scholarship_id, reference_number, notes from public.disbursements where application_id = $1', [appApproved]);
    assert.deepEqual(d, { id, status: 'released', amount: '7500', released_by: admin, released: true, recipient_id: student, scholarship_id: sch, reference_number: 'REF-1', notes: null });
    const { rows: [h] } = await db.query('select changed_by, from_status, to_status from public.application_status_history where application_id = $1', [appApproved]);
    assert.deepEqual(h, { changed_by: admin, from_status: 'approved', to_status: 'awarded' });
    const { rows: [n] } = await db.query('select user_id, title, message, type from public.notifications where target_id = $1', [appApproved]);
    assert.equal(n.user_id, student);
    assert.match(n.title, /Officially Awarded/);
    assert.match(n.message, /Bayanihan Grant/);
    assert.equal(n.type, 'application_update');
  });
  await check('duplicate: a second award of the same application is rejected', async () => {
    await as(admin, () => assert.rejects(() => award(appApproved), (e) => e.code === '23514'));
    assert.deepEqual(await state(appApproved), { status: 'awarded', disbursements: 1, history: 1, notifications: 1 });
  });
  await check('duplicate: an existing disbursement blocks the award (23505) and rolls back', async () => {
    await as(admin, () => assert.rejects(() => award(appPrior), (e) => e.code === '23505' && /already been recorded/.test(e.message)));
    assert.deepEqual(await state(appPrior), { status: 'approved', disbursements: 1, history: 0, notifications: 0 });
  });
  await check('atomicity: a failing notification insert rolls back every write', async () => {
    await db.exec(`
      create function public.fail_notification() returns trigger language plpgsql as $$
      begin raise exception 'simulated notification failure'; end $$;
      create trigger fail_notification before insert on public.notifications
        for each row execute function public.fail_notification();`);
    try {
      await as(admin, () => assert.rejects(() => award(appAtomic), /simulated notification failure/));
      assert.deepEqual(await state(appAtomic), { status: 'approved', disbursements: 0, history: 0, notifications: 0 });
    } finally {
      await db.exec('drop trigger fail_notification on public.notifications; drop function public.fail_notification();');
    }
    await as(admin, () => award(appAtomic));
    assert.deepEqual(await state(appAtomic), { status: 'awarded', disbursements: 1, history: 1, notifications: 1 });
  });

  console.log(`\n${passed} checks passed`);
} finally {
  await db.close();
}
