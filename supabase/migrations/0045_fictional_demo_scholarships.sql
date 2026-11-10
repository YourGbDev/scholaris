-- Replace the real organization names in the demo scholarships seeded by
-- 0002 with fictional ones (owner decision, November 10, 2026).
--
-- The seed used real government agencies, foundations and companies (CHED,
-- DOST-SEI, the Office of the President, SM Foundation, Ayala Foundation...)
-- with invented slots, amounts and deadlines, and linked to their real sites.
-- That implies endorsement nobody gave. Rows are renamed in place so their
-- criteria, amounts, deadlines and any test applications stay intact.
-- Only ownerless rows (created_by is null) are touched; provider-created
-- scholarships are never changed. Real application links are cleared.
-- One unused row becomes a Grade 11-12 demo scholarship for senior high.

begin;

create temporary table demo_renames (
  old_title text primary key,
  new_title text not null,
  new_provider text not null,
  new_description text
) on commit drop;

insert into demo_renames values
 ('CHED Merit Scholarship (MSRS)', 'Bituin Merit Scholarship', 'Bituin Education Foundation', null),
 ('CHED Tulong Dunong Program', 'Agapay Need-Based Grant', 'Agapay Scholars Fund', null),
 ('DOST-SEI Undergraduate Scholarship', 'Sinag STEM Undergraduate Scholarship', 'Sinag Science Trust', null),
 ('Engineering Excellence Grant', 'Engineering Excellence Grant', 'Tibay Builders Foundation', null),
 ('Future Educators of the Philippines Grant', 'Future Educators Grant', 'Guro Mentors Network', null),
 ('Inclusive Education Grant', 'Inclusive Education Grant', 'Abot-Kamay Access Foundation', null),
 ('Maynila Education Grant', 'Tanglaw Senior High Scholarship', 'Tanglaw Learning Circle',
  'Support for Grade 11 and Grade 12 students in good standing. Covers school fees and a monthly transport and meal allowance for one school year.'),
 ('Nursing Leadership Scholarship', 'Nursing Leadership Scholarship', 'Kalinga Health Scholars', null),
 ('Presidential Scholarship for Academic Excellence', 'Kislap Freshman Excellence Award', 'Kislap Academic Trust',
  'For incoming college freshmen with outstanding grades. Covers full tuition, board and lodging, and a travel stipend for the first year.'),
 ('Ramon Aboitiz Community Development Grant', 'Bayanihan Community Development Grant', 'Bayanihan Youth Fund', null),
 ('SM Foundation College Scholarship', 'Unang Hakbang College Scholarship', 'Unang Hakbang Foundation', null),
 ('Visayas Regional Scholars Program', 'Visayas Regional Scholars Program', 'Hiligaw Regional Partners', null),
 ('Women in Technology Grant', 'Women in Technology Grant', 'Dalaga sa Teknolohiya Collective', null),
 ('Working Student Support Grant', 'Working Student Support Grant', 'Sikap Working Scholars Fund', null),
 ('Zobel de Ayala Scholars Program', 'Lingkod Scholars Program', 'Lingkod Leadership Foundation', null);

update public.scholarships s
   set title = r.new_title,
       provider = r.new_provider,
       description = coalesce(r.new_description, s.description),
       application_url = null
  from demo_renames r
 where s.created_by is null
   and s.title = r.old_title;

-- The senior high demo: Grade 11-12, percentage cutoff, open to all strands
-- and regions.
update public.scholarships
   set required_year_levels = array[11, 12],
       required_courses = null,
       location_restriction = null,
       min_gpa = 85
 where created_by is null
   and title = 'Tanglaw Senior High Scholarship';

commit;
