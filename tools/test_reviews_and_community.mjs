// Local PGlite checks for migration 0055 (verified-applicant scholarship
// reviews and the moderated student community). Uses a minimal reproduction
// of the relevant live tables, helper functions (0024/0027 definitions),
// Supabase's broad default grants and the audit log table; it is not a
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

const admin = U(1);
const disabledAdmin = U(2);
const indiv = U(3); // verified individual owner of schIndiv
const org = U(4); // verified organization principal, owns schOrg
const orgAdmin = U(5);
const orgReviewer = U(6);
const otherIndiv = U(7); // verified individual, owns nothing here
const unverifiedIndiv = U(8); // owns schUnverified, verification pending
const submitted = U(10);
const underReview = U(11);
const approved = U(12);
const awarded = U(13);
const rejected = U(14);
const draft = U(15);
const withdrawn = U(16);
const nonApplicant = U(17);
const suspended = U(18); // submitted application, account suspended
const extra = [U(19), U(20), U(21)]; // more submitted applicants

const schIndiv = S(1);
const schOrg = S(2);
const schUnverified = S(3);
const schOther = S(4);

async function as(user, fn) {
  await db.query("select set_config('request.jwt.claim.sub',$1,false)", [user ?? '']);
  await db.exec(user ? 'set role authenticated' : 'set role anon');
  try { return await fn(); } finally { await db.exec('reset role'); }
}

let passed = 0;
async function check(name, fn) { await fn(); passed++; console.log(`ok - ${name}`); }

const review = (user, sch, c = 4, m = 4, p = 4, tip = null) =>
  as(user, () => db.query('select * from public.submit_scholarship_review($1,$2,$3,$4,$5)', [sch, c, m, p, tip]));
const summary = async (sch, user = nonApplicant) =>
  (await as(user, () => db.query('select * from public.scholarship_review_summary($1)', [sch]))).rows[0];
const post = (user, topic, title, body, sch = null) =>
  as(user, () => db.query('select * from public.create_community_post($1,$2,$3,$4)', [topic, title, body, sch]));
const BODY = 'Bring two photocopies of your report card and arrive early.';

const SENSITIVE = ['author_id', 'student_id', 'full_name', 'birth_date', 'phone', 'email', 'gender',
  'has_disability', 'is_indigenous', 'monthly_family_income', 'school', 'moderated_by'];

