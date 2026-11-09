// Dev-only data sets for the provider workspace preview (break-ui toggle).
//
// Chosen with `?data=` in lib/dev/provider_preview/main.dart. Every value is
// either a realistic Philippine example or the real limit from the schema
// (supabase/migrations); where the schema has no limit the value is long but
// believable. Nothing here is imported by production code.
//
//   demo   the original single-record preview (default)
//   worst  one dataset that mixes every failure: long/short/odd names, missing
//          optional fields, every ApplicationStatus, odd dates, 15 programs
//   empty  signed in, nothing recorded yet
//   one    exactly one program, application, member and log entry
//   huge   1,000 applications, 12 programs, 1,284 team members

import 'package:scholaris/features/provider/models/organization_activity_log.dart';
import 'package:scholaris/features/provider/models/organization_team_member.dart';
import 'package:scholaris/features/applications/models/application_verification.dart';

import 'fake_verification_repository.dart' show PreviewVerificationSeed;

enum PreviewData {
  demo,
  worst,
  empty,
  one,
  huge,

  /// Lived-in fictional records for landing-page demo captures.
  showcase;

  static PreviewData parse(String? value) => values.firstWhere(
    (e) => e.name == value,
    orElse: () => PreviewData.demo,
  );

  String get label => switch (this) {
    PreviewData.demo => 'Demo',
    PreviewData.worst => 'Worst case',
    PreviewData.empty => 'Empty',
    PreviewData.one => 'One',
    PreviewData.huge => '1,000',
    PreviewData.showcase => 'Showcase',
  };
}

class PreviewFixtures {
  const PreviewFixtures({
    required this.orgName,
    required this.personName,
    required this.scholarships,
    required this.applicants,
    required this.applications,
    required this.roster,
    required this.activity,
    this.personGender,
    this.documents = const {},
    this.evaluations = const {},
    this.verifications = const {},
  });

  /// Fictional reviewer verifications per applicant user id (income and/or
  /// a document by its index in [documents]).
  final Map<String, List<PreviewVerificationSeed>> verifications;

  /// Fictional endorsed rubric rows per applicant user id
  /// (`application_evaluations` shape: score_academic, ..., notes).
  final Map<String, Map<String, dynamic>> evaluations;

  /// `profiles.gender` of the individual provider (picks the mascot).
  final String? personGender;

  /// Fictional document file names per applicant user id.
  final Map<String, List<String>> documents;

  /// `profiles.full_name` of the signed-in organization account.
  final String orgName;

  /// `profiles.full_name` of the signed-in individual provider.
  final String personName;

  /// `scholarships` rows (all `created_by` the signed-in provider).
  final List<Map<String, dynamic>> scholarships;

  /// `provider_applicant_profiles` rows. An application whose user has no row
  /// here exercises the "profile unavailable" path.
  final List<Map<String, dynamic>> applicants;

  /// `applications` rows as the data source returns them.
  final List<Map<String, dynamic>> applications;

  final List<OrganizationTeamMember> roster;
  final List<OrganizationActivityLog> activity;
}

const kPreviewProviderId = 'prov-1';

String _uuid(int n, [String group = '4c8e']) =>
    '3f9c1a7e-5b2d-$group-9a10-${n.toRadixString(16).padLeft(12, '0')}';

String _iso(DateTime d) => d.toUtc().toIso8601String();

PreviewFixtures previewFixtures(PreviewData data, {DateTime? now}) {
  final at = now ?? DateTime.now();
  return switch (data) {
    PreviewData.demo => _demo(),
    PreviewData.worst => _worst(at),
    PreviewData.empty => _empty(),
    PreviewData.one => _one(at),
    PreviewData.huge => _huge(at),
    PreviewData.showcase => _showcase(at),
  };
}

// ---------------------------------------------------------------------------
// demo: identical to the records the preview always had
// ---------------------------------------------------------------------------

