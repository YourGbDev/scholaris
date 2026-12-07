// Local PGlite checks for migration 0054 (LGU residency: profiles.barangay,
// residency validation/normalization, scholarship required_cities /
// required_barangays, provider_applicant_profiles.barangay, and the residency
// filter in suggested_scholars_for_scholarship). Applies the real 0053 and
// 0054 files on top of a minimal reproduction of the relevant live tables,
// helper functions (0024/0027 definitions), grants and policies. It is not a
// substitute for verification against the live project.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';

const require = createRequire('C:/scholaris/scratch/cycle-testing/dummy.js');
const { PGlite } = require('@electric-sql/pglite');
const db = new PGlite();

const id = (prefix, n) => `${prefix}-0000-0000-0000-${String(n).padStart(12, '0')}`;
const U = (n) => id('51000000', n);
const S = (n) => id('61000000', n);
const A = (n) => id('71000000', n);

const admin = U(1);
const lgu = U(2); // verified individual sponsor standing in for an LGU office
const outsider = U(3); // verified individual sponsor with no relation
const ormocCogon = U(10); // Ormoc City / Cogon, opted-in adult
const ormocLower = U(11); // "  ormoc   city " / "COGON", opted-in adult
const ormocOtherBrgy = U(12); // Ormoc City / Linao
const tacloban = U(13); // Tacloban City / Cogon (same barangay name, other city)
const noResidency = U(14); // no city/barangay
const draftApplicant = U(15);
const withdrawnApplicant = U(16);
const submittedApplicant = U(17);
const legacy = U(18); // untrimmed city from before 0054, never edited since

const schOpen = S(1); // no residency restriction
const schCity = S(2); // required_cities = Ormoc City
const schCityBrgy = S(3); // Ormoc City + Cogon
const schEmpty = S(4); // empty arrays (normalized to NULL)
const schBrgyOnly = S(5); // barangay only: Cogon

async function as(user, fn) {
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try { return await fn(); } finally { await db.exec('reset role'); }
}

let passed = 0;
async function check(name, fn) { await fn(); passed++; console.log(`ok - ${name}`); }

const SENSITIVE = ['birth_date', 'phone', 'email', 'gender', 'has_disability', 'is_indigenous',
  'guardian_name', 'guardian_relationship', 'guardian_mobile', 'guardian_consent_at',
  'discoverable_by_sponsors', 'school_id'];