try {
  await db.exec(`
    create role authenticated; create role anon; create role service_role;
    create schema auth;
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    create table public.profiles (
      id uuid primary key, role text default 'student', provider_type text, status text default 'active',
      full_name text default '', birth_date date, gender text, phone text, email text, school text,
      monthly_family_income numeric, has_disability boolean default false, is_indigenous boolean default false);
    create function public.is_admin() returns boolean language sql stable security definer set search_path = public as
      $$select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin' and status = 'active')$$;
    alter table public.profiles enable row level security;
    create policy profiles_own_read on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
    create table public.provider_verifications (
      id uuid primary key default gen_random_uuid(), user_id uuid not null, provider_type text not null,
      status text not null default 'pending');
    create table public.organization_memberships (
      user_id uuid primary key references public.profiles(id),
      organization_id uuid not null references public.profiles(id),
      role text not null, active boolean not null default true);
    create table public.scholarships (
      id uuid primary key, title text not null, created_by uuid references public.profiles(id),
      is_active boolean default true, deadline date not null default current_date + 30);
    create table public.applications (
      id uuid primary key default gen_random_uuid(), user_id uuid references public.profiles(id),
      scholarship_id uuid references public.scholarships(id), status text);
    create table public.audit_logs (
      id uuid primary key default gen_random_uuid(), actor_id uuid, actor_email text,
      actor_role text not null default 'unknown', action text not null, target_type text not null,
      target_id text, details jsonb default '{}'::jsonb, ip_address text,
      created_at timestamptz not null default now());

    create function public.organization_role(p_organization_id uuid)
    returns text language sql stable security definer set search_path = '' as $$
      select m.role from public.organization_memberships m
      join public.profiles p on p.id = m.user_id
      where m.user_id = auth.uid() and m.organization_id = p_organization_id
        and m.active and p.role = 'provider' and p.status = 'active'
    $$;

    grant usage on schema public, auth to authenticated, anon, service_role;
    -- Reproduce Supabase's broad default grants (the migration must narrow them).
    grant select, insert, update, delete on all tables in schema public to authenticated, anon;
    alter default privileges in schema public grant select, insert, update, delete on tables to authenticated, anon;
    alter default privileges in schema public grant execute on functions to anon, authenticated;
    revoke all on public.audit_logs from anon, authenticated;

    insert into public.profiles (id, role, provider_type, status, full_name, email, phone, birth_date) values
      ('${admin}','admin',null,'active','Admin', null, null, null),
      ('${disabledAdmin}','admin',null,'disabled','Old Admin', null, null, null),
      ('${indiv}','provider','individual','active','Verified Sponsor', null, null, null),
      ('${org}','provider','organization','active','Verified Org', null, null, null),
      ('${orgAdmin}','provider','organization','active','Org Admin', null, null, null),
      ('${orgReviewer}','provider','organization','active','Org Reviewer', null, null, null),
      ('${otherIndiv}','provider','individual','active','Other Sponsor', null, null, null),
      ('${unverifiedIndiv}','provider','individual','active','Pending Sponsor', null, null, null),
      ('${submitted}','student',null,'active','Maria Clara Santos','maria@example.com','09170000000','2008-01-02'),
      ('${underReview}','student',null,'active','Jose Rizal', null, null, null),
      ('${approved}','student',null,'active','Andres Bonifacio', null, null, null),
      ('${awarded}','student',null,'active','Gabriela Silang', null, null, null),
      ('${rejected}','student',null,'active','Juan Luna', null, null, null),
      ('${draft}','student',null,'active','Draft Student', null, null, null),
      ('${withdrawn}','student',null,'active','Withdrawn Student', null, null, null),
      ('${nonApplicant}','student',null,'active','   ', null, null, null),
      ('${suspended}','student',null,'suspended','Suspended Student', null, null, null),
      ('${extra[0]}','student',null,'active','Extra One', null, null, null),
      ('${extra[1]}','student',null,'active','Extra Two', null, null, null),
      ('${extra[2]}','student',null,'active','Extra Three', null, null, null);
    insert into public.provider_verifications (user_id, provider_type, status) values
      ('${indiv}','individual','approved'), ('${org}','organization','approved'),
      ('${otherIndiv}','individual','approved'), ('${unverifiedIndiv}','individual','pending');
    insert into public.organization_memberships values
      ('${orgAdmin}','${org}','org_admin',true), ('${orgReviewer}','${org}','reviewer',true);
    insert into public.scholarships (id, title, created_by) values
      ('${schIndiv}','Sponsor Grant','${indiv}'), ('${schOrg}','Org Grant','${org}'),
      ('${schUnverified}','Pending Grant','${unverifiedIndiv}'), ('${schOther}','Other Grant','${otherIndiv}');
    insert into public.applications (user_id, scholarship_id, status) values
      ('${submitted}','${schIndiv}','submitted'), ('${underReview}','${schIndiv}','under_review'),
      ('${approved}','${schIndiv}','approved'), ('${awarded}','${schIndiv}','awarded'),
      ('${rejected}','${schIndiv}','rejected'), ('${draft}','${schIndiv}','draft'),
      ('${withdrawn}','${schIndiv}','withdrawn'), ('${suspended}','${schIndiv}','submitted'),
      ('${extra[0]}','${schIndiv}','submitted'), ('${extra[1]}','${schIndiv}','submitted'),
      ('${extra[2]}','${schIndiv}','submitted'),
      ('${submitted}','${schOrg}','submitted'), ('${submitted}','${schUnverified}','submitted'),
      ('${approved}','${schOther}','submitted');
  `);

  await db.exec(await readFile(new URL('../supabase/migrations/0055_verified_reviews_and_community.sql', import.meta.url), 'utf8'));

  // ---------------- Grants ----------------
  await check('clients have no direct write grants on reviews or posts', async () => {
    for (const table of ['scholarship_reviews', 'community_posts']) {
      for (const priv of ['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) {
        for (const role of ['authenticated', 'anon']) {
          const { rows } = await db.query(`select has_table_privilege($1, $2, $3) as ok`, [role, `public.${table}`, priv]);
          assert.equal(rows[0].ok, false, `${role} ${priv} ${table}`);
        }
      }
      const { rows } = await db.query(`select has_table_privilege('anon', $1, 'SELECT') as ok`, [`public.${table}`]);
      assert.equal(rows[0].ok, false, `anon select ${table}`);
    }
    await as(submitted, () => assert.rejects(() => db.query(
      `insert into public.scholarship_reviews (scholarship_id, student_id, clarity_rating, communication_rating, process_rating, is_verified_scholar)
       values ($1,$2,5,5,5,true)`, [schOrg, submitted]), /permission denied/));
    await as(submitted, () => assert.rejects(() => db.query(
      `insert into public.community_posts (author_id, topic, title, body, moderation_status, is_verified_scholar)
       values ($1,'general','Hello there','A long enough body text','approved',true)`, [submitted]), /permission denied/));
  });

  await check('anon cannot execute any review or community RPC or read the feed', async () => {
    await as(null, () => assert.rejects(() => db.query('select * from public.submit_scholarship_review($1,5,5,5,null)', [schIndiv]), /permission denied/));
    await as(null, () => assert.rejects(() => db.query('select * from public.scholarship_review_summary($1)', [schIndiv]), /permission denied/));
    await as(null, () => assert.rejects(() => db.query('select * from public.list_scholarship_reviews($1)', [schIndiv]), /permission denied/));
    await as(null, () => assert.rejects(() => db.query(`select * from public.create_community_post('general','Hello','Body text here!')`), /permission denied/));
    await as(null, () => assert.rejects(() => db.query('select * from public.community_feed_posts'), /permission denied/));
    await as(null, () => assert.rejects(() => db.query('select * from public.scholarship_reviews'), /permission denied/));
  });

  // ---------------- Review submission ----------------
  await check('non-applicant, draft, withdrawn, suspended, provider and admin cannot review', async () => {
    for (const user of [nonApplicant, draft, withdrawn, suspended, indiv, orgAdmin, admin]) {
      await assert.rejects(() => review(user, schIndiv), /Only students|after you submit/, user);
    }
    // An application to another scholarship does not qualify.
    await assert.rejects(() => review(underReview, schOrg), /after you submit/);
  });

  await check('ratings out of range and long or control-character tips are rejected', async () => {
    for (const [c, m, p] of [[0, 3, 3], [3, 6, 3], [3, 3, -1], [null, 3, 3]]) {
      await assert.rejects(() => review(submitted, schIndiv, c, m, p), /from 1 to 5/);
    }
    await assert.rejects(() => review(submitted, schIndiv, 3, 3, 3, 'x'.repeat(401)), /400 characters/);
    await assert.rejects(() => review(submitted, schIndiv, 3, 3, 3, 'bad\u0007bell'), /400 characters/);
    const { rows } = await db.query('select count(*)::int as n from public.scholarship_reviews');
    assert.equal(rows[0].n, 0);
  });

  await check('submitted applicant reviews once; tip trimmed; not verified; duplicate blocked', async () => {
    const { rows } = await review(submitted, schIndiv, 5, 4, 3, `  ${'t'.repeat(400)}  `);
    assert.equal(rows[0].student_id, submitted);
    assert.equal(rows[0].tip_text.length, 400);
    assert.equal(rows[0].is_verified_scholar, false);
    assert.equal(rows[0].status, 'published');
    await assert.rejects(() => review(submitted, schIndiv), /already reviewed/);
    const blank = await review(underReview, schIndiv, 3, 3, 3, '   ');
    assert.equal(blank.rows[0].tip_text, null);
  });

  await check('is_verified_scholar is computed from approved/awarded status only', async () => {
    assert.equal((await review(approved, schIndiv, 4, 4, 4, 'Multi\nline tip')).rows[0].is_verified_scholar, true);
    assert.equal((await review(awarded, schIndiv, 4, 4, 4)).rows[0].is_verified_scholar, true);
    // approved has only a submitted application for schOther.
    const { rows } = await db.query(`select * from public.scholarship_reviews where student_id = $1 and scholarship_id = $2`, [rejected, schIndiv]);
    assert.equal(rows.length, 0);
  });

  // ---------------- Summary threshold ----------------
  await check('summary hides averages below five published reviews', async () => {
    const s = await summary(schIndiv);
    assert.equal(s.review_count, 4);
    assert.equal(s.verified_count, 2);
    for (const k of ['avg_clarity', 'avg_communication', 'avg_process', 'avg_overall']) assert.equal(s[k], null, k);
    const empty = await summary(schOrg);
    assert.equal(empty.review_count, 0);
    assert.equal(empty.avg_overall, null);
  });

  await check('summary shows real averages at five reviews', async () => {
    await review(rejected, schIndiv, 1, 2, 5);
    const s = await summary(schIndiv);
    assert.equal(s.review_count, 5);
    // clarity: 5,3,4,4,1 = 3.4; communication: 4,3,4,4,2 = 3.4; process: 3,3,4,4,5 = 3.8
    assert.equal(Number(s.avg_clarity), 3.4);
    assert.equal(Number(s.avg_communication), 3.4);
    assert.equal(Number(s.avg_process), 3.8);
    assert.equal(Number(s.avg_overall), 3.53);
  });

  // ---------------- Reads and anonymity ----------------
  await check('table rows are visible only to their author and admins', async () => {
    const mine = await as(submitted, () => db.query('select student_id from public.scholarship_reviews'));
    assert.deepEqual(mine.rows.map((r) => r.student_id), [submitted]);
    const none = await as(nonApplicant, () => db.query('select * from public.scholarship_reviews'));
    assert.equal(none.rows.length, 0);
    const owner = await as(indiv, () => db.query('select * from public.scholarship_reviews'));
    assert.equal(owner.rows.length, 0);
    const all = await as(admin, () => db.query('select * from public.scholarship_reviews'));
    assert.equal(all.rows.length, 5);
    const off = await as(disabledAdmin, () => db.query('select * from public.scholarship_reviews'));
    assert.equal(off.rows.length, 0);
  });

  await check('list_scholarship_reviews returns published reviews with no identities', async () => {
    const { rows, fields } = await as(nonApplicant, () => db.query('select * from public.list_scholarship_reviews($1)', [schIndiv]));
    assert.equal(rows.length, 5);
    for (const key of ['student_id', 'provider_replied_by', 'status']) {
      assert.ok(!fields.some((f) => f.name === key), `leaked ${key}`);
    }
    assert.ok(rows.every((r) => r.is_mine === false));
    const mine = await as(submitted, () => db.query('select * from public.list_scholarship_reviews($1)', [schIndiv]));
    assert.equal(mine.rows.filter((r) => r.is_mine).length, 1);
  });

  // ---------------- Owner replies ----------------
  const reviewId = async (student, sch = schIndiv) =>
    (await db.query('select id from public.scholarship_reviews where student_id = $1 and scholarship_id = $2', [student, sch])).rows[0].id;
  const reply = (user, rid, text) => as(user, () => db.query('select * from public.reply_to_scholarship_review($1,$2)', [rid, text]));

  await check('only the verified owner or org admin can reply', async () => {
    const rid = await reviewId(submitted);
    for (const user of [submitted, nonApplicant, otherIndiv, orgAdmin, orgReviewer, admin, unverifiedIndiv]) {
      await assert.rejects(() => reply(user, rid, 'Thanks for the feedback!'), /cannot reply/, user);
    }
    const { rows } = await reply(indiv, rid, '  Thank you, we will post updates sooner.  ');
    assert.equal(rows[0].provider_reply, 'Thank you, we will post updates sooner.');
    assert.equal(rows[0].provider_replied_by, indiv);
    assert.ok(rows[0].provider_replied_at);
    await assert.rejects(() => reply(indiv, rid, '   '), /Write a reply/);
    await assert.rejects(() => reply(indiv, rid, 'r'.repeat(401)), /400 characters/);
    const audit = await db.query(`select count(*)::int as n from public.audit_logs where action = 'SCHOLARSHIP_REVIEW_REPLIED' and target_id = $1`, [rid]);
    assert.equal(audit.rows[0].n, 1);

    // Organization: org admin may reply, reviewer may not.
    const orgReview = (await review(submitted, schOrg, 4, 4, 4)).rows[0].id;
    await assert.rejects(() => reply(orgReviewer, orgReview, 'Reviewer reply'), /cannot reply/);
    await assert.rejects(() => reply(indiv, orgReview, 'Wrong owner'), /cannot reply/);
    assert.equal((await reply(orgAdmin, orgReview, 'Org admin reply')).rows[0].provider_reply, 'Org admin reply');

    // Unverified owner cannot reply to reviews of their own scholarship.
    const unverifiedReview = (await review(submitted, schUnverified, 4, 4, 4)).rows[0].id;
    await assert.rejects(() => reply(unverifiedIndiv, unverifiedReview, 'Pending reply'), /cannot reply/);

    // A deactivated org admin loses the right to reply.
    await db.query(`update public.profiles set status = 'suspended' where id = $1`, [orgAdmin]);
    await assert.rejects(() => reply(orgAdmin, orgReview, 'Still here?'), /cannot reply/);
    await db.query(`update public.profiles set status = 'active' where id = $1`, [orgAdmin]);
  });

  // ---------------- Review moderation ----------------
  const moderateReview = (user, rid, status) => as(user, () => db.query('select * from public.moderate_scholarship_review($1,$2)', [rid, status]));

  await check('only an active admin hides or restores reviews; hidden reviews leave the summary', async () => {
    const rid = await reviewId(rejected);
    for (const user of [disabledAdmin, indiv, orgAdmin, submitted, rejected]) {
      await assert.rejects(() => moderateReview(user, rid, 'hidden'), /Only administrators/, user);
    }
    await assert.rejects(() => moderateReview(admin, rid, 'deleted'), /published or hidden/);
    assert.equal((await moderateReview(admin, rid, 'hidden')).rows[0].status, 'hidden');
    const s = await summary(schIndiv);
    assert.equal(s.review_count, 4);
    assert.equal(s.avg_overall, null);
    const listed = await as(nonApplicant, () => db.query('select id from public.list_scholarship_reviews($1)', [schIndiv]));
    assert.ok(!listed.rows.some((r) => r.id === rid));
    // The author still sees their own hidden review.
    const own = await as(rejected, () => db.query('select status from public.scholarship_reviews'));
    assert.deepEqual(own.rows, [{ status: 'hidden' }]);
    await assert.rejects(() => reply(indiv, rid, 'Reply to hidden'), /not published/);
    assert.equal((await moderateReview(admin, rid, 'published')).rows[0].status, 'published');
    assert.equal((await summary(schIndiv)).review_count, 5);
    const audit = await db.query(`select count(*)::int as n from public.audit_logs where action = 'SCHOLARSHIP_REVIEW_MODERATED'`);
    assert.equal(audit.rows[0].n, 2);
  });

  await check('summary reaches averages with five reviews again after more applicants review', async () => {
    for (const user of extra) await review(user, schIndiv, 5, 5, 5);
    const s = await summary(schIndiv);
    assert.equal(s.review_count, 8);
    assert.ok(s.avg_overall !== null);
  });

  // ---------------- Community posts ----------------
  await check('only active students can post; input is validated', async () => {
    for (const user of [indiv, orgAdmin, admin, suspended]) {
      await assert.rejects(() => post(user, 'general', 'Hello there', BODY), /Only students/, user);
    }
    await assert.rejects(() => post(submitted, 'gossip', 'Hello there', BODY), /topic/);
    await assert.rejects(() => post(submitted, 'general', 'Hi', BODY), /3 to 120/);
    await assert.rejects(() => post(submitted, 'general', 'x'.repeat(121), BODY), /3 to 120/);
    await assert.rejects(() => post(submitted, 'general', 'Two\nlines', BODY), /3 to 120/);
    await assert.rejects(() => post(submitted, 'general', 'Hello there', 'too short'), /10 to 1000/);
    await assert.rejects(() => post(submitted, 'general', 'Hello there', 'b'.repeat(1001)), /10 to 1000/);
    await assert.rejects(() => post(submitted, 'general', 'Hello there', `${BODY}\u0000`.replace('\u0000', '\u001b')), /10 to 1000/);
    await assert.rejects(() => post(submitted, 'general', 'Hello there', BODY, S(99)), /Scholarship not found/);
  });

  let pendingPost;
  let verifiedPost;
  await check('posts start pending and verification cannot be spoofed', async () => {
    const { rows } = await post(submitted, 'dost', '  DOST interview tips  ', `  ${BODY}\nGood luck!  `);
    pendingPost = rows[0];
    assert.equal(pendingPost.moderation_status, 'pending');
    assert.equal(pendingPost.title, 'DOST interview tips');
    assert.equal(pendingPost.is_verified_scholar, false);
    assert.equal(pendingPost.author_id, submitted);
    // approved: approved application for schIndiv, only submitted for schOther.
    verifiedPost = (await post(approved, 'interview_tips', 'What they asked me', BODY)).rows[0];
    assert.equal(verifiedPost.is_verified_scholar, true);
    assert.equal((await post(approved, 'general', 'About Other Grant', BODY, schOther)).rows[0].is_verified_scholar, false);
    assert.equal((await post(approved, 'general', 'About Sponsor Grant', BODY, schIndiv)).rows[0].is_verified_scholar, true);
    // A client cannot flip the flag or status afterwards.
    await as(submitted, () => assert.rejects(() => db.query(
      `update public.community_posts set is_verified_scholar = true, moderation_status = 'approved' where id = $1`, [pendingPost.id]), /permission denied/));
  });

  await check('pending posts are visible only to their author and admins', async () => {
    const own = await as(submitted, () => db.query('select id, moderation_status from public.community_posts'));
    assert.deepEqual(own.rows, [{ id: pendingPost.id, moderation_status: 'pending' }]);
    const other = await as(nonApplicant, () => db.query('select * from public.community_posts'));
    assert.equal(other.rows.length, 0);
    const feed = await as(nonApplicant, () => db.query('select * from public.community_feed_posts'));
    assert.equal(feed.rows.length, 0);
    const adminView = await as(admin, () => db.query(`select * from public.community_posts where moderation_status = 'pending'`));
    assert.equal(adminView.rows.length, 4);
    const disabledView = await as(disabledAdmin, () => db.query('select * from public.community_posts'));
    assert.equal(disabledView.rows.length, 0);
  });

  const moderatePost = (user, pid, status, note = null) =>
    as(user, () => db.query('select * from public.moderate_community_post($1,$2,$3)', [pid, status, note]));

  await check('only an active admin approves or rejects posts', async () => {
    for (const user of [disabledAdmin, indiv, orgAdmin, submitted, approved]) {
      await assert.rejects(() => moderatePost(user, pendingPost.id, 'approved'), /Only administrators/, user);
    }
    await assert.rejects(() => moderatePost(admin, pendingPost.id, 'pending'), /approved or rejected/);
    await assert.rejects(() => moderatePost(admin, pendingPost.id, 'approved', 'n'.repeat(281)), /280/);
    const ok = (await moderatePost(admin, pendingPost.id, 'approved', '  Helpful  ')).rows[0];
    assert.equal(ok.moderation_status, 'approved');
    assert.equal(ok.moderated_by, admin);
    assert.equal(ok.moderation_note, 'Helpful');
    assert.equal((await moderatePost(admin, verifiedPost.id, 'rejected', 'Off topic')).rows[0].moderation_status, 'rejected');
    const audit = await db.query(`select count(*)::int as n from public.audit_logs where action = 'COMMUNITY_POST_MODERATED'`);
    assert.equal(audit.rows[0].n, 2);
  });

  await check('feed shows approved posts only, with a first-name label and no sensitive fields', async () => {
    const { rows, fields } = await as(nonApplicant, () => db.query('select * from public.community_feed_posts'));
    assert.deepEqual(rows.map((r) => r.id), [pendingPost.id]);
    assert.equal(rows[0].author_label, 'Maria');
    assert.equal(rows[0].is_mine, false);
    assert.equal(rows[0].body, `${BODY}\nGood luck!`);
    for (const key of SENSITIVE) assert.ok(!fields.some((f) => f.name === key), `leaked ${key}`);
    const serialized = JSON.stringify(rows);
    for (const secret of ['maria@example.com', '09170000000', '2008-01-02', 'Santos', submitted]) {
      assert.ok(!serialized.includes(secret), `leaked ${secret}`);
    }
    const mine = await as(submitted, () => db.query('select is_mine from public.community_feed_posts'));
    assert.equal(mine.rows[0].is_mine, true);
    // Rejected posts stay out of the feed but remain visible to their author.
    const rejectedOwn = await as(approved, () => db.query(`select moderation_status from public.community_posts where id = $1`, [verifiedPost.id]));
    assert.equal(rejectedOwn.rows[0].moderation_status, 'rejected');
    // Clients cannot write through the view.
    for (const priv of ['INSERT', 'UPDATE', 'DELETE']) {
      const { rows: g } = await db.query(`select has_table_privilege('authenticated', 'public.community_feed_posts', $1) as ok`, [priv]);
      assert.equal(g[0].ok, false, priv);
    }
    await as(submitted, () => assert.rejects(() => db.query(`delete from public.community_feed_posts`), /permission denied|cannot delete from view/));
  });

  await check('blank names fall back to "Scholar"; suspended authors leave the feed', async () => {
    const p = (await post(nonApplicant, 'general', 'Blank name post', BODY)).rows[0];
    await moderatePost(admin, p.id, 'approved');
    const feed = await as(submitted, () => db.query('select author_label from public.community_feed_posts where id = $1', [p.id]));
    assert.equal(feed.rows[0].author_label, 'Scholar');
    await db.query(`update public.profiles set status = 'suspended' where id = $1`, [nonApplicant]);
    const gone = await as(submitted, () => db.query('select * from public.community_feed_posts where id = $1', [p.id]));
    assert.equal(gone.rows.length, 0);
    await db.query(`update public.profiles set status = 'active' where id = $1`, [nonApplicant]);
  });

  await check('a student can create at most ten posts per day', async () => {
    const author = extra[0];
    for (let i = 0; i < 10; i++) await post(author, 'general', `Post number ${i}`, BODY);
    await assert.rejects(() => post(author, 'general', 'One too many', BODY), /post limit/);
  });

  console.log(`\n${passed} checks passed`);
} finally {
  await db.close();
}