PreviewFixtures _demo() => PreviewFixtures(
  orgName: 'Bukas Foundation',
  personName: 'Elena Reyes',
  scholarships: [
    {
      'id': 'sch-1',
      'title': 'Next Chapter Scholarship',
      'description': 'Test description',
      'min_gpa': 2.0,
      'amount': 50000,
      'award_amount': 50000,
      'deadline': '2026-12-31T00:00:00Z',
      'tags': ['STEM'],
      'is_active': true,
      'created_by': kPreviewProviderId,
    },
  ],
  applicants: [
    {
      'id': 'stud-1',
      'email': 'sofia@example.com',
      'full_name': 'Sofia Cruz',
      'role': 'student',
      'status': 'active',
      'setup_complete': true,
      'school': 'University of Santo Tomas',
      'course': 'BS Nursing',
      'gpa': 1.30,
      'year_level': 3,
      'region': 'NCR',
    },
  ],
  applications: [
    {'user_id': 'stud-1', 'scholarship_id': 'sch-1', 'status': 'submitted'},
  ],
  roster: const [],
  activity: const [],
);

PreviewFixtures _empty() => const PreviewFixtures(
  orgName: 'Bukas Foundation',
  personName: 'Elena Reyes',
  scholarships: [],
  applicants: [],
  applications: [],
  roster: [],
  activity: [],
);