try {
  await db.exec(`
    create role authenticated; create role anon; create role service_role;
    create schema auth;
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    create table public.schools (id uuid primary key);
    create table public.profiles (
      id uuid primary key, role text default 'student', provider_type text, status text default 'active',
      full_name text default '', birth_date date, gender text, phone text, email text,
      school text, school_id uuid references public.schools(id), course text default '',
      year_level int default 1, gpa numeric(5,2) default 0, gpa_scale text, region text default '',
      province text, city_municipality text, setup_complete boolean default true,
      monthly_family_income numeric, has_disability boolean default false, is_indigenous boolean default false,
      guardian_name text, guardian_relationship text, guardian_mobile text, guardian_consent_at timestamptz,
      updated_at timestamptz default now());
    create function public.is_admin() returns boolean language sql stable security definer set search_path = public as
      $$select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin' and status = 'active')$$;
    alter table public.profiles enable row level security;
    create policy profiles_own_read on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
    create policy profiles_own_update on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
    create table public.provider_verifications (
      id uuid primary key default gen_random_uuid(), user_id uuid not null, provider_type text not null,
      status text not null default 'pending');
    create table public.organization_memberships (
      user_id uuid primary key references public.profiles(id),
      organization_id uuid not null references public.profiles(id),
      role text not null, active boolean not null default true);
    create table public.scholarships (
      id uuid primary key, title text not null, created_by uuid references public.profiles(id),
      is_active boolean default true, deadline date not null, min_gpa numeric default 0,
      max_monthly_income numeric, required_year_levels int[], required_courses text[],
      location_restriction text, for_pwd boolean default false, for_indigenous boolean default false,
      eligible_school_ids uuid[]);
    alter table public.scholarships enable row level security;
    create policy scholarships_read on public.scholarships for select to authenticated using (true);
    create policy scholarships_owner_write on public.scholarships for update to authenticated
      using (created_by = auth.uid()) with check (created_by = auth.uid());
    create table public.applications (
      id uuid primary key, user_id uuid references public.profiles(id),
      scholarship_id uuid references public.scholarships(id), status text);
    create table public.notifications (
      id uuid primary key default gen_random_uuid(), user_id uuid not null, title text not null,
      message text not null, type text not null default 'application_update', target_id text,
      is_read boolean not null default false, created_at timestamptz not null default now());

    create function public.organization_role(p_organization_id uuid)
    returns text language sql stable security definer set search_path = '' as $$
      select m.role from public.organization_memberships m
      join public.profiles p on p.id = m.user_id
      where m.user_id = auth.uid() and m.organization_id = p_organization_id
        and m.active and p.role = 'provider' and p.status = 'active'
    $$;
    create function public.can_review_scholarship(p_scholarship_id uuid)
    returns boolean language sql stable security definer set search_path = '' as $$
      select exists (
        select 1 from public.scholarships s join public.profiles p on p.id = s.created_by
        where s.id = p_scholarship_id and (
          public.organization_role(s.created_by) in ('org_admin', 'reviewer')
          or (s.created_by = auth.uid() and p.role = 'provider' and p.provider_type = 'individual'
              and p.status = 'active' and exists (select 1 from public.provider_verifications pv
                where pv.user_id = auth.uid() and pv.provider_type = 'individual' and pv.status = 'approved'))));
    $$;
    create view public.provider_applicant_profiles with (security_barrier = true) as
    select p.id, p.full_name, p.school, p.course, p.year_level, p.gpa, p.region,
      p.province, p.city_municipality, p.setup_complete, p.monthly_family_income
    from public.profiles p where public.is_admin() or exists (
      select 1 from public.applications a where a.user_id = p.id
        and a.status not in ('draft', 'withdrawn') and public.can_review_scholarship(a.scholarship_id));
    create function public.get_applicant_profile(p_user_id uuid)
    returns table (id uuid, full_name text, school text, course text, year_level int,
      gpa numeric, region text, province text, city_municipality text, setup_complete boolean, monthly_family_income numeric)
    language sql stable security definer set search_path = '' as $$
      select * from public.provider_applicant_profiles p where p.id = p_user_id
    $$;

    grant usage on schema public, auth to authenticated, anon, service_role;
    grant select, insert, update, delete on all tables in schema public to authenticated, anon;
    alter default privileges in schema public grant select, insert, update, delete on tables to authenticated, anon;
    alter default privileges in schema public grant execute on functions to anon, authenticated;
    revoke all on public.provider_applicant_profiles from public, anon;
    revoke insert, update, delete, truncate, references, trigger on public.provider_applicant_profiles from authenticated;

    insert into public.profiles (id, role, provider_type, status, full_name) values
      ('${admin}','admin',null,'active','Admin'),
      ('${lgu}','provider','individual','active','Ormoc LGU Office'),
      ('${outsider}','provider','individual','active','Outside Sponsor');
    insert into public.provider_verifications (user_id, provider_type, status) values
      ('${lgu}','individual','approved'), ('${outsider}','individual','approved');
  `);

  // Legacy row with untrimmed whitespace, present before 0054 (NOT VALID must not block).
  const student = (uid, name, city) => db.exec(`
    insert into public.profiles (id, role, status, full_name, birth_date, gender, phone, email, course, year_level,
      gpa, gpa_scale, region, city_municipality, monthly_family_income, has_disability, is_indigenous, guardian_name)
    values ('${uid}','student','active','${name}',current_date - interval '20 years','female','09170000000',
      '${uid}@example.com','BS Computer Science',2,1.75,'five_point','Region VIII',${city},12000,true,true,'Guardian');`);
  await student(ormocCogon, 'Ormoc Cogon', `'Ormoc City'`);
  await student(ormocLower, 'Ormoc Lower', `'  ormoc   city '`);
  await student(ormocOtherBrgy, 'Ormoc Linao', `'Ormoc City'`);
  await student(tacloban, 'Tacloban Cogon', `'Tacloban City'`);
  await student(noResidency, 'No Residency', 'null');
  await student(draftApplicant, 'Draft Applicant', `'Ormoc City'`);
  await student(withdrawnApplicant, 'Withdrawn Applicant', `'Ormoc City'`);
  await student(submittedApplicant, 'Submitted Applicant', `'Ormoc City'`);
  await student(legacy, 'Legacy Student', `' Ormoc City  '`);

  const migration = async (name) => db.exec(await readFile(new URL(`../supabase/migrations/${name}`, import.meta.url), 'utf8'));
  await migration('0053_student_portfolio_and_suggested_scholars.sql');
  await migration('0054_lgu_barangay_and_masterlist.sql');

  // ---------------- Residency columns ----------------
  const setResidency = (uid, city, brgy) => as(uid, () => db.query(
    'update public.profiles set city_municipality = $2, barangay = $3 where id = $1 returning city_municipality, barangay',
    [uid, city, brgy]));

  await check('legacy untrimmed city row survived the migration (NOT VALID constraint)', async () => {
    const { rows } = await db.query('select city_municipality, barangay from public.profiles where id = $1', [ormocLower]);
    assert.deepEqual(rows[0], { city_municipality: '  ormoc   city ', barangay: null });
  });
  await check('legacy untrimmed row can still save an unrelated column, and is normalized', async () => {
    const { rows } = await as(legacy, () => db.query(
      "update public.profiles set full_name = 'Legacy Renamed' where id = $1 returning city_municipality", [legacy]));
    assert.deepEqual(rows[0], { city_municipality: 'Ormoc City' });
  });
  await check('student saves city/barangay; values are trimmed and whitespace collapsed', async () => {
    const { rows } = await setResidency(ormocCogon, '  Ormoc   City ', ' Cogon ');
    assert.deepEqual(rows[0], { city_municipality: 'Ormoc City', barangay: 'Cogon' });
    const r2 = await setResidency(ormocLower, '  ormoc   city ', 'COGON');
    assert.deepEqual(r2.rows[0], { city_municipality: 'ormoc city', barangay: 'COGON' });
    await setResidency(ormocOtherBrgy, 'Ormoc City', 'Linao');
    await setResidency(tacloban, 'Tacloban City', 'Cogon');
    for (const uid of [draftApplicant, withdrawnApplicant, submittedApplicant]) {
      await setResidency(uid, 'Ormoc City', 'Cogon');
    }
  });
  await check('blank city/barangay are stored as NULL', async () => {
    const { rows } = await setResidency(noResidency, '   ', '');
    assert.deepEqual(rows[0], { city_municipality: null, barangay: null });
  });
  await check('city and barangay are limited to 100 characters', async () => {
    const { rows } = await setResidency(noResidency, 'C'.repeat(100), 'B'.repeat(100));
    assert.equal(rows[0].city_municipality.length, 100);
    await assert.rejects(() => setResidency(noResidency, 'C'.repeat(101), null), /profiles_city_municipality_valid/);
    await assert.rejects(() => setResidency(noResidency, null, 'B'.repeat(101)), /profiles_barangay_valid/);
    await assert.rejects(() => setResidency(noResidency, 'Ormoc\u0007City', null), /profiles_city_municipality_valid/);
    await setResidency(noResidency, null, null);
  });
  await check('a student cannot set another student\'s residency (RLS still applies)', async () => {
    const { rows } = await as(tacloban, () => db.query(
      "update public.profiles set barangay = 'Hacked' where id = $1 returning id", [ormocCogon]));
    assert.equal(rows.length, 0);
    const { rows: check } = await db.query('select barangay from public.profiles where id = $1', [ormocCogon]);
    assert.equal(check[0].barangay, 'Cogon');
  });

  // ---------------- Scholarship residency restrictions ----------------
  await db.exec(`
    insert into public.scholarships (id, title, created_by, deadline, required_cities, required_barangays) values
      ('${schOpen}','Open Grant','${lgu}',current_date + 30, null, null),
      ('${schCity}','Ormoc City Grant','${lgu}',current_date + 30, array[' Ormoc  City ','ormoc city',''], null),
      ('${schCityBrgy}','Ormoc Cogon Grant','${lgu}',current_date + 30, array['Ormoc City'], array['Cogon']),
      ('${schEmpty}','Empty Lists Grant','${lgu}',current_date + 30, '{}', array['  ']),
      ('${schBrgyOnly}','Cogon Anywhere Grant','${lgu}',current_date + 30, null, array['cogon']);
  `);
  await check('scholarship residency lists are cleaned, de-duplicated, and empty becomes NULL', async () => {
    const { rows } = await db.query('select id, required_cities, required_barangays from public.scholarships order by id');
    const byId = Object.fromEntries(rows.map((r) => [r.id, r]));
    assert.deepEqual(byId[schCity].required_cities, ['Ormoc City']);
    assert.equal(byId[schEmpty].required_cities, null);
    assert.equal(byId[schEmpty].required_barangays, null);
    assert.equal(byId[schOpen].required_cities, null);
  });
  await check('scholarship residency lists enforce entry length and count limits', async () => {
    const upd = (col, arr) => as(lgu, () => db.query(`update public.scholarships set ${col} = $2 where id = $1`, [schOpen, arr]));
    await assert.rejects(() => upd('required_cities', ['x'.repeat(101)]), /scholarships_required_cities_valid/);
    await assert.rejects(() => upd('required_barangays', Array.from({ length: 51 }, (_, i) => `B${i}`)), /scholarships_required_barangays_valid/);
    await upd('required_cities', Array.from({ length: 50 }, (_, i) => `City ${i}`));
    await upd('required_cities', null);
  });

  // ---------------- Provider applicant view ----------------
  await db.exec(`
    insert into public.applications (id, user_id, scholarship_id, status) values
      ('${A(1)}','${submittedApplicant}','${schCity}','submitted'),
      ('${A(2)}','${draftApplicant}','${schCity}','draft'),
      ('${A(3)}','${withdrawnApplicant}','${schCity}','withdrawn');
  `);
  await check('provider_applicant_profiles exposes city_municipality and barangay, no sensitive columns', async () => {
    const { rows, fields } = await as(lgu, () => db.query('select * from public.provider_applicant_profiles'));
    const cols = fields.map((f) => f.name);
    assert.ok(cols.includes('city_municipality') && cols.includes('barangay'));
    for (const c of SENSITIVE) assert.ok(!cols.includes(c), `view leaks ${c}`);
    assert.deepEqual(cols, ['id', 'full_name', 'school', 'course', 'year_level', 'gpa', 'region', 'province',
      'city_municipality', 'setup_complete', 'monthly_family_income', 'bio', 'portfolio_links', 'showcase_items', 'barangay']);
    assert.deepEqual(rows.map((r) => r.id), [submittedApplicant]);
    assert.equal(rows[0].city_municipality, 'Ormoc City');
    assert.equal(rows[0].barangay, 'Cogon');
  });
  await check('draft and withdrawn applicants stay hidden; unrelated providers see nothing', async () => {
    const { rows } = await as(lgu, () => db.query(
      'select id from public.provider_applicant_profiles where id = any($1)', [[draftApplicant, withdrawnApplicant]]));
    assert.equal(rows.length, 0);
    const { rows: r2 } = await as(outsider, () => db.query('select id from public.provider_applicant_profiles'));
    assert.equal(r2.length, 0);
  });
  await check('anon cannot read the view; authenticated cannot write it', async () => {
    await as(null, () => assert.rejects(() => db.query('select * from public.provider_applicant_profiles'), /permission denied/));
    await as(lgu, () => assert.rejects(() => db.query(
      `update public.provider_applicant_profiles set barangay = 'X' where id = '${submittedApplicant}'`), /permission denied/));
  });
  await check('get_applicant_profile keeps its exact 11-column return shape', async () => {
    const { rows, fields } = await as(lgu, () => db.query('select * from public.get_applicant_profile($1)', [submittedApplicant]));
    assert.deepEqual(fields.map((f) => f.name), ['id', 'full_name', 'school', 'course', 'year_level', 'gpa', 'region',
      'province', 'city_municipality', 'setup_complete', 'monthly_family_income']);
    assert.equal(rows.length, 1);
    const { rows: none } = await as(lgu, () => db.query('select * from public.get_applicant_profile($1)', [draftApplicant]));
    assert.equal(none.length, 0);
  });

  // ---------------- Suggested scholars residency filter ----------------
  for (const uid of [ormocCogon, ormocLower, ormocOtherBrgy, tacloban, noResidency]) {
    await as(uid, () => db.query('update public.profiles set discoverable_by_sponsors = true where id = $1', [uid]));
  }
  const suggest = async (sch) => {
    const { rows, fields } = await as(lgu, () => db.query('select * from public.suggested_scholars_for_scholarship($1)', [sch]));
    return { ids: new Set(rows.map((r) => r.id)), cols: fields.map((f) => f.name) };
  };
  const OPTED = [ormocCogon, ormocLower, ormocOtherBrgy, tacloban, noResidency];

  await check('unrestricted (NULL) scholarship leaves suggestions open to every residency', async () => {
    const { ids } = await suggest(schOpen);
    for (const uid of OPTED) assert.ok(ids.has(uid), `missing ${uid}`);
  });
  await check('empty residency lists behave as unrestricted', async () => {
    const { ids } = await suggest(schEmpty);
    for (const uid of OPTED) assert.ok(ids.has(uid));
  });
  await check('required_cities "Ormoc City" matches "ormoc city" case-insensitively and excludes Tacloban/unset', async () => {
    const { ids } = await suggest(schCity);
    assert.deepEqual([...ids].sort(), [ormocCogon, ormocLower, ormocOtherBrgy].sort());
  });
  await check('city + barangay restriction narrows to the barangay (COGON matches Cogon)', async () => {
    const { ids } = await suggest(schCityBrgy);
    assert.deepEqual([...ids].sort(), [ormocCogon, ormocLower].sort());
  });
  await check('barangay-only restriction applies across cities (documented: pair with required_cities)', async () => {
    const { ids } = await suggest(schBrgyOnly);
    assert.deepEqual([...ids].sort(), [ormocCogon, ormocLower, tacloban].sort());
  });
  await check('suggested scholars return shape is unchanged and never includes residency or sensitive columns', async () => {
    const { cols } = await suggest(schCity);
    assert.deepEqual(cols, ['id', 'full_name', 'school', 'course', 'year_level', 'gpa', 'gpa_scale', 'region', 'bio',
      'portfolio_links', 'showcase_items']);
  });
  await check('suggestions remain unavailable to unrelated providers and anon', async () => {
    await as(outsider, () => assert.rejects(() => db.query('select * from public.suggested_scholars_for_scholarship($1)', [schCity]), /unavailable/));
    await as(null, () => assert.rejects(() => db.query('select * from public.suggested_scholars_for_scholarship($1)', [schCity]), /permission denied/));
  });
  await check('helper place_matches treats NULL value as non-matching only when restricted', async () => {
    const { rows } = await db.query(`select public.place_matches(null, null) a, public.place_matches(null, '{}') b,
      public.place_matches(null, array['Ormoc City']) c, public.place_matches(' ORMOC  city', array['Ormoc City']) d`);
    assert.deepEqual(rows[0], { a: true, b: true, c: false, d: true });
  });

  console.log(`\n${passed} checks passed`);
} catch (error) {
  console.error(`\nFAILED after ${passed} passing checks`);
  console.error(error);
  process.exitCode = 1;
} finally {
  await db.close();
}
