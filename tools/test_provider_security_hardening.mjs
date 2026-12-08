// Local PGlite checks for migration 0056 (provider security hardening):
//   H1 list_scholarship_reviews holds back individual reviews below 5;
//   H2 guard_application_workflow enforces LGU residency on submission;
//   H3 suggested_scholars_for_scholarship is owner-only and first-name-only;
//   H4 disbursements: no client UPDATE/DELETE, admin SELECT via is_admin().
// Applies the real 0053, 0054, 0055 and 0056 files on top of a minimal
// reproduction of the relevant live tables, helper functions, Supabase's
// broad default grants and the 0016 disbursement policies. It is not a
// substitute for verification against the live project.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';

const require = createRequire('C:/scholaris/scratch/cycle-testing/dummy.js');
const { PGlite } = require('@electric-sql/pglite');
const db = new PGlite();

const id = (prefix, n) => `${prefix}-0000-0000-0000-${String(n).padStart(12, '0')}`;
const U = (n) => id('56000000', n);
const S = (n) => id('66000000', n);
const A = (n) => id('76000000', n);

const admin = U(1);
const disabledAdmin = U(2);
const indiv = U(3); // verified individual owner
const org = U(4); // verified organization principal
const orgAdmin = U(5);
const orgReviewer = U(6);
const outsider = U(7); // verified individual, owns nothing here
const resident = U(10); // Ormoc City / Cogon
const otherBrgy = U(11); // Ormoc City / Linao
const otherCity = U(12); // Tacloban City / Cogon
const noResidency = U(13);
const scout1 = U(14); // discoverable adult, multi-word name
const scout2 = U(15); // discoverable adult, blank name
const scout3 = U(16); // discoverable adult, very long first name
const reviewers = [U(20), U(21), U(22), U(23), U(24), U(25)];