PreviewFixtures _one(DateTime now) {
  final student = _uuid(1);
  return PreviewFixtures(
    orgName: 'Bukas Foundation',
    personName: 'Elena Reyes',
    scholarships: [
      _scholarship(
        'sch-1',
        'Next Chapter Scholarship',
        amount: 50000,
        slots: 1,
        deadline: now.add(const Duration(days: 1, hours: 12)),
        minGpa: 2.0,
      ),
    ],
    applicants: [
      _applicant(
        student,
        'Sofia Cruz',
        school: 'University of Santo Tomas',
        course: 'BS Nursing',
        gpa: 1.30,
        year: 3,
        region: 'NCR',
      ),
    ],
    applications: [
      {
        'user_id': student,
        'scholarship_id': 'sch-1',
        'status': 'submitted',
        'applied_at': _iso(now.subtract(const Duration(days: 1))),
      },
    ],
    roster: [
      OrganizationTeamMember(
        userId: _uuid(900),
        fullName: 'Elena Reyes',
        role: 'org_admin',
        createdAt: now.subtract(const Duration(days: 30)),
      ),
    ],
    activity: [
      OrganizationActivityLog(
        id: _uuid(950),
        actorName: 'Elena Reyes',
        action: 'scholarship_created',
        targetType: 'scholarship',
        details: const {'title': 'Next Chapter Scholarship'},
        createdAt: now,
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// showcase: a believable week in the workspace (landing-page demo captures)
// ---------------------------------------------------------------------------

PreviewFixtures _showcase(DateTime now) {
  Duration d(int days) => Duration(days: days);
  final sofia = _uuid(1, '5a1c');
  final people = <(String, String, String, String, double, int, String, num)>[
    (sofia, 'Sofia Cruz', 'University of Santo Tomas', 'BS Nursing', 1.30, 3, 'NCR', 18000),
    (_uuid(2, '5a1c'), 'Maya Santos', 'Bicol University', 'BS Education', 1.55, 2, 'Region V', 14500),
    (_uuid(3, '5a1c'), 'Paolo Garcia', 'Mapúa University', 'BS Civil Engineering', 1.75, 4, 'NCR', 22000),
    (_uuid(4, '5a1c'), 'Bea Villanueva', 'West Visayas State University', 'BS Accountancy', 1.45, 1, 'Region VI', 12000),
    (_uuid(5, '5a1c'), 'Joshua Ramos', 'Cebu Technological University', 'BS Information Technology', 1.60, 3, 'Region VII', 16500),
    (_uuid(6, '5a1c'), 'Nicole Tan', 'Ateneo de Davao University', 'BS Psychology', 1.40, 2, 'Region XI', 25000),
  ];
  final statuses = ['submitted', 'submitted', 'under_review', 'submitted', 'approved', 'under_review'];
  final programs = ['sch-1', 'sch-1', 'sch-2', 'sch-1', 'sch-2', 'sch-2'];
  return PreviewFixtures(
    orgName: 'Bukas Foundation',
    personName: 'Elena Reyes',
    personGender: 'female',
    scholarships: [
      _scholarship(
        'sch-1',
        'Next Chapter Scholarship',
        amount: 50000,
        slots: 2,
        deadline: now.add(d(45)),
        minGpa: 2.0,
        maxIncome: 30000,
      ),
      _scholarship(
        'sch-2',
        'Bukas STEM Scholarship',
        amount: 30000,
        slots: 5,
        deadline: now.add(d(21)),
        minGpa: 2.0,
      ),
    ],
    applicants: [
      for (final p in people)
        _applicant(
          p.$1,
          p.$2,
          school: p.$3,
          course: p.$4,
          gpa: p.$5,
          year: p.$6,
          region: p.$7,
          income: p.$8,
        ),
    ],
    applications: [
      for (var i = 0; i < people.length; i++)
        {
          'user_id': people[i].$1,
          'scholarship_id': programs[i],
          'status': statuses[i],
          'applied_at': _iso(now.subtract(Duration(days: 1 + i * 2, hours: 3))),
          // In-review and approved records were scored by the team evaluator.
          if (statuses[i] != 'submitted') ...{
            'endorsed_by': _uuid(901, '5a1c'),
            'endorsed_at': _iso(now.subtract(Duration(days: i, hours: 5))),
          },
          if (statuses[i] == 'approved') ...{
            'decided_by': kPreviewProviderId,
            'decided_at': _iso(now.subtract(const Duration(days: 1))),
          },
        },
    ],
    roster: [
      OrganizationTeamMember(userId: _uuid(900, '5a1c'), fullName: 'Isabel Cruz', role: 'org_admin', createdAt: now.subtract(d(90))),
      OrganizationTeamMember(userId: _uuid(901, '5a1c'), fullName: 'Marco Dela Rosa', role: 'org_evaluator', createdAt: now.subtract(d(60))),
      OrganizationTeamMember(userId: _uuid(902, '5a1c'), fullName: 'Grace Lim', role: 'org_evaluator', createdAt: now.subtract(d(30))),
    ],
    activity: [
      OrganizationActivityLog(id: _uuid(950, '5a1c'), actorName: 'Isabel Cruz', action: 'scholarship_created', targetType: 'scholarship', details: const {'title': 'Bukas STEM Scholarship'}, createdAt: now.subtract(d(3))),
      OrganizationActivityLog(id: _uuid(951, '5a1c'), actorName: 'Marco Dela Rosa', action: 'application_reviewed', targetType: 'application', details: const {'applicant': 'Paolo Garcia'}, createdAt: now.subtract(d(1))),
    ],
    documents: {
      sofia: [
        'Transcript of Records.pdf',
        'Certificate of Enrollment.pdf',
        'Personal essay.pdf',
        'Certificate of Indigency.pdf',
      ],
      people[2].$1: [
        'Transcript of Records.pdf',
        'Certificate of Enrollment.pdf',
        'Community project report.pdf',
      ],
    },
    evaluations: {
      people[2].$1: {
        'decision': 'endorsed',
        'score_academic': 8.5,
        'score_financial': 7.0,
        'score_leadership': 9.0,
        'score_vision': 8.0,
        'notes':
            'Led a barangay flood-mapping project; strong recommendation from his adviser.',
      },
    },
    // Marco checked Paolo's income and transcript when he endorsed him.
    verifications: {
      people[2].$1: [
        (kind: VerificationKind.income, documentIndex: null, name: 'Marco Dela Rosa', daysAgo: 3),
        (kind: VerificationKind.document, documentIndex: 0, name: 'Marco Dela Rosa', daysAgo: 3),
      ],
    },
  );
}

// ---------------------------------------------------------------------------
// worst
// ---------------------------------------------------------------------------

Map<String, dynamic> _scholarship(
  String id,
  String title, {
  required num amount,
  int? slots,
  required DateTime deadline,
  double minGpa = 0,
  bool active = true,
  num? maxIncome,
  List<int>? yearLevels,
  List<String>? courses,
  String? location,
}) => {
  'id': id,
  'title': title,
  'description': 'Fictional preview program.',
  'min_gpa': minGpa,
  'amount': amount,
  'award_amount': amount,
  'slots': slots,
  'deadline': _iso(deadline),
  'is_active': active,
  'created_by': kPreviewProviderId,
  'max_monthly_income': maxIncome,
  'required_year_levels': yearLevels,
  'required_courses': courses,
  'location_restriction': location,
};

/// Omitted keys mimic a profile whose optional columns are NULL.
Map<String, dynamic> _applicant(
  String id,
  String name, {
  String? school,
  String? course,
  double? gpa,
  int? year,
  String? region,
  String? province,
  String? city,
  num? income,
}) => {
  'id': id,
  'full_name': name,
  'role': 'student',
  'status': 'active',
  'setup_complete': true,
  'school': ?school,
  'course': ?course,
  'gpa': ?gpa,
  'year_level': ?year,
  'region': ?region,
  'province': ?province,
  'city_municipality': ?city,
  'monthly_family_income': ?income,
};

PreviewFixtures _worst(DateTime now) {
  Duration d(int days) => Duration(days: days);
  final programs = <Map<String, dynamic>>[
    _scholarship(
      'sch-w01',
      'Dr. Jose P. Rizal Memorial Scholarship for Outstanding Filipino Students in Science, Technology, Engineering and Mathematics, Continuing Students AY 2026–2027',
      amount: 12345678.9,
      slots: 120,
      deadline: now.add(d(45)),
      minGpa: 1.75,
      maxIncome: 25000,
      yearLevels: const [3, 4, 5, 6],
      courses: const [
        'BS Computer Engineering',
        'BS Electronics Engineering',
        'BS Information Technology',
        'BS Civil Engineering',
        'BS Mechanical Engineering',
        'BS Nursing',
      ],
      location:
          'Region IV-A (CALABARZON) and MIMAROPA, excluding Metro Manila residents',
    ),
    _scholarship(
      'sch-w02',
      'DOST-SEI Merit Scholarship',
      amount: 40000,
      slots: 1,
      deadline: now.add(const Duration(hours: 3)),
      minGpa: 2.0,
    ),
    _scholarship(
      'sch-w03',
      '&amp; <b>Tulong-Aral</b> **2026** "Kabataan"',
      amount: 0,
      deadline: now.add(const Duration(hours: 36)),
    ),
    _scholarship(
      'sch-w04',
      'A',
      amount: 1,
      slots: 500,
      deadline: now.add(d(13)),
    ),
    _scholarship(
      'sch-w05',
      'Ayala Foundation – Zobel de Ayala Scholars Program',
      amount: 2500000,
      slots: 500,
      deadline: now.subtract(d(30)),
      minGpa: 1.5,
    ),
    for (var i = 6; i <= 15; i++)
      _scholarship(
        'sch-w${i.toString().padLeft(2, '0')}',
        'Barangay Scholar Program – ${_regions[i % _regions.length]}',
        amount: 25000 + i * 1000,
        slots: i % 3 == 0 ? null : 10 * i,
        deadline: now.add(d(60 + i)),
        minGpa: 2.0,
      ),
    _scholarship(
      'sch-w16',
      'Archived Program 2024',
      amount: 30000,
      deadline: now.subtract(d(400)),
      active: false,
    ),
  ];

  final longName = 'Ma. Kristine Joy dela Cruz-Villanueva';
  final applicants = <Map<String, dynamic>>[
    _applicant(
      _uuid(1),
      longName,
      school: 'Polytechnic University of the Philippines – Sta. Mesa',
      course:
          'Bachelor of Science in Computer Engineering major in Embedded Systems (Honors Program)',
      gpa: 1.25,
      year: 4,
      region: 'Region IV-A (CALABARZON)',
      province: 'Laguna',
      city: 'Santa Rosa City',
      income: 12500,
    ),
    _applicant(_uuid(2), 'J', course: 'BSCS', gpa: 1.5, year: 2),
    // Optional profile fields all missing: no school, course, income, GWA 0.
    _applicant(_uuid(3), 'Jo', gpa: 0),
    _applicant(
      _uuid(4),
      'Juan Dela Cruz Jr.',
      school: 'Technological University of the Philippines – Manila',
      course: 'BS Electrical Engineering',
      gpa: 1.75,
      year: 2,
      region: 'NCR',
      income: 0,
    ),
    _applicant(
      _uuid(5),
      'Ricardo Gabriel Santos III',
      school: 'Ateneo de Manila University',
      course: 'AB Economics',
      gpa: 3.4,
      year: 5,
      region: 'NCR',
      income: 1250000,
    ),
    _applicant(
      _uuid(6),
      'Nor-Aisa Ampatuan-Mangudadatu',
      school: 'Mindanao State University – Iligan Institute of Technology',
      course: 'BS Marine Transportation',
      gpa: 2.10,
      year: 1,
      region: 'BARMM',
      province: 'Maguindanao del Sur',
      city: 'Buluan',
      income: 8000,
    ),
    _applicant(_uuid(7), '🦊 Fox', school: 'University of the Philippines Diliman', course: 'BA Broadcast Communication', gpa: 1.8, year: 3),
    _applicant(_uuid(8), '', school: 'University of Santo Tomas', course: 'BS Nursing', gpa: 1.6, year: 3),
    _applicant(_uuid(9), '  Sam   Lee ', school: 'De La Salle University', course: 'BS Accountancy', gpa: 2.0, year: 4),
    _applicant(
      _uuid(10),
      'Aleksandra Wiśniewska-Kowalczyk',
      school: 'Ateneo de Davao University',
      course: 'BS Biology',
      gpa: 9.99,
      year: 6,
    ),
    _applicant(_uuid(11), 'Đặng Thị Ngọc Hân', school: 'Far Eastern University', course: 'BS Pharmacy', gpa: 1.9, year: 2),
    _applicant(_uuid(12), '王秀英', school: 'Chiang Kai Shek College', course: 'BS Hotel and Restaurant Management', gpa: 2.2, year: 3),
    _applicant(_uuid(13), 'نور الهدى عبد الرحمن', school: 'Mindanao State University – Marawi', course: 'BS Education', gpa: 1.7, year: 2),
    _applicant(_uuid(14), 'María José de la Cruz y Fernández', school: 'University of San Carlos', course: 'BS Architecture', gpa: 1.0, year: 5),
    _applicant(_uuid(15), 'dana', school: 'Holy Angel University', course: 'BS Nursing', gpa: 2.5, year: 1),
    // _uuid(17) and _uuid(18) deliberately have no profile row.
  ];

  final statuses = [
    'submitted',
    'under_review',
    'approved',
    'rejected',
    'withdrawn',
    'awarded',
    'draft',
  ];
  Map<String, dynamic> app(
    int user,
    String program,
    String status, {
    DateTime? applied,
    bool endorsed = false,
    DateTime? decided,
    String? notes,
  }) => {
    'user_id': _uuid(user),
    'scholarship_id': program,
    'status': status,
    'applied_at': applied == null ? null : _iso(applied),
    'endorsed_by': endorsed ? _uuid(901) : null,
    'endorsed_at': endorsed ? _iso(now.subtract(d(2))) : null,
    'decided_by': decided == null ? null : kPreviewProviderId,
    'decided_at': decided == null ? null : _iso(decided),
    'notes': notes,
  };

  final longNote =
      List.generate(
        24,
        (i) =>
            'Magandang araw po. Ako po si $longName, ikatlong taon sa PUP Sta. Mesa. Ang aking ina ay may maliit na tindahan at ang aking ama ay tricycle driver; <script>alert(1)</script> **bold** &amp; "quotes". Line ${i + 1}.',
      ).join('\n').substring(0, 2000);

  final applications = <Map<String, dynamic>>[
    app(1, 'sch-w01', 'submitted', applied: now, notes: longNote),
    app(2, 'sch-w01', 'submitted', applied: now.subtract(d(12))),
    app(3, 'sch-w02', 'submitted', applied: null),
    app(4, 'sch-w02', 'under_review', applied: now.subtract(d(1095))),
    app(5, 'sch-w03', 'under_review', applied: now.add(d(3)), endorsed: true),
    app(6, 'sch-w03', 'under_review', applied: DateTime.utc(1970), endorsed: true),
    app(7, 'sch-w04', 'approved', applied: now.subtract(d(500)), endorsed: true, decided: now.subtract(d(100))),
    app(8, 'sch-w05', 'awarded', applied: now.subtract(d(60)), endorsed: true, decided: now.subtract(d(50))),
    app(9, 'sch-w05', 'rejected', applied: now.subtract(d(40)), decided: now.subtract(d(39))),
    app(10, 'sch-w01', 'withdrawn', applied: now.subtract(d(20))),
    app(11, 'sch-w01', 'draft', applied: null),
    app(12, 'sch-w06', 'submitted', applied: now.subtract(d(5))),
    app(13, 'sch-w07', 'submitted', applied: now.subtract(d(6))),
    app(14, 'sch-w08', 'submitted', applied: now.subtract(d(7))),
    app(15, 'sch-w09', 'submitted', applied: now.subtract(d(8))),
    app(17, 'sch-w10', 'submitted', applied: now.subtract(d(9))),
    // No profile row, legacy JSON note: the provider fallback invents GWA/region.
    app(18, 'sch-w11', 'submitted', applied: now.subtract(d(10)), notes: '{"full_name":"Ramon Magsaysay Dela Paz","course":"BS Fisheries"}'),
    for (var i = 0; i < 26; i++)
      app(
        1 + i % 15,
        'sch-w${((i % 15) + 1).toString().padLeft(2, '0')}',
        statuses[i % statuses.length],
        applied: now.subtract(d(14 + i)),
        endorsed: statuses[i % statuses.length] == 'under_review' && i.isEven,
        decided: const ['approved', 'rejected', 'awarded'].contains(statuses[i % statuses.length])
            ? now.subtract(d(14 + i)).add(d(i % 4 == 0 ? 40 : 3))
            : null,
      ),
  ];

  final roster = <OrganizationTeamMember>[
    OrganizationTeamMember(userId: _uuid(900), fullName: longName, role: 'org_admin', createdAt: now.subtract(d(400))),
    OrganizationTeamMember(userId: _uuid(901), fullName: 'Konstantin Oberhauser-Wettstein', role: 'reviewer', assignedScholarshipCount: 1, createdAt: now.subtract(d(90))),
    OrganizationTeamMember(userId: _uuid(902), fullName: 'Dr. Aleksandra Wiśniewska-Kowalczyk, MD, PhD, CPA', role: 'reviewer', createdAt: now),
    OrganizationTeamMember(userId: _uuid(903), fullName: 'J', role: 'reviewer', assignedScholarshipCount: 12, createdAt: now.subtract(d(12))),
    OrganizationTeamMember(userId: _uuid(904), fullName: 'Jo', role: 'finance'),
    OrganizationTeamMember(userId: _uuid(905), fullName: 'Juan Dela Cruz Jr.', role: 'reviewer', active: false, createdAt: now.add(d(2))),
    OrganizationTeamMember(userId: _uuid(906), fullName: '', role: 'finance', createdAt: now.subtract(d(1095))),
    OrganizationTeamMember(userId: _uuid(907), fullName: '王秀英', role: 'reviewer', assignedScholarshipCount: 3, createdAt: DateTime.utc(1970)),
    OrganizationTeamMember(userId: _uuid(908), fullName: 'Team Member', role: 'reviewer'),
    OrganizationTeamMember(userId: _uuid(909), fullName: 'Team Member', role: 'reviewer'),
    OrganizationTeamMember(userId: '5', fullName: 'Bartholomew Fitzgerald-Northwind', role: 'finance', createdAt: now.subtract(d(8))),
  ];

  OrganizationActivityLog log(int n, String actor, String action, DateTime when, [Map<String, dynamic> details = const {}]) =>
      OrganizationActivityLog(
        id: _uuid(950 + n),
        actorName: actor,
        action: action,
        targetType: 'scholarship',
        details: details,
        createdAt: when,
      );
  final activity = <OrganizationActivityLog>[
    log(1, 'bartholomew.fitzgerald@northwind-industries-holdings.example.com', 'scholarship_created', now, {'title': programs.first['title']}),
    log(2, 'System', 'user_deleted', now.subtract(d(12))),
    log(3, '', 'role_and_status_updated', now.subtract(d(1095))),
    log(4, longName, 'scholarship_deleted', now.add(d(3)), {'name': 'A'}),
    log(5, 'J', 'application_endorsed', DateTime.utc(1970), {'target_label': ''}),
    log(6, 'Juan Dela Cruz Jr.', 'scholarship_updated', now.subtract(d(2))),
  ];

  return PreviewFixtures(
    orgName:
        'Bukas Pag-asa Foundation for Scholarship and Educational Assistance of the Philippines, Incorporated',
    personName: longName,
    scholarships: programs,
    applicants: applicants,
    applications: applications,
    roster: roster,
    activity: activity,
  );
}

const _regions = [
  'NCR',
  'Ilocos Region',
  'Cagayan Valley',
  'Central Luzon',
  'CALABARZON',
  'MIMAROPA',
  'Bicol Region',
  'Western Visayas',
  'Central Visayas',
  'Eastern Visayas',
  'Zamboanga Peninsula',
  'Northern Mindanao',
  'Davao Region',
  'SOCCSKSARGEN',
  'Caraga',
  'BARMM',
];

// ---------------------------------------------------------------------------
// huge
// ---------------------------------------------------------------------------

const _first = [
  'Maria', 'Jose', 'Juan', 'Ana', 'Kristine', 'Mark', 'Angelica', 'John Paul',
  'Mary Grace', 'Jericho', 'Bea', 'Carlo', 'Sofia', 'Miguel', 'Jasmine',
];
const _last = [
  'Santos', 'Reyes', 'Cruz', 'Bautista', 'Ocampo', 'Garcia', 'Mendoza',
  'Torres', 'Villanueva', 'dela Cruz', 'Aquino', 'Ramos', 'Castillo', 'Flores',
];
const _schools = [
  'University of the Philippines Diliman',
  'Polytechnic University of the Philippines – Sta. Mesa',
  'Mindanao State University – Iligan Institute of Technology',
  'Technological University of the Philippines – Manila',
  'Bicol University',
];

PreviewFixtures _huge(DateTime now) {
  final programs = [
    for (var i = 1; i <= 12; i++)
      _scholarship(
        'sch-h${i.toString().padLeft(2, '0')}',
        'Barangay Scholar Program – ${_regions[i % _regions.length]}',
        amount: 20000 + i * 5000,
        slots: 100 * i,
        deadline: now.add(Duration(days: 10 + i * 5)),
        minGpa: 2.0,
      ),
  ];
  final applicants = [
    for (var i = 1; i <= 400; i++)
      _applicant(
        _uuid(i, '4d00'),
        '${_first[i % _first.length]} ${_last[(i * 7) % _last.length]}',
        school: _schools[i % _schools.length],
        course: 'BS Nursing',
        gpa: 1.0 + (i % 20) / 10,
        year: 1 + i % 4,
        region: _regions[i % _regions.length],
        income: 5000 + (i % 40) * 1000,
      ),
  ];
  const statuses = [
    'submitted',
    'submitted',
    'under_review',
    'approved',
    'rejected',
    'awarded',
  ];
  final applications = [
    for (var i = 0; i < 1000; i++)
      {
        'user_id': _uuid(1 + i % 400, '4d00'),
        'scholarship_id': 'sch-h${((i % 12) + 1).toString().padLeft(2, '0')}',
        'status': statuses[i % statuses.length],
        'applied_at': _iso(now.subtract(Duration(hours: 5 * i))),
        if (statuses[i % statuses.length] == 'under_review' && i.isEven) 'endorsed_by': _uuid(901),
      },
  ];
  return PreviewFixtures(
    orgName: 'Bukas Foundation',
    personName: 'Elena Reyes',
    scholarships: programs,
    applicants: applicants,
    applications: applications,
    roster: [
      for (var i = 0; i < 1284; i++)
        OrganizationTeamMember(
          userId: _uuid(2000 + i, '4e00'),
          fullName: '${_first[i % _first.length]} ${_last[(i * 3) % _last.length]}',
          role: i == 0 ? 'org_admin' : (i % 5 == 0 ? 'finance' : 'reviewer'),
          assignedScholarshipCount: i % 4,
          createdAt: now.subtract(Duration(days: i)),
        ),
    ],
    activity: [
      OrganizationActivityLog(
        id: _uuid(950),
        actorName: 'Elena Reyes',
        action: 'scholarship_updated',
        targetType: 'scholarship',
        createdAt: now,
      ),
    ],
  );
}
