// npm install --prefix scratch/cycle-testing @electric-sql/pglite --no-audit --no-fund
// node tools/test_perf_indexes_and_rls.mjs
// Migration 0052: indexes exist, and the applications SELECT surface is identical
// for every role before vs after the InitPlan rewrite (real PostgreSQL RLS via PGlite).
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import assert from 'node:assert/strict';

const candidates = [
  new URL('../scratch/cycle-testing/dummy.js', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1'),
  'C:/scholaris/scratch/cycle-testing/dummy.js',
];
const base = candidates.find((p) => existsSync(p.replace(/dummy\.js$/, 'node_modules'))) ?? candidates[1];
const { PGlite } = createRequire(base)('@electric-sql/pglite');

const db = new PGlite();
const id = (n) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
const [orgAdmin, reviewer, student, outsider, otherStudent, finance, platformAdmin] = [1, 2, 3, 4, 5, 6, 7].map(id);
const [grant, otherGrant, app, app2, draft, withdrawn, otherApp] = [11, 12, 21, 22, 23, 24, 25].map(id);
let passed = 0;
async function test(name, body) { await body(); passed++; console.log(`PASS ${name}`); }
async function as(user, sql, params = []) {
  await db.exec('reset role');
  if (user) {
    await db.query("select set_config('request.jwt.claim.sub', $1, false)", [user]);
    await db.exec('set role authenticated');
  } else {
    await db.query("select set_config('request.jwt.claim.sub', '', false)");
    await db.exec('set role anon');
  }
  try { return await db.query(sql, params); } finally { await db.exec('reset role'); }
}
async function migration(name) {
  await db.exec(await readFile(new URL(`../supabase/migrations/${name}.sql`, import.meta.url), 'utf8'));
}

await db.exec(`
  create role authenticated; create role anon; create role service_role bypassrls;
  create schema auth; create schema storage;
  create table auth.users(id uuid primary key);
  create function auth.uid() returns uuid language sql stable as
    $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
  create table storage.buckets(id text primary key, name text, public boolean);
  create table storage.objects(id uuid primary key default gen_random_uuid(), bucket_id text, name text);
  alter table storage.objects enable row level security;
  create function storage.foldername(text) returns text[] language sql immutable as
    $$select string_to_array($1,'/')$$;
  grant usage on schema public,auth,storage to authenticated,anon;
`);
await migration('0001_init');
await db.exec("alter table public.profiles add role text default 'student', add status text default 'active'");
for (const file of ['0003_application_withdraw', '0004_scholarships_created_by', '0009_admin_award_application',
  '0010_providers_manage_own_scholarships', '0017_application_documents', '0019_tighten_application_documents_access',
  '0020_restrict_provider_profile_access', '0022_restrict_provider_applications_select', '0023_transaction_cycle_persistence']) {
  await migration(file);
}
await db.exec(`grant all on all tables in schema public,storage to authenticated;
  grant select on all tables in schema public to anon;
  create policy legacy_storage_read on storage.objects for select to authenticated using (true);`);
await migration('0024_organization_review_cycle');
await migration('0025_preserve_existing_award_transition');
await db.exec(`insert into auth.users(id) values ${[orgAdmin, reviewer, student, outsider, otherStudent, finance, platformAdmin].map((x) => `('${x}')`).join(',')};
  update public.profiles set role='provider' where id in ('${orgAdmin}','${reviewer}','${outsider}','${finance}');
  update public.profiles set role='admin' where id='${platformAdmin}';
  insert into public.organization_memberships(user_id,organization_id,role) values
    ('${orgAdmin}','${orgAdmin}','org_admin'), ('${reviewer}','${orgAdmin}','reviewer'),
    ('${outsider}','${outsider}','org_admin'), ('${finance}','${orgAdmin}','finance');
  insert into public.scholarships(id,title,created_by,deadline) values
    ('${grant}','Grant','${orgAdmin}',current_date+30),('${otherGrant}','Other org','${outsider}',current_date+30);
  insert into public.applications(id,user_id,scholarship_id,status,notes) values
    ('${app}','${student}','${grant}','submitted','a'),
    ('${app2}','${otherStudent}','${grant}','under_review','b'),
    ('${draft}','${otherStudent}','${grant}','draft','c'),
    ('${withdrawn}','${otherStudent}','${grant}','withdrawn','d'),
    ('${otherApp}','${student}','${otherGrant}','submitted','e');`);

const actors = {
  student, otherStudent, reviewer, orgAdmin, finance, outsider, platformAdmin, anon: null,
};
const visible = async (user) =>
  (await as(user, 'select id from public.applications order by id')).rows.map((r) => r.id);

const before = {};
for (const [name, user] of Object.entries(actors)) before[name] = await visible(user);

// Sanity: the baseline matches the documented authorization model.
await test('baseline: expected visibility per role before 0052', () => {
  assert.deepEqual(before.student, [app, otherApp].sort());
  assert.deepEqual(before.otherStudent, [app2, draft, withdrawn].sort());
  assert.deepEqual(before.reviewer, [app, app2].sort());
  assert.deepEqual(before.orgAdmin, [app, app2].sort());
  assert.deepEqual(before.finance, []);
  assert.deepEqual(before.outsider, [otherApp]);
  assert.deepEqual(before.platformAdmin, [app, app2, draft, withdrawn, otherApp].sort());
  assert.deepEqual(before.anon, []);
});

await migration('0052_performance_indexes_and_rls_initplan');

await test('all four indexes exist', async () => {
  const r = await db.query(`select indexname, indexdef from pg_indexes where schemaname='public'
    and indexname in ('applications_user_id_updated_at_idx','applications_scholarship_id_active_idx',
      'scholarships_created_by_idx','scholarships_deadline_active_idx')`);
  const defs = Object.fromEntries(r.rows.map((x) => [x.indexname, x.indexdef]));
  assert.equal(r.rows.length, 4);
  assert.match(defs.applications_user_id_updated_at_idx, /\(user_id, updated_at DESC\)/);
  assert.match(defs.applications_scholarship_id_active_idx, /\(scholarship_id\)/);
  assert.match(defs.applications_scholarship_id_active_idx, /draft/);
  assert.match(defs.scholarships_created_by_idx, /\(created_by\)/);
  assert.match(defs.scholarships_deadline_active_idx, /WHERE is_active/i);
});

await test('migration is idempotent (re-run does not fail)', async () => {
  await migration('0052_performance_indexes_and_rls_initplan');
});

await test('applications SELECT policies use InitPlan-wrapped auth.uid()/is_admin()', async () => {
  const r = await db.query(`select policyname, permissive, roles, qual from pg_policies
    where schemaname='public' and tablename='applications' and cmd='SELECT' order by policyname`);
  const q = Object.fromEntries(r.rows.map((x) => [x.policyname, x]));
  assert.match(q['Applications are selectable by owner'].qual, /SELECT auth\.uid\(\)/i);
  assert.match(q['Admins can select all applications'].qual, /SELECT (public\.)?is_admin\(\)/i);
  assert.match(q.application_org_read_boundary.qual, /SELECT auth\.uid\(\)/i);
  assert.match(q.application_org_read_boundary.qual, /SELECT (public\.)?is_admin\(\)/i);
  assert.equal(q.application_org_read_boundary.permissive, 'RESTRICTIVE');
  assert.equal(q.application_org_read.permissive, 'PERMISSIVE');
});

for (const [name, user] of Object.entries(actors)) {
  await test(`SELECT visibility unchanged for ${name}`, async () => {
    assert.deepEqual(await visible(user), before[name]);
  });
}

await test('restrictive boundary still caps a legacy permissive policy', async () => {
  await db.exec("create policy legacy_finance_escape on public.applications for all to authenticated using (true) with check (true)");
  assert.deepEqual(await visible(finance), []);
  assert.deepEqual(await visible(reviewer), [app, app2].sort());
  assert.deepEqual(await visible(outsider), [otherApp]);
  await db.exec('drop policy legacy_finance_escape on public.applications');
});

await test('write boundaries untouched: student cannot approve, reviewer PATCH affects zero rows', async () => {
  await assert.rejects(() => as(student, "update public.applications set status='approved' where id=$1", [app]));
  assert.equal((await as(reviewer, "update public.applications set status='approved' where id=$1 returning id", [app])).rows.length, 0);
});

console.log(`${passed} PostgreSQL index/RLS tests passed`);
await db.close();