const schOpen = S(1); // individual-owned, no residency restriction
const schCity = S(2); // Ormoc City only
const schCityBrgy = S(3); // Ormoc City + Cogon
const schOrg = S(4); // organization-owned, open
const schReviewsFew = S(5); // 4 published reviews (+1 hidden)
const schReviewsMany = S(6); // 5 published reviews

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
      is_active boolean default true, deadline date not null default current_date + 30, min_gpa numeric default 0,
      max_monthly_income numeric, required_year_levels int[], required_courses text[],
      location_restriction text, for_pwd boolean default false, for_indigenous boolean default false,
      eligible_school_ids uuid[]);
    alter table public.scholarships enable row level security;
    create policy scholarships_read on public.scholarships for select to authenticated using (true);
    create table public.applications (
      id uuid primary key default gen_random_uuid(), user_id uuid references public.profiles(id),
      scholarship_id uuid references public.scholarships(id), status text, notes text,
      applied_at timestamptz, endorsed_by uuid, endorsed_at timestamptz, decided_by uuid, decided_at timestamptz);
    alter table public.applications enable row level security;
    create policy applications_own_read on public.applications for select to authenticated using (user_id = auth.uid());
    create policy applications_own_insert on public.applications for insert to authenticated
      with check (user_id = auth.uid() and status in ('draft', 'submitted'));
    create policy applications_own_update on public.applications for update to authenticated
      using (user_id = auth.uid()) with check (user_id = auth.uid());
    create table public.notifications (
      id uuid primary key default gen_random_uuid(), user_id uuid not null, title text not null,
      message text not null, type text not null default 'application_update', target_id text,
      is_read boolean not null default false, created_at timestamptz not null default now());
    create table public.audit_logs (
      id uuid primary key default gen_random_uuid(), actor_id uuid, actor_email text,
      actor_role text not null default 'unknown', action text not null, target_type text not null,
      target_id text, details jsonb default '{}'::jsonb, ip_address text,
      created_at timestamptz not null default now());

    -- 0016 disbursements table and policies (0051 already revoked INSERT).
    create table public.disbursements (
      id uuid primary key default gen_random_uuid(),
      application_id uuid not null references public.applications(id),
      scholarship_id uuid not null references public.scholarships(id),
      recipient_id uuid not null references public.profiles(id),
      amount numeric not null check (amount > 0),
      status text not null default 'pending', notes text,
      created_at timestamptz not null default now(), updated_at timestamptz not null default now());
    alter table public.disbursements enable row level security;
    create policy "admins_full_access_disbursements" on public.disbursements for all to authenticated
      using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'))
      with check (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));
    create policy "recipients_read_own_disbursements" on public.disbursements for select to authenticated
      using (recipient_id = auth.uid());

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
    -- The guard exempts this function's owner; a stub keeps the regprocedure valid.
    create function public.review_application(uuid, text, text, jsonb, text) returns void
      language sql as $$ select $$;

    grant usage on schema public, auth to authenticated, anon, service_role;
    -- Reproduce Supabase's broad default grants (migrations must narrow them).
    grant select, insert, update, delete, truncate on all tables in schema public to authenticated, anon;
    alter default privileges in schema public grant select, insert, update, delete on tables to authenticated, anon;
    alter default privileges in schema public grant execute on functions to anon, authenticated;
    revoke all on public.audit_logs from anon, authenticated;
    revoke insert on public.disbursements from public, anon, authenticated;
    revoke all on public.provider_applicant_profiles from public, anon;
    revoke insert, update, delete, truncate, references, trigger on public.provider_applicant_profiles from authenticated;

    insert into public.profiles (id, role, provider_type, status, full_name) values
      ('${admin}','admin',null,'active','Admin'),
      ('${disabledAdmin}','admin',null,'disabled','Old Admin'),
      ('${indiv}','provider','individual','active','Ormoc LGU Office'),
      ('${org}','provider','organization','active','Verified Org'),
      ('${orgAdmin}','provider','organization','active','Org Admin'),
      ('${orgReviewer}','provider','organization','active','Org Reviewer'),
      ('${outsider}','provider','individual','active','Outside Sponsor');
    insert into public.provider_verifications (user_id, provider_type, status) values
      ('${indiv}','individual','approved'), ('${org}','organization','approved'),
      ('${outsider}','individual','approved');
    insert into public.organization_memberships values
      ('${orgAdmin}','${org}','org_admin',true), ('${orgReviewer}','${org}','reviewer',true);
  `);

  const student = (uid, name) => db.exec(`
    insert into public.profiles (id, role, status, full_name, birth_date, gender, phone, email, course,
      year_level, gpa, gpa_scale, region, monthly_family_income)
    values ('${uid}','student','active',$$${name}$$,current_date - interval '20 years','female','09170000000',
      '${uid}@example.com','BS Computer Science',2,1.75,'five_point','Region VIII',12000);`);
  for (const [uid, name] of [[resident, 'Maria Clara Santos'], [otherBrgy, 'Jose Linao'],
    [otherCity, 'Andres Tacloban'], [noResidency, 'No Residency'], [scout1, '  Gabriela   Silang Dela Cruz '],
    [scout2, '   '], [scout3, 'X'.repeat(60) + ' Long']]) {
    await student(uid, name);
  }
  for (const [i, uid] of reviewers.entries()) await student(uid, `Reviewer ${i}`);

  const migration = async (name) => db.exec(await readFile(new URL(`../supabase/migrations/${name}`, import.meta.url), 'utf8'));
  await migration('0053_student_portfolio_and_suggested_scholars.sql');
  await migration('0054_lgu_barangay_and_masterlist.sql');
  await migration('0055_verified_reviews_and_community.sql');
  await migration('0056_provider_security_hardening.sql');
  // 0024 attached the guard to applications; reproduce the trigger binding.
  await db.exec(`create trigger guard_application_workflow before insert or update on public.applications
    for each row execute function public.guard_application_workflow();`);

  await db.exec(`
    update public.profiles set city_municipality = 'Ormoc City', barangay = 'Cogon' where id = '${resident}';
    update public.profiles set city_municipality = '  ormoc   city ', barangay = 'Linao' where id = '${otherBrgy}';
    update public.profiles set city_municipality = 'Tacloban City', barangay = 'Cogon' where id = '${otherCity}';
    update public.profiles set discoverable_by_sponsors = true, city_municipality = 'Ormoc City', barangay = 'Cogon'
      where id in ('${scout1}','${scout2}','${scout3}');
    insert into public.scholarships (id, title, created_by, required_cities, required_barangays) values
      ('${schOpen}','Open Grant','${indiv}',null,null),
      ('${schCity}','Ormoc City Grant','${indiv}',array['Ormoc City'],null),
      ('${schCityBrgy}','Cogon Grant','${indiv}',array['Ormoc City'],array['Cogon']),
      ('${schOrg}','Org Grant','${org}',null,null),
      ('${schReviewsFew}','Few Reviews','${indiv}',null,null),
      ('${schReviewsMany}','Many Reviews','${indiv}',null,null);
  `);

  // ---------------- H1. Reviews threshold ----------------
  const addReview = (sch, uid, status = 'published') => db.query(
    `insert into public.scholarship_reviews (scholarship_id, student_id, clarity_rating, communication_rating,
      process_rating, status) values ($1,$2,4,4,4,$3)`, [sch, uid, status]);
  for (const uid of reviewers.slice(0, 4)) await addReview(schReviewsFew, uid);
  await addReview(schReviewsFew, reviewers[4], 'hidden');
  for (const uid of reviewers.slice(0, 5)) await addReview(schReviewsMany, uid);
  const list = (user, sch) => as(user, () => db.query('select * from public.list_scholarship_reviews($1)', [sch]));

  await check('H1 below 5 published reviews, other readers see no individual reviews', async () => {
    for (const user of [indiv, outsider, resident, admin]) {
      assert.equal((await list(user, schReviewsFew)).rows.length, 0, `user ${user}`);
    }
  });
  await check('H1 a hidden review does not count toward the threshold', async () => {
    const { rows } = await db.query(`select count(*)::int n from public.scholarship_reviews where scholarship_id = $1`, [schReviewsFew]);
    assert.equal(rows[0].n, 5);
    assert.equal((await list(outsider, schReviewsFew)).rows.length, 0);
  });
  await check('H1 below the threshold a reviewer still sees exactly their own review', async () => {
    const { rows } = await list(reviewers[0], schReviewsFew);
    assert.equal(rows.length, 1);
    assert.equal(rows[0].is_mine, true);
  });
  await check('H1 the author of a hidden review does not see it', async () => {
    assert.equal((await list(reviewers[4], schReviewsFew)).rows.length, 0);
  });
  await check('H1 at 5 published reviews all are listed, with is_mine only on the caller', async () => {
    const { rows } = await list(outsider, schReviewsMany);
    assert.equal(rows.length, 5);
    assert.ok(rows.every((r) => r.is_mine === false));
    const own = await list(reviewers[2], schReviewsMany);
    assert.equal(own.rows.length, 5);
    assert.equal(own.rows.filter((r) => r.is_mine).length, 1);
    assert.ok(!Object.keys(rows[0]).includes('student_id'));
  });
  await check('H1 anonymous callers cannot list reviews', async () => {
    await as(null, () => assert.rejects(() => db.query('select * from public.list_scholarship_reviews($1)', [schReviewsMany]), /permission denied/));
  });

  // ---------------- H2. Residency on submission ----------------
  const insertApp = (user, sch, status) => as(user, () => db.query(
    'insert into public.applications (user_id, scholarship_id, status) values ($1,$2,$3) returning id', [user, sch, status]));
  const submitDraft = (user, appId) => as(user, () => db.query(
    "update public.applications set status = 'submitted' where id = $1 returning id", [appId]));

  await check('H2 resident may submit directly to city and city+barangay restricted grants', async () => {
    assert.equal((await insertApp(resident, schCity, 'submitted')).rows.length, 1);
    assert.equal((await insertApp(resident, schCityBrgy, 'submitted')).rows.length, 1);
  });
  await check('H2 city matching is case/whitespace-insensitive', async () => {
    assert.equal((await insertApp(otherBrgy, schCity, 'submitted')).rows.length, 1);
  });
  await check('H2 direct submitted INSERT is refused for wrong barangay, wrong city and missing residency', async () => {
    await assert.rejects(() => insertApp(otherBrgy, schCityBrgy, 'submitted'), (e) => e.code === 'P0005' && /Residency requirement/.test(e.message));
    await assert.rejects(() => insertApp(otherCity, schCity, 'submitted'), (e) => e.code === 'P0005');
    await assert.rejects(() => insertApp(otherCity, schCityBrgy, 'submitted'), (e) => e.code === 'P0005');
    await assert.rejects(() => insertApp(noResidency, schCity, 'submitted'), (e) => e.code === 'P0005');
  });
  await check('H2 unrestricted scholarships accept any residency, including none', async () => {
    assert.equal((await insertApp(noResidency, schOpen, 'submitted')).rows.length, 1);
    assert.equal((await insertApp(otherCity, schOpen, 'submitted')).rows.length, 1);
  });
  await check('H2 drafts may be saved, but draft -> submitted is refused for non-residents', async () => {
    const { rows } = await insertApp(otherCity, schCityBrgy, 'draft');
    assert.equal(rows.length, 1);
    await assert.rejects(() => submitDraft(otherCity, rows[0].id), (e) => e.code === 'P0005');
    const after = await db.query('select status from public.applications where id = $1', [rows[0].id]);
    assert.equal(after.rows[0].status, 'draft');
  });
  await check('H2 draft -> submitted succeeds once the student\'s residency matches', async () => {
    const { rows } = await insertApp(noResidency, schCityBrgy, 'draft');
    await assert.rejects(() => submitDraft(noResidency, rows[0].id), (e) => e.code === 'P0005');
    await db.exec(`update public.profiles set city_municipality = 'ORMOC CITY', barangay = ' cogon ' where id = '${noResidency}'`);
    assert.equal((await submitDraft(noResidency, rows[0].id)).rows.length, 1);
  });
  await check('H2 non-submission updates (withdraw) are unaffected by residency', async () => {
    const { rows } = await db.query(`select id from public.applications where user_id = $1 and scholarship_id = $2`, [otherBrgy, schCity]);
    await db.exec(`update public.profiles set city_municipality = 'Tacloban City' where id = '${otherBrgy}'`);
    const r = await as(otherBrgy, () => db.query("update public.applications set status = 'withdrawn' where id = $1 returning status", [rows[0].id]));
    assert.equal(r.rows[0].status, 'withdrawn');
  });
  await check('H2 existing workflow guards still hold (server-managed fields, closed scholarship)', async () => {
    await assert.rejects(() => as(resident, () => db.query(
      "insert into public.applications (user_id, scholarship_id, status, endorsed_by) values ($1,$2,'submitted',$1)", [resident, schOpen])), /server-managed/);
    const { rows } = await insertApp(resident, schOrg, 'draft');
    await db.exec(`update public.scholarships set is_active = false where id = '${schOrg}'`);
    await assert.rejects(() => submitDraft(resident, rows[0].id), (e) => e.code === 'P0004');
    await db.exec(`update public.scholarships set is_active = true where id = '${schOrg}'`);
  });
  await check('H2 guard function is not directly executable by clients', async () => {
    const { rows } = await db.query(`select has_function_privilege('authenticated', 'public.guard_application_workflow()', 'execute') a,
      has_function_privilege('anon', 'public.guard_application_workflow()', 'execute') b`);
    assert.deepEqual(rows[0], { a: false, b: false });
  });

  // ---------------- H3. Suggested scholars ----------------
  const suggest = (user, sch) => as(user, () => db.query('select * from public.suggested_scholars_for_scholarship($1)', [sch]));

  await check('H3 individual owner and org admin may scout', async () => {
    assert.ok((await suggest(indiv, schOpen)).rows.length >= 3);
    assert.ok((await suggest(orgAdmin, schOrg)).rows.length >= 3);
  });
  await check('H3 org reviewers, outsiders, students and anonymous callers are refused', async () => {
    const { rows } = await as(orgReviewer, () => db.query('select public.scholarship_scouting_role($1) r', [schOrg]));
    assert.equal(rows[0].r, 'reviewer');
    await assert.rejects(() => suggest(orgReviewer, schOrg), (e) => e.code === '42501');
    await assert.rejects(() => suggest(outsider, schOpen), (e) => e.code === '42501');
    await assert.rejects(() => suggest(resident, schOpen), (e) => e.code === '42501');
    await as(null, () => assert.rejects(() => db.query('select * from public.suggested_scholars_for_scholarship($1)', [schOpen]), /permission denied/));
  });
  await check('H3 full_name is masked to the first given name (max 40 chars, "Scholar" fallback)', async () => {
    const byId = Object.fromEntries((await suggest(indiv, schOpen)).rows.map((r) => [r.id, r.full_name]));
    assert.equal(byId[scout1], 'Gabriela');
    assert.equal(byId[scout2], 'Scholar');
    assert.equal(byId[scout3], 'X'.repeat(40));
    for (const name of Object.values(byId)) assert.ok(!name.includes(' '), name);
  });
  await check('H3 return shape is unchanged and excludes sensitive columns', async () => {
    const { fields } = await suggest(indiv, schOpen);
    assert.deepEqual(fields.map((f) => f.name), ['id', 'full_name', 'school', 'course', 'year_level', 'gpa',
      'gpa_scale', 'region', 'bio', 'portfolio_links', 'showcase_items']);
  });
  await check('H3 residency filter from 0054 is preserved', async () => {
    const ids = (await suggest(indiv, schCityBrgy)).rows.map((r) => r.id);
    assert.ok(ids.includes(scout1));
    assert.ok(!ids.includes(otherCity));
  });

  // ---------------- H4. Disbursements ----------------
  const { rows: [awardedApp] } = await db.query(
    `insert into public.applications (id, user_id, scholarship_id, status) values ('${A(1)}','${resident}','${schOpen}','approved') returning id`);
  const { rows: [disb] } = await db.query(
    `insert into public.disbursements (application_id, scholarship_id, recipient_id, amount) values ($1,$2,$3,1000) returning id`,
    [awardedApp.id, schOpen, resident]);

  await check('H4 clients have no UPDATE/DELETE/TRUNCATE/INSERT privilege on disbursements', async () => {
    for (const role of ['authenticated', 'anon']) {
      for (const priv of ['UPDATE', 'DELETE', 'TRUNCATE', 'INSERT']) {
        const { rows } = await db.query('select has_table_privilege($1, $2, $3) p', [role, 'public.disbursements', priv]);
        assert.equal(rows[0].p, false, `${role} ${priv}`);
      }
    }
  });
  await check('H4 admin direct UPDATE and DELETE are refused; provider too', async () => {
    for (const user of [admin, indiv]) {
      await as(user, () => assert.rejects(() => db.query("update public.disbursements set status = 'released' where id = $1", [disb.id]), /permission denied/));
      await as(user, () => assert.rejects(() => db.query('delete from public.disbursements where id = $1', [disb.id]), /permission denied/));
    }
    const { rows } = await db.query('select status from public.disbursements where id = $1', [disb.id]);
    assert.equal(rows[0].status, 'pending');
  });
  await check('H4 active admin and the recipient can read; disabled admin and providers cannot', async () => {
    const read = (user) => as(user, () => db.query('select id from public.disbursements'));
    assert.equal((await read(admin)).rows.length, 1);
    assert.equal((await read(resident)).rows.length, 1);
    assert.equal((await read(disabledAdmin)).rows.length, 0);
    assert.equal((await read(indiv)).rows.length, 0);
    assert.equal((await read(otherCity)).rows.length, 0);
  });
  await check('H4 the old role-only FOR ALL admin policy is gone', async () => {
    const { rows } = await db.query(`select policyname, cmd from pg_policies where tablename = 'disbursements' order by policyname`);
    assert.deepEqual(rows, [
      { policyname: 'admins_read_disbursements', cmd: 'SELECT' },
      { policyname: 'recipients_read_own_disbursements', cmd: 'SELECT' },
    ]);
  });

  console.log(`\n${passed} checks passed`);
} catch (error) {
  console.error(error);
  process.exitCode = 1;
} finally {
  await db.close();
}
