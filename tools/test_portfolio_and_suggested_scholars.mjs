// Local PGlite checks for migration 0053 (student showcase, minor-safe
// sponsor opt-in, provider applicant view, Suggested Scholars and
// invitations). Uses a minimal reproduction of the relevant live tables,
// helper functions (0024/0027 definitions), grants and policies; it is not a
// substitute for verification against the live project.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFile } from 'node:fs/promises';

const require = createRequire('C:/scholaris/scratch/cycle-testing/dummy.js');
const { PGlite } = require('@electric-sql/pglite');
const db = new PGlite();

const id = (prefix, n) => `${prefix}-0000-0000-0000-${String(n).padStart(12, '0')}`;
const U = (n) => id('50000000', n);
const S = (n) => id('60000000', n);
const A = (n) => id('70000000', n);

const admin = U(1);
const indiv = U(2); // verified individual sponsor
const indivUnverified = U(3);
const orgAdmin = U(4); // verified organization (principal)
const orgReviewer = U(5);
const orgUnverified = U(6); // organization admin whose verification is pending
const adult = U(10); // opted-in adult, eligible
const adult2 = U(11); // opted-in adult, invited later
const minor = U(12);
const noBirth = U(13);
const notOptedIn = U(14);
const appliedAdult = U(15); // submitted application
const draftAdult = U(16); // draft application (non-withdrawn → excluded)
const withdrawnAdult = U(17); // withdrawn application (still suggested)
const wrongCourse = U(18);
const deactivated = U(19);
const forcedMinor = U(20); // minor forced into opt-in behind the trigger's back
const otherStudent = U(21);

const schIndiv = S(1);
const schOrg = S(2);
const schClosed = S(3);
const schInactive = S(4);
const schUnverifiedIndiv = S(5);
const schUnverifiedOrg = S(6);

async function as(user, fn) {
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try { return await fn(); } finally { await db.exec('reset role'); }
}

let passed = 0;
async function check(name, fn) { await fn(); passed++; console.log(`ok - ${name}`); }

const SENSITIVE = ['birth_date', 'phone', 'email', 'gender', 'has_disability', 'is_indigenous',
  'guardian_name', 'guardian_relationship', 'guardian_mobile', 'guardian_consent_at',
  'monthly_family_income', 'discoverable_by_sponsors', 'school_id'];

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
    create table public.applications (
      id uuid primary key, user_id uuid references public.profiles(id),
      scholarship_id uuid references public.scholarships(id), status text);
    create table public.notifications (
      id uuid primary key default gen_random_uuid(), user_id uuid not null, title text not null,
      message text not null, type text not null default 'application_update', target_id text,
      is_read boolean not null default false, created_at timestamptz not null default now());
    alter table public.notifications enable row level security;
    create policy notifications_select_by_owner on public.notifications for select to authenticated
      using (auth.uid() = user_id or public.is_admin());

    -- 0024 / 0027 helper definitions.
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
    -- 0024 view and RPC, with the 0020 grants.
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
    -- Reproduce Supabase's broad default table grants, then the 0020/0023 narrowing.
    grant select, insert, update, delete on all tables in schema public to authenticated, anon;
    alter default privileges in schema public grant select, insert, update, delete on tables to authenticated, anon;
    alter default privileges in schema public grant execute on functions to anon, authenticated;
    revoke all on public.provider_applicant_profiles from public, anon;
    revoke insert, update, delete, truncate, references, trigger on public.provider_applicant_profiles from authenticated;
    revoke all on public.notifications from public, anon;
    revoke delete on public.notifications from authenticated;

    insert into public.schools values ('${id('80000000', 1)}');
    insert into public.profiles (id, role, provider_type, status, full_name) values
      ('${admin}','admin',null,'active','Admin'),
      ('${indiv}','provider','individual','active','Verified Sponsor'),
      ('${indivUnverified}','provider','individual','active','Pending Sponsor'),
      ('${orgAdmin}','provider','organization','active','Verified Org'),
      ('${orgReviewer}','provider','organization','active','Org Reviewer'),
      ('${orgUnverified}','provider','organization','active','Pending Org');
    insert into public.provider_verifications (user_id, provider_type, status) values
      ('${indiv}','individual','approved'), ('${indivUnverified}','individual','pending'),
      ('${orgAdmin}','organization','approved'), ('${orgUnverified}','organization','pending');
    insert into public.organization_memberships values
      ('${orgAdmin}','${orgAdmin}','org_admin',true), ('${orgReviewer}','${orgAdmin}','reviewer',true),
      ('${orgUnverified}','${orgUnverified}','org_admin',true);
    insert into public.scholarships (id, title, created_by, is_active, deadline, required_courses) values
      ('${schIndiv}','Sponsor Grant','${indiv}',true,current_date + 30, array['BS Computer Science','BS Biology']),
      ('${schOrg}','Org Grant','${orgAdmin}',true,current_date, null),
      ('${schClosed}','Closed Grant','${indiv}',true,current_date - 1, null),
      ('${schInactive}','Paused Grant','${indiv}',false,current_date + 30, null),
      ('${schUnverifiedIndiv}','Pending Sponsor Grant','${indivUnverified}',true,current_date + 30, null),
      ('${schUnverifiedOrg}','Pending Org Grant','${orgUnverified}',true,current_date + 30, null);
  `);

  // Students: adults are 20, the minor is 16. Sensitive values are set so any leak is visible.
  const student = (uid, name, birth, extra = '') => db.exec(`
    insert into public.profiles (id, role, status, full_name, birth_date, gender, phone, email, course, year_level,
      gpa, gpa_scale, region, monthly_family_income, has_disability, is_indigenous, guardian_name ${extra ? ', ' + extra.split('=')[0] : ''})
    values ('${uid}','student','active','${name}',${birth},'female','09170000000','${name.replace(/\s/g, '').toLowerCase()}@example.com',
      'BS Computer Science',2,1.75,'five_point','Region VIII',12000,true,true,'Guardian' ${extra ? ', ' + extra.split('=')[1] : ''});`);
  const adultBirth = "current_date - interval '20 years'";
  const minorBirth = "current_date - interval '16 years'";
  for (const [uid, name] of [[adult, 'Adult One'], [adult2, 'Adult Two'], [notOptedIn, 'Not Opted'],
    [appliedAdult, 'Applied Adult'], [draftAdult, 'Draft Adult'], [withdrawnAdult, 'Withdrawn Adult'],
    [wrongCourse, 'Wrong Course'], [deactivated, 'Deactivated Adult'], [otherStudent, 'Other Student']]) {
    await student(uid, name, adultBirth);
  }
  await student(minor, 'Minor Student', minorBirth);
  await student(noBirth, 'No Birth', 'null');
  await student(forcedMinor, 'Forced Minor', minorBirth);
  await db.exec(`update public.profiles set course = 'BS Nursing' where id = '${wrongCourse}'`);

  // Apply the migration under test.
  await db.exec(await readFile(new URL('../supabase/migrations/0053_student_portfolio_and_suggested_scholars.sql', import.meta.url), 'utf8'));

  const optIn = (uid) => as(uid, () => db.query(
    'update public.profiles set discoverable_by_sponsors = true where id = $1 returning discoverable_by_sponsors as d', [uid]));

  // ---------------- Opt-in & minor protection ----------------
  await check('new columns default to empty showcase and opt-in false', async () => {
    const { rows } = await db.query('select bio, portfolio_links, showcase_items, discoverable_by_sponsors from public.profiles where id = $1', [adult]);
    assert.deepEqual(rows[0], { bio: null, portfolio_links: [], showcase_items: [], discoverable_by_sponsors: false });
  });
  await check('under-18 student cannot opt in', async () => {
    await assert.rejects(() => optIn(minor), /18 or older/);
  });
  await check('student with NULL birth_date cannot opt in (fail safe)', async () => {
    await assert.rejects(() => optIn(noBirth), /18 or older/);
  });
  await check('insert of a minor or undated profile with opt-in true is rejected', async () => {
    await assert.rejects(() => db.exec(`insert into public.profiles (id, role, birth_date, discoverable_by_sponsors) values (gen_random_uuid(),'student',${minorBirth},true)`), /18 or older/);
    await assert.rejects(() => db.exec(`insert into public.profiles (id, role, discoverable_by_sponsors) values (gen_random_uuid(),'student',true)`), /18 or older/);
  });
  await check('providers and admins cannot opt in', async () => {
    await db.exec(`update public.profiles set birth_date = ${adultBirth} where id in ('${indiv}','${admin}')`);
    await assert.rejects(() => optIn(indiv), /18 or older/);
    await assert.rejects(() => optIn(admin), /18 or older/);
  });
  await check('adult student can opt in', async () => {
    for (const uid of [adult, adult2, appliedAdult, draftAdult, withdrawnAdult, wrongCourse, deactivated, otherStudent]) {
      const { rows } = await optIn(uid);
      assert.equal(rows[0].d, true);
    }
    await db.exec(`update public.profiles set status = 'deactivated' where id = '${deactivated}'`);
  });
  await check('opted-in profile changed to minor or NULL birth date is reset to false', async () => {
    const { rows: r1 } = await as(otherStudent, () => db.query(
      `update public.profiles set birth_date = ${minorBirth} where id = $1 returning discoverable_by_sponsors as d`, [otherStudent]));
    assert.equal(r1[0].d, false);
    await db.exec(`update public.profiles set birth_date = ${adultBirth} where id = '${otherStudent}'`);
    await optIn(otherStudent);
    const { rows: r2 } = await as(otherStudent, () => db.query(
      'update public.profiles set birth_date = null where id = $1 returning discoverable_by_sponsors as d', [otherStudent]));
    assert.equal(r2[0].d, false);
  });
  await check('adult can save validated showcase data', async () => {
    await as(adult, () => db.query(`update public.profiles set bio = $2, portfolio_links = $3::jsonb, showcase_items = $4::jsonb where id = $1`, [adult,
      'Future marine biologist from Leyte.\nI build tide-pool sensors.',
      JSON.stringify([{ label: 'GitHub', url: 'https://github.com/example' }, { label: 'Portfolio', url: 'https://example.dev/work?tab=1#top' }]),
      JSON.stringify([{ type: 'project', title: 'Tide sensor', subtitle: 'Arduino + LoRa', period: '2025', url: 'https://example.dev/tide' },
        { type: 'achievement', title: 'Regional science fair winner' },
        { type: 'organization', title: 'Robotics Club', subtitle: 'President', period: '2024–2026', url: null }])]));
    const { rows } = await db.query('select jsonb_array_length(showcase_items) as n from public.profiles where id = $1', [adult]);
    assert.equal(rows[0].n, 3);
  });
  const setLinks = (links) => as(adult, () => db.query('update public.profiles set portfolio_links = $2::jsonb where id = $1', [adult, JSON.stringify(links)]));
  const setItems = (items) => as(adult, () => db.query('update public.profiles set showcase_items = $2::jsonb where id = $1', [adult, JSON.stringify(items)]));
  await check('unsafe or malformed portfolio links are rejected', async () => {
    for (const bad of [
      [{ label: 'Site', url: 'http://example.com' }],
      [{ label: 'XSS', url: 'javascript:alert(1)' }],
      [{ label: 'Phish', url: 'https://google.com@evil.example' }],
      [{ label: 'Space', url: 'https://exa mple.com' }],
      [{ label: 'NoDot', url: 'https://localhost/x' }],
      [{ label: 'Quote', url: 'https://example.com/"onmouseover' }],
      [{ label: '', url: 'https://example.com' }],
      [{ label: 'x'.repeat(41), url: 'https://example.com' }],
      [{ label: 'Long', url: 'https://example.com/' + 'a'.repeat(300) }],
      [{ label: 'Extra', url: 'https://example.com', note: 'x' }],
      [{ url: 'https://example.com' }],
      Array.from({ length: 9 }, (_, i) => ({ label: `L${i}`, url: `https://e${i}.example.com` })),
    ]) {
      await assert.rejects(() => setLinks(bad), /profiles_portfolio_links_valid/, JSON.stringify(bad).slice(0, 80));
    }
    await assert.rejects(() => as(adult, () => db.query(`update public.profiles set portfolio_links = '{"label":"x"}'::jsonb where id = $1`, [adult])), /profiles_portfolio_links_valid/);
    await assert.rejects(() => as(adult, () => db.query(`update public.profiles set portfolio_links = null where id = $1`, [adult])), /null value|not-null/);
  });
  await check('malformed showcase items and long bios are rejected', async () => {
    for (const bad of [
      [{ type: 'job', title: 'x' }],
      [{ title: 'No type' }],
      [{ type: 'project', title: '' }],
      [{ type: 'project', title: 'x'.repeat(81) }],
      [{ type: 'project', title: 'ok', subtitle: 'x'.repeat(121) }],
      [{ type: 'project', title: 'ok', period: 'x'.repeat(41) }],
      [{ type: 'project', title: 'ok', url: 'http://example.com' }],
      [{ type: 'project', title: 'ok', secret: 'x' }],
      [{ type: 'project', title: 5 }],
      Array.from({ length: 13 }, () => ({ type: 'achievement', title: 'x' })),
    ]) {
      await assert.rejects(() => setItems(bad), /profiles_showcase_items_valid/, JSON.stringify(bad).slice(0, 80));
    }
    await assert.rejects(() => as(adult, () => db.query('update public.profiles set bio = $2 where id = $1', [adult, 'x'.repeat(281)])), /profiles_bio_length/);
  });

  // Force a minor into opt-in behind the trigger's back so the RPCs' own age checks are proven.
  await db.exec(`alter table public.profiles disable trigger guard_sponsor_discoverability;
    update public.profiles set discoverable_by_sponsors = true where id = '${forcedMinor}';
    alter table public.profiles enable trigger guard_sponsor_discoverability;`);

  await db.exec(`insert into public.applications values
    ('${A(1)}','${appliedAdult}','${schIndiv}','submitted'),
    ('${A(2)}','${draftAdult}','${schIndiv}','draft'),
    ('${A(3)}','${withdrawnAdult}','${schIndiv}','withdrawn'),
    ('${A(4)}','${appliedAdult}','${schOrg}','submitted'),
    ('${A(5)}','${draftAdult}','${schOrg}','draft'),
    ('${A(6)}','${withdrawnAdult}','${schOrg}','withdrawn');`);

  // ---------------- Suggested scholars ----------------
  const suggest = (sch) => db.query('select * from public.suggested_scholars_for_scholarship($1)', [sch]);
  await check('anon cannot call suggested_scholars_for_scholarship', async () => {
    await as(null, () => assert.rejects(() => suggest(schIndiv), /permission denied/));
  });
  await check('students and unverified/unrelated providers cannot list suggestions', async () => {
    await as(adult, () => assert.rejects(() => suggest(schIndiv), /unavailable/));
    await as(indivUnverified, () => assert.rejects(() => suggest(schUnverifiedIndiv), /unavailable/));
    await as(orgUnverified, () => assert.rejects(() => suggest(schUnverifiedOrg), /unavailable/));
    await as(orgAdmin, () => assert.rejects(() => suggest(schIndiv), /unavailable/));
    await as(indiv, () => assert.rejects(() => suggest(schOrg), /unavailable/));
  });
  await check('closed or inactive scholarships return no suggestions', async () => {
    await as(indiv, () => assert.rejects(() => suggest(schClosed), /unavailable/));
    await as(indiv, () => assert.rejects(() => suggest(schInactive), /unavailable/));
  });
  await check('verified sponsor sees only opted-in adults who have not applied, non-sensitive columns only', async () => {
    const { rows, fields } = await as(indiv, () => suggest(schIndiv));
    assert.deepEqual(fields.map((f) => f.name),
      ['id', 'full_name', 'school', 'course', 'year_level', 'gpa', 'gpa_scale', 'region', 'bio', 'portfolio_links', 'showcase_items']);
    for (const key of SENSITIVE) assert.ok(!fields.some((f) => f.name === key), `leaked ${key}`);
    assert.deepEqual(rows.map((r) => r.id).sort(), [adult, adult2, withdrawnAdult].sort());
    const one = rows.find((r) => r.id === adult);
    assert.equal(one.portfolio_links.length, 2);
    assert.equal(one.gpa_scale, 'five_point');
  });
  await check('org admin and org reviewer of a verified org can list suggestions (deadline today counts)', async () => {
    const { rows } = await as(orgAdmin, () => suggest(schOrg));
    assert.deepEqual(rows.map((r) => r.id).sort(), [adult, adult2, withdrawnAdult, wrongCourse].sort());
    const { rows: r2 } = await as(orgReviewer, () => suggest(schOrg));
    assert.equal(r2.length, 4);
  });

  // ---------------- Invitations ----------------
  const invite = (sch, stu, msg = 'We think you would be a great fit.') =>
    db.query('select * from public.invite_scholar_to_scholarship($1,$2,$3)', [sch, stu, msg]);
  await check('anon, students, reviewers and unverified providers cannot invite', async () => {
    await as(null, () => assert.rejects(() => invite(schIndiv, adult), /permission denied/));
    await as(adult2, () => assert.rejects(() => invite(schIndiv, adult), /cannot send invitations/));
    await as(orgReviewer, () => assert.rejects(() => invite(schOrg, adult), /cannot send invitations/));
    await as(indivUnverified, () => assert.rejects(() => invite(schUnverifiedIndiv, adult), /cannot send invitations/));
    await as(orgUnverified, () => assert.rejects(() => invite(schUnverifiedOrg, adult), /cannot send invitations/));
    await as(indiv, () => assert.rejects(() => invite(schClosed, adult), /cannot send invitations/));
    await as(orgAdmin, () => assert.rejects(() => invite(schIndiv, adult), /cannot send invitations/));
  });
  await check('direct client writes to scholarship_invitations are denied', async () => {
    await as(indiv, () => assert.rejects(() => db.query(
      `insert into public.scholarship_invitations (scholarship_id, student_id, invited_by) values ($1,$2,$3)`, [schIndiv, adult, indiv]), /permission denied/));
    await as(adult, () => assert.rejects(() => db.query(`update public.scholarship_invitations set status = 'accepted'`), /permission denied/));
    await as(adult, () => assert.rejects(() => db.query(`delete from public.scholarship_invitations`), /permission denied/));
  });
  await check('minors, undated, non-opted-in, deactivated and already-applied students cannot be invited', async () => {
    for (const stu of [minor, forcedMinor, noBirth, notOptedIn, deactivated, indiv]) {
      await as(indiv, () => assert.rejects(() => invite(schIndiv, stu), /not available/));
    }
    await as(indiv, () => assert.rejects(() => invite(schIndiv, appliedAdult), /already applied/));
    await as(indiv, () => assert.rejects(() => invite(schIndiv, draftAdult), /already applied/));
  });
  await check('over-long invitation message is rejected', async () => {
    await as(indiv, () => assert.rejects(() => invite(schIndiv, adult, 'x'.repeat(281)), /280/));
  });
  let invitation;
  await check('verified sponsor invites an opted-in adult; student gets a notification', async () => {
    const { rows } = await as(indiv, () => invite(schIndiv, adult));
    invitation = rows[0];
    assert.equal(invitation.status, 'pending');
    assert.equal(invitation.invited_by, indiv);
    assert.equal(invitation.responded_at, null);
    const { rows: notes } = await as(adult, () => db.query(`select type, target_id, title from public.notifications`));
    assert.deepEqual(notes, [{ type: 'scholarship_invitation', target_id: schIndiv, title: "You're invited to apply" }]);
    const { rows: none } = await as(adult2, () => db.query('select * from public.notifications'));
    assert.equal(none.length, 0);
  });
  await check('blank message is stored as NULL; withdrawn applicant can be invited', async () => {
    const { rows } = await as(indiv, () => invite(schIndiv, withdrawnAdult, '   '));
    assert.equal(rows[0].message, null);
  });
  await check('duplicate pending invitation is blocked and invited students leave suggestions', async () => {
    await as(indiv, () => assert.rejects(() => invite(schIndiv, adult), /already invited/));
    const { rows } = await as(indiv, () => suggest(schIndiv));
    assert.deepEqual(rows.map((r) => r.id), [adult2]);
  });
  await check('partial unique index blocks a second pending row even for the table owner', async () => {
    await assert.rejects(() => db.query(`insert into public.scholarship_invitations (scholarship_id, student_id, invited_by) values ($1,$2,$3)`,
      [schIndiv, adult, indiv]), /scholarship_invitations_one_pending/);
  });
  await check('invitation reads: invited student, owner and org scope only', async () => {
    const read = (uid) => as(uid, () => db.query('select id from public.scholarship_invitations order by created_at'));
    assert.equal((await read(adult)).rows.length, 1);
    assert.equal((await read(adult2)).rows.length, 0);
    assert.equal((await read(indiv)).rows.length, 2);
    assert.equal((await read(orgAdmin)).rows.length, 0);
    assert.equal((await read(admin)).rows.length, 2);
    await as(null, () => assert.rejects(() => db.query('select * from public.scholarship_invitations'), /permission denied/));
  });
  const respond = (inv, status) => db.query('select * from public.respond_to_scholarship_invitation($1,$2)', [inv, status]);
  await check('only the invited student can respond', async () => {
    await as(adult2, () => assert.rejects(() => respond(invitation.id, 'accepted'), /unavailable/));
    await as(indiv, () => assert.rejects(() => respond(invitation.id, 'accepted'), /unavailable/));
    await as(admin, () => assert.rejects(() => respond(invitation.id, 'accepted'), /unavailable/));
    await as(null, () => assert.rejects(() => respond(invitation.id, 'accepted'), /permission denied/));
    await as(adult, () => assert.rejects(() => respond(invitation.id, 'pending'), /accept or decline/));
    await as(adult, () => assert.rejects(() => respond(A(99), 'accepted'), /unavailable/));
  });
  await check('invited student accepts once; second response is rejected', async () => {
    const { rows } = await as(adult, () => respond(invitation.id, 'accepted'));
    assert.equal(rows[0].status, 'accepted');
    assert.ok(rows[0].responded_at);
    await as(adult, () => assert.rejects(() => respond(invitation.id, 'declined'), /already answered/));
  });
  await check('a declined invitation is never re-sent', async () => {
    const { rows } = await as(orgAdmin, () => invite(schOrg, adult2));
    await as(adult2, () => respond(rows[0].id, 'declined'));
    await as(orgAdmin, () => assert.rejects(() => invite(schOrg, adult2), /already invited/));
  });
  await check('daily invitation cap per inviter', async () => {
    await db.exec(`insert into public.scholarship_invitations (scholarship_id, student_id, invited_by, status, responded_at)
      select '${schOrg}', '${adult}', '${orgAdmin}', 'declined', now() from generate_series(1, 49)`);
    await as(orgAdmin, () => assert.rejects(() => invite(schOrg, wrongCourse), /Daily invitation limit/));
  });

  // ---------------- Provider applicant view ----------------
  await check('provider view adds showcase fields and still excludes sensitive columns', async () => {
    await as(appliedAdult, () => db.query(`update public.profiles set bio = 'Applicant bio' where id = $1`, [appliedAdult]));
    const { rows, fields } = await as(indiv, () => db.query('select * from public.provider_applicant_profiles order by full_name'));
    assert.deepEqual(fields.map((f) => f.name), ['id', 'full_name', 'school', 'course', 'year_level', 'gpa', 'region',
      'province', 'city_municipality', 'setup_complete', 'monthly_family_income', 'bio', 'portfolio_links', 'showcase_items']);
    for (const key of SENSITIVE.filter((k) => k !== 'monthly_family_income')) {
      assert.ok(!fields.some((f) => f.name === key), `leaked ${key}`);
    }
    assert.deepEqual(rows.map((r) => r.id), [appliedAdult]); // draft & withdrawn applicants excluded
    assert.equal(rows[0].bio, 'Applicant bio');
    assert.deepEqual(rows[0].portfolio_links, []);
  });
  await check('provider view grants are preserved (anon denied, no client writes)', async () => {
    await as(null, () => assert.rejects(() => db.query('select * from public.provider_applicant_profiles'), /permission denied/));
    await as(indiv, () => assert.rejects(() => db.query(`update public.provider_applicant_profiles set bio = 'x'`), /permission denied/));
  });
  await check('get_applicant_profile keeps its 11-column shape after the view grows', async () => {
    const { rows, fields } = await as(indiv, () => db.query('select * from public.get_applicant_profile($1)', [appliedAdult]));
    assert.equal(fields.length, 11);
    assert.equal(rows.length, 1);
    const { rows: hidden } = await as(indiv, () => db.query('select * from public.get_applicant_profile($1)', [draftAdult]));
    assert.equal(hidden.length, 0);
  });

  console.log(`\n${passed} checks passed`);
} finally {
  await db.close();
}
