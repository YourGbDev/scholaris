import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/profile/models/residency.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/provider/services/provider_masterlist_exporter.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/services/application_readiness.dart';
import 'package:scholaris/features/scholarships/services/matching_engine.dart';
import 'package:scholaris/features/suggested_scholars/models/suggested_scholar.dart';
import 'package:scholaris/features/suggested_scholars/services/suggested_scholars_service.dart';
import 'package:scholaris/features/vault/models/lgu_document_presets.dart';
import 'package:scholaris/features/vault/models/vault_document.dart';

final _deadline = DateTime(2030, 1, 1);

StudentProfile _student({
  String? city = 'Ormoc City',
  String? barangay = 'Cogon',
  String region = 'Region VIII',
}) => StudentProfile(
  id: 's1',
  fullName: 'Juan Dela Cruz',
  region: region,
  cityMunicipality: city,
  barangay: barangay,
  gpa: 1.5,
  gpaScale: 'five_point',
  yearLevel: 2,
  course: 'BS Education',
  monthlyFamilyIncome: 12000,
  setupComplete: true,
);

Scholarship _scholarship({
  String id = 'sch1',
  String title = 'Ormoc City Scholarship',
  List<String>? cities,
  List<String>? barangays,
  String? locationRestriction,
  double amount = 10000,
}) => Scholarship(
  id: id,
  title: title,
  minGpa: 0,
  deadline: _deadline,
  locationRestriction: locationRestriction,
  requiredCities: cities,
  requiredBarangays: barangays,
  amount: amount,
);

ApplicantProfile _profile(
  String id, {
  String name = 'Applicant',
  String? school = 'Eastern Visayas State University',
  String? barangay = 'Cogon',
  String? city = 'Ormoc City',
  double gpa = 1.75,
  double? income = 9000,
}) => ApplicantProfile(
  id: id,
  fullName: name,
  school: school,
  course: 'BS Education',
  yearLevel: 2,
  gpa: gpa,
  region: 'Region VIII',
  cityMunicipality: city,
  barangay: barangay,
  monthlyFamilyIncome: income,
  bio: 'Private bio text',
);

Application _app(
  String id,
  String userId,
  ApplicationStatus status, {
  String scholarshipId = 'sch1',
  DateTime? appliedAt,
}) => Application(
  id: id,
  userId: userId,
  scholarshipId: scholarshipId,
  status: status,
  appliedAt: appliedAt,
);

/// Minimal RFC 4180 parser used to prove round-trips.
List<List<String>> _parseCsv(String csv) {
  final records = <List<String>>[];
  var field = StringBuffer();
  var record = <String>[];
  var inQuotes = false;
  for (var i = 0; i < csv.length; i++) {
    final c = csv[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < csv.length && csv[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      record.add(field.toString());
      field = StringBuffer();
    } else if (c == '\r' && i + 1 < csv.length && csv[i + 1] == '\n') {
      record.add(field.toString());
      records.add(record);
      record = <String>[];
      field = StringBuffer();
      i++;
    } else {
      field.write(c);
    }
  }
  expect(
    field.isEmpty && record.isEmpty,
    isTrue,
    reason: 'CSV must end with CRLF',
  );
  return records;
}

void main() {
  group('residency helpers', () {
    test('cleanPlaceName trims, collapses whitespace and nulls blanks', () {
      expect(cleanPlaceName('  Ormoc   City  '), 'Ormoc City');
      expect(cleanPlaceName('\tCogon\n'), 'Cogon');
      expect(cleanPlaceName('   '), isNull);
      expect(cleanPlaceName(null), isNull);
    });

    test('placeMatches: null/empty/blank restriction is unrestricted', () {
      expect(placeMatches(null, null), isTrue);
      expect(placeMatches(null, const []), isTrue);
      expect(placeMatches(null, const ['  ']), isTrue);
      expect(placeMatches('Tacloban City', null), isTrue);
    });

    test('placeMatches is case- and whitespace-insensitive', () {
      expect(placeMatches('ormoc city', const ['Ormoc City']), isTrue);
      expect(placeMatches('  ORMOC   CITY ', const ['Ormoc City']), isTrue);
      expect(placeMatches('Tacloban City', const ['Ormoc City']), isFalse);
      expect(placeMatches(null, const ['Ormoc City']), isFalse);
      expect(placeMatches('  ', const ['Ormoc City']), isFalse);
    });

    test(
      'cleanPlaceList de-duplicates case-insensitively, first spelling wins',
      () {
        expect(cleanPlaceList([' Ormoc  City ', 'ormoc city', '', 'Kananga']), [
          'Ormoc City',
          'Kananga',
        ]);
        expect(cleanPlaceList(['', '  ']), isNull);
        expect(cleanPlaceList(null), isNull);
      },
    );

    test('validatePlaceName enforces the 100-character limit', () {
      expect(validatePlaceName('A' * 100), isNull);
      expect(validatePlaceName('A' * 101), isNotNull);
      expect(validatePlaceName(null), isNull);
    });

    test('property: placeMatches agrees with normalized equality', () {
      final rng = Random(42);
      const names = ['Ormoc City', 'Tacloban City', 'Palo', 'Cogon', 'Linao'];
      String mangle(String s) {
        final b = StringBuffer(' ' * rng.nextInt(3));
        for (final ch in s.split('')) {
          b.write(rng.nextBool() ? ch.toUpperCase() : ch.toLowerCase());
          if (ch == ' ') b.write(' ' * rng.nextInt(3));
        }
        b.write(' ' * rng.nextInt(3));
        return b.toString();
      }

      for (var i = 0; i < 500; i++) {
        final value = names[rng.nextInt(names.length)];
        final allowed = [
          names[rng.nextInt(names.length)],
          names[rng.nextInt(names.length)],
        ];
        final expected = allowed.contains(value);
        expect(
          placeMatches(mangle(value), allowed.map(mangle).toList()),
          expected,
        );
      }
    });
  });

  group('model serialization', () {
    test(
      'Scholarship decodes residency lists and tolerates missing columns',
      () {
        final legacy = Scholarship.fromJson({
          'id': 'a',
          'title': 'Old',
          'min_gpa': 0,
          'deadline': '2030-01-01',
        });
        expect(legacy.requiredCities, isNull);
        expect(legacy.requiredBarangays, isNull);
        final lgu = Scholarship.fromJson({
          'id': 'b',
          'title': 'LGU',
          'min_gpa': 0,
          'deadline': '2030-01-01',
          'required_cities': ['Ormoc City'],
          'required_barangays': ['Cogon', 'Linao'],
        });
        expect(lgu.requiredCities, ['Ormoc City']);
        expect(lgu.requiredBarangays, ['Cogon', 'Linao']);
      },
    );

    test('StudentProfile reads barangay but toDbRow never writes it', () {
      final p = StudentProfile.fromJson({
        'id': 'u',
        'city_municipality': 'Ormoc City',
        'barangay': 'Cogon',
      });
      expect(p.barangay, 'Cogon');
      expect(p.toDbRow().containsKey('barangay'), isFalse);
      expect(StudentProfile.fromJson({'id': 'u'}).barangay, isNull);
    });

    test('residencyDbRow cleans values like the database trigger', () {
      final p = _student(city: '  Ormoc   City ', barangay: '   ');
      expect(p.residencyDbRow(), {
        'city_municipality': 'Ormoc City',
        'barangay': null,
      });
    });

    test(
      'ApplicantProfile decodes barangay from provider_applicant_profiles',
      () {
        final a = ApplicantProfile.fromJson({'id': 'x', 'barangay': 'Cogon'});
        expect(a.barangay, 'Cogon');
        expect(ApplicantProfile.fromJson({'id': 'x'}).barangay, isNull);
      },
    );
  });

  group('MatchingEngine residency', () {
    final engine = MatchingEngine();

    test('unrestricted scholarship matches any or missing residency', () {
      for (final s in [
        _scholarship(),
        _scholarship(cities: const [], barangays: const []),
      ]) {
        expect(
          MatchingEngine.failedCriteria(
            _student(city: null, barangay: null),
            s,
          ),
          isEmpty,
        );
        expect(
          MatchingEngine.failedCriteria(_student(city: 'Tacloban City'), s),
          isEmpty,
        );
      }
    });

    test(
      'Ormoc City restriction matches "ormoc city" and rejects Tacloban',
      () {
        final s = _scholarship(cities: const ['Ormoc City']);
        expect(
          MatchingEngine.failedCriteria(_student(city: ' ormoc  city '), s),
          isEmpty,
        );
        expect(
          MatchingEngine.failedCriteria(_student(city: 'Tacloban City'), s),
          [EligibilityCriterion.city],
        );
        expect(MatchingEngine.failedCriteria(_student(city: null), s), [
          EligibilityCriterion.city,
        ]);
      },
    );

    test(
      'barangay restriction is enforced independently and in canonical order',
      () {
        final s = _scholarship(
          cities: const ['Ormoc City'],
          barangays: const ['Cogon', 'Linao'],
          locationRestriction: 'Region VIII',
        );
        expect(
          MatchingEngine.failedCriteria(_student(barangay: 'COGON'), s),
          isEmpty,
        );
        expect(MatchingEngine.failedCriteria(_student(barangay: 'Punta'), s), [
          EligibilityCriterion.barangay,
        ]);
        expect(
          MatchingEngine.failedCriteria(
            _student(region: 'NCR', city: 'Manila', barangay: null),
            s,
          ),
          [
            EligibilityCriterion.region,
            EligibilityCriterion.city,
            EligibilityCriterion.barangay,
          ],
        );
      },
    );

    test('getEligible filters by residency', () {
      final ormoc = _scholarship(id: 'o', cities: const ['Ormoc City']);
      final open = _scholarship(id: 'n');
      final result = engine.getEligible(_student(city: 'Tacloban City'), [
        ormoc,
        open,
      ], now: DateTime(2026, 12, 7));
      expect(result.map((s) => s.id), ['n']);
    });

    test(
      'readiness explains a residency mismatch with an actionable reason',
      () {
        final s = _scholarship(cities: const ['Ormoc City']);
        final r = evaluateApplicationReadiness(
          profile: _student(city: null),
          scholarship: s,
          referenceNow: DateTime(2026, 12, 7),
        );
        expect(r.missingCriteria, [EligibilityCriterion.city]);
        expect(r.reasons.single, contains('Ormoc City'));
        expect(r.reasons.single, contains('add your city'));
      },
    );
  });

  group('SuggestedScholarsService residency', () {
    test(
      'server-enforced residency is reported as matched, not "to confirm"',
      () {
        const scholar = SuggestedScholar(
          id: 'c1',
          fullName: 'Candidate',
          course: 'BS Education',
          yearLevel: 2,
          gpa: 1.5,
          region: 'Region VIII',
        );
        final s = _scholarship(
          cities: const ['Ormoc City'],
          barangays: const ['Cogon'],
        );
        final matches = const SuggestedScholarsService().match(s, const [
          scholar,
        ], now: DateTime(2026, 12, 7));
        expect(matches, hasLength(1));
        expect(matches.single.matchedCriteria, [
          EligibilityCriterion.city,
          EligibilityCriterion.barangay,
        ]);
        expect(matches.single.toConfirmOnApplication, isEmpty);
      },
    );
  });

  group('LGU vault presets', () {
    test('cover the PH LGU requirements and map to existing kinds', () {
      final labels = LguDocumentPreset.values.map((p) => p.label).toList();
      expect(labels, contains('Barangay Certificate of Indigency'));
      expect(labels, contains('Certificate of Residency'));
      expect(labels.any((l) => l.contains("Voter's Certificate")), isTrue);
      expect(labels.any((l) => l.contains('Form 138')), isTrue);
      expect(labels.any((l) => l.contains('COR')), isTrue);
      expect(labels.any((l) => l.contains('ITR')), isTrue);
      for (final p in LguDocumentPreset.values) {
        expect(VaultDocumentKind.values, contains(p.kind));
        expect(p.label.trim().length, inInclusiveRange(1, 120));
        expect(const [
          'transcript',
          'certificate_of_indigency',
          'certificate_of_grades',
          'recommendation_letter',
          'enrollment_certificate',
          'id_document',
          'other',
        ], contains(p.applicationDocumentType));
      }
    });

    test('income documents keep the guardian-consent kind', () {
      expect(
        LguDocumentPreset.barangayIndigency.kind,
        VaultDocumentKind.incomeProof,
      );
      expect(
        LguDocumentPreset.itrOrNonFiling.kind,
        VaultDocumentKind.incomeProof,
      );
      expect(LguDocumentPreset.barangayIndigency.isIncomeDocument, isTrue);
      expect(
        LguDocumentPreset.certificateOfResidency.isIncomeDocument,
        isFalse,
      );
    });

    test(
      'missingFrom matches saved labels case-insensitively and ignores deleted',
      () {
        VaultDocument doc(String label, {bool deleted = false}) =>
            VaultDocument(
              id: label,
              userId: 'u',
              kind: VaultDocumentKind.other,
              label: label,
              storagePath: 'u/x.pdf',
              sizeBytes: 1,
              mime: 'application/pdf',
              createdAt: DateTime(2026),
              deletedAt: deleted ? DateTime(2026) : null,
            );
        final missing = LguDocumentPreset.missingFrom([
          doc(' certificate of residency '),
          doc('Barangay Certificate of Indigency', deleted: true),
        ]);
        expect(
          missing,
          isNot(contains(LguDocumentPreset.certificateOfResidency)),
        );
        expect(missing, contains(LguDocumentPreset.barangayIndigency));
        expect(missing, hasLength(LguDocumentPreset.values.length - 1));
      },
    );
  });

  group('ProviderMasterlistExporter', () {
    const exporter = ProviderMasterlistExporter();
    final sch1 = _scholarship(
      id: 'sch1',
      title: 'Ormoc City Scholarship',
      amount: 10000,
    );
    final sch2 = _scholarship(
      id: 'sch2',
      title: 'Barangay Grant',
      amount: 5000,
    );
    final profiles = {
      'u1': _profile('u1', name: 'Ana Cruz', barangay: 'Cogon'),
      'u2': _profile(
        'u2',
        name: 'Ben Diaz',
        barangay: 'cogon',
        school: 'eastern visayas state university',
      ),
      'u3': _profile(
        'u3',
        name: 'Cara Lim',
        barangay: 'Linao',
        school: 'Ormoc City College',
      ),
      'u4': _profile('u4', name: 'Dan Uy', barangay: null, school: null),
      'u5': _profile('u5', name: 'Eve Go', barangay: 'Linao'),
      'u6': _profile('u6', name: 'Fay Ong', barangay: 'Cogon'),
    };
    final apps = [
      _app('a1', 'u1', ApplicationStatus.approved),
      _app('a2', 'u2', ApplicationStatus.awarded),
      _app('a3', 'u3', ApplicationStatus.underReview),
      _app('a4', 'u4', ApplicationStatus.submitted),
      _app('a5', 'u5', ApplicationStatus.draft),
      _app('a6', 'u6', ApplicationStatus.withdrawn),
      _app('a7', 'u3', ApplicationStatus.approved, scholarshipId: 'sch2'),
      _app('a8', 'u1', ApplicationStatus.rejected, scholarshipId: 'sch2'),
      _app('a9', 'u1', ApplicationStatus.approved, scholarshipId: 'other'),
    ];

    test('drops draft, withdrawn and out-of-scope applications', () {
      final m = exporter.build(
        scholarships: [sch1, sch2],
        applications: apps,
        profiles: profiles,
      );
      final ids = m.rows.map((r) => r.applicationId).toSet();
      expect(ids, {'a1', 'a2', 'a3', 'a4', 'a7', 'a8'});
      expect(m.toCsv(), isNot(contains('Eve Go')));
      expect(m.toCsv(), isNot(contains('Fay Ong')));
      expect(m.toCsv(), isNot(contains('a9')));
    });

    test('draft/withdrawn stay excluded even when explicitly requested', () {
      final m = exporter.build(
        scholarships: [sch1],
        applications: apps,
        profiles: profiles,
        statuses: {
          ApplicationStatus.draft,
          ApplicationStatus.withdrawn,
          ApplicationStatus.approved,
        },
      );
      expect(m.rows.map((r) => r.applicationId), ['a1']);
    });

    test(
      'barangay breakdown aggregates accurately (case-insensitive grouping)',
      () {
        final m = exporter.build(
          scholarships: [sch1, sch2],
          applications: apps,
          profiles: profiles,
        );
        expect(m.barangayBreakdown, [
          // a1 approved 10000, a2 awarded 10000, a8 rejected
          const BarangayBreakdown(
            barangay: 'Cogon',
            applicantCount: 3,
            approvedCount: 2,
            committedPesos: 20000,
          ),
          // a3 under review, a7 approved 5000
          const BarangayBreakdown(
            barangay: 'Linao',
            applicantCount: 2,
            approvedCount: 1,
            committedPesos: 5000,
          ),
          const BarangayBreakdown(
            barangay: kMasterlistUnspecified,
            applicantCount: 1,
            approvedCount: 0,
            committedPesos: 0,
          ),
        ]);
        expect(m.applicantCount, 6);
        expect(m.approvedCount, 3);
        expect(m.committedPesos, 25000);
      },
    );

    test('school breakdown aggregates accurately', () {
      final m = exporter.build(
        scholarships: [sch1, sch2],
        applications: apps,
        profiles: profiles,
      );
      expect(m.schoolBreakdown, [
        const SchoolBreakdown(
          school: 'Eastern Visayas State University',
          applicantCount: 3,
          approvedCount: 2,
        ),
        const SchoolBreakdown(
          school: 'Ormoc City College',
          applicantCount: 2,
          approvedCount: 1,
        ),
        const SchoolBreakdown(
          school: kMasterlistUnspecified,
          applicantCount: 1,
          approvedCount: 0,
        ),
      ]);
    });

    test('property: breakdown totals always equal row totals', () {
      final rng = Random(7);
      const barangays = ['Cogon', 'COGON', 'Linao', 'Punta', null];
      const statuses = ApplicationStatus.values;
      for (var round = 0; round < 50; round++) {
        final ps = <String, ApplicantProfile>{};
        final as = <Application>[];
        for (var i = 0; i < 40; i++) {
          ps['u$i'] = _profile(
            'u$i',
            barangay: barangays[rng.nextInt(barangays.length)],
          );
          as.add(
            _app(
              'a$i',
              'u$i',
              statuses[rng.nextInt(statuses.length)],
              scholarshipId: rng.nextBool() ? 'sch1' : 'sch2',
            ),
          );
        }
        final m = exporter.build(
          scholarships: [sch1, sch2],
          applications: as,
          profiles: ps,
        );
        final expected = as.where(
          (a) =>
              a.status != ApplicationStatus.draft &&
              a.status != ApplicationStatus.withdrawn,
        );
        expect(m.applicantCount, expected.length);
        expect(
          m.barangayBreakdown.fold<int>(0, (s, b) => s + b.applicantCount),
          m.applicantCount,
        );
        expect(
          m.barangayBreakdown.fold<int>(0, (s, b) => s + b.approvedCount),
          m.approvedCount,
        );
        expect(
          m.barangayBreakdown.fold<double>(0, (s, b) => s + b.committedPesos),
          m.committedPesos,
        );
        expect(
          m.schoolBreakdown.fold<int>(0, (s, b) => s + b.applicantCount),
          m.applicantCount,
        );
        expect(
          m.barangayBreakdown
              .map((b) => b.barangay.toLowerCase())
              .toSet()
              .length,
          m.barangayBreakdown.length,
        );
      }
    });

    test('CSV has the exact headers, CRLF records and round-trips', () {
      final m = exporter.build(
        scholarships: [sch1, sch2],
        applications: apps,
        profiles: profiles,
      );
      final csv = m.toCsv();
      final parsed = _parseCsv(csv);
      expect(parsed.first, kMasterlistCsvHeaders);
      expect(
        parsed.first.join(','),
        'Application ID,Applicant Name,School,Course,Year Level,City/Municipality,'
        'Barangay,GPA,Status,Scholarship,Award Amount (PHP),Submitted At',
      );
      expect(parsed, hasLength(1 + m.rows.length));
      for (var i = 0; i < m.rows.length; i++) {
        expect(parsed[i + 1], m.rows[i].toCells());
      }
      expect(m.toCsv(excelBom: true).startsWith('﻿'), isTrue);
    });

    test('RFC 4180 quoting: commas, quotes and newlines', () {
      expect(csvField('plain'), 'plain');
      expect(csvField('Cruz, Ana'), '"Cruz, Ana"');
      expect(csvField('Ana "Bing" Cruz'), '"Ana ""Bing"" Cruz"');
      expect(csvField('line1\nline2'), '"line1\nline2"');
      expect(csvField('a\r\nb'), '"a\r\nb"');
      final m = exporter.build(
        scholarships: [sch1],
        applications: [_app('q1', 'q', ApplicationStatus.submitted)],
        profiles: {
          'q': _profile(
            'q',
            name: 'Dela Cruz, "Bing"',
            school: 'School\nof Arts',
          ),
        },
      );
      final row = _parseCsv(m.toCsv())[1];
      expect(row[1], 'Dela Cruz, "Bing"');
      // Names are cleaned (whitespace collapsed) before export.
      expect(row[2], 'School of Arts');
    });

    test('formula injection is neutralized', () {
      expect(csvField('=CMD|"/C calc"!A0'), '"\'=CMD|""/C calc""!A0"');
      expect(csvField('+1'), "'+1");
      expect(csvField('-2+3'), "'-2+3");
      expect(csvField('@SUM(A1:A2)'), "'@SUM(A1:A2)");
      expect(csvField('\tTAB'), "'\tTAB");
      expect(csvField('\rCR'), '"\'\rCR"');
      expect(csvField('Safe=Value'), 'Safe=Value');
      final m = exporter.build(
        scholarships: [_scholarship(title: '=HYPERLINK("http://x")')],
        applications: [_app('f1', 'f', ApplicationStatus.submitted)],
        profiles: {
          'f': _profile(
            'f',
            name: '=CMD|\' /C calc\'!A0',
            barangay: '@SUM(1)',
            school: '+1',
          ),
        },
      );
      final row = _parseCsv(m.toCsv())[1];
      for (final cell in row) {
        if (cell.isEmpty) continue;
        expect(
          const ['=', '+', '-', '@', '\t', '\r'].contains(cell[0]),
          isFalse,
          reason: 'cell "$cell" could be evaluated as a formula',
        );
      }
      expect(row[1], "'=CMD|' /C calc'!A0");
      expect(row[6], "'@SUM(1)");
      expect(row[2], "'+1");
    });

    test('zero sensitive fields in CSV headers, output or summary', () {
      final m = exporter.build(
        scholarships: [sch1, sch2],
        applications: apps,
        profiles: profiles,
      );
      final csv = m.toCsv();
      final summary = m.toSummaryText(generatedAt: DateTime.utc(2026, 12, 7));
      final headerLine = csv.split('\r\n').first.toLowerCase();
      for (final banned in [
        'income',
        'birth',
        'phone',
        'email',
        'gender',
        'disab',
        'indigenous',
        'guardian',
        'bio',
      ]) {
        expect(headerLine, isNot(contains(banned)));
      }
      for (final out in [csv, summary]) {
        expect(out, isNot(contains('9000')), reason: 'monthly income leaked');
        expect(out, isNot(contains('Private bio text')));
      }
    });

    test('formats GPA, award amount and submission time in PHT', () {
      final m = exporter.build(
        scholarships: [sch1],
        applications: [
          _app(
            't1',
            't',
            ApplicationStatus.approved,
            appliedAt: DateTime.utc(2026, 12, 6, 20, 5),
          ),
          _app('t2', 'z', ApplicationStatus.submitted),
        ],
        profiles: {
          't': _profile('t', name: 'A', gpa: 1.25),
          'z': _profile('z', name: 'B', gpa: 0),
        },
      );
      final cells = m.rows.first.toCells();
      expect(cells[7], '1.25');
      expect(cells[10], '10000.00');
      expect(cells[11], '2026-12-07 04:05');
      expect(
        m.rows.last.toCells()[7],
        '',
        reason: 'unset GPA (0) exports blank',
      );
    });

    test(
      'missing profile exports blank applicant fields instead of failing',
      () {
        final m = exporter.build(
          scholarships: [sch1],
          applications: [_app('m1', 'ghost', ApplicationStatus.submitted)],
          profiles: const {},
        );
        expect(m.rows.single.applicantName, '');
        expect(m.barangayBreakdown.single.barangay, kMasterlistUnspecified);
      },
    );

    test('summary report lists totals and breakdowns', () {
      final m = exporter.build(
        scholarships: [sch1, sch2],
        applications: apps,
        profiles: profiles,
      );
      final text = m.toSummaryText(
        title: 'Ormoc City Scholarship Masterlist',
        generatedAt: DateTime.utc(2026, 12, 7, 1),
        preparedBy: 'City Scholarship Office',
      );
      expect(text, contains('Generated: 2026-12-07 09:00 (PHT)'));
      expect(text, contains('Prepared by: City Scholarship Office'));
      expect(text, contains('Approved / awarded scholars: 3'));
      expect(text, contains('Committed amount: PHP 25,000.00'));
      expect(
        text,
        contains('Cogon: 3 applicant(s), 2 approved, PHP 20,000.00 committed'),
      );
      expect(text, contains('Ormoc City College: 2 applicant(s), 1 approved'));
      expect(text, contains('RA 10173'));
    });

    test('missing or unusable award amount is never replaced with a figure', () {
      // A scholarship row without a usable amount (0, negative, NaN) must
      // export "Not specified", not an invented peso default.
      for (final bad in [0.0, -1.0, double.nan, double.infinity]) {
        final unpriced = _scholarship(id: 'np', title: 'Unpriced Grant', amount: bad);
        final m = exporter.build(
          scholarships: [unpriced, sch1],
          applications: [
            _app('n1', 'u1', ApplicationStatus.approved, scholarshipId: 'np'),
            _app('n2', 'u2', ApplicationStatus.approved),
          ],
          profiles: profiles,
        );
        final unpricedRow = m.rows.firstWhere((r) => r.applicationId == 'n1');
        expect(unpricedRow.awardAmount, isNull);
        expect(unpricedRow.toCells()[10], kMasterlistAwardNotSpecified);
        final csv = m.toCsv();
        expect(csv, isNot(contains('50000')));
        final parsedRow = _parseCsv(csv).firstWhere((r) => r.first == 'n1');
        expect(parsedRow[10], kMasterlistAwardNotSpecified);
        // Only the known 10,000 award is committed.
        expect(m.committedPesos, 10000);
        expect(m.approvedWithoutAwardCount, 1);
        final text = m.toSummaryText(generatedAt: DateTime.utc(2026, 12, 7));
        expect(text, contains('Unpriced Grant (award amount Not specified)'));
        expect(text, contains('Committed amount: PHP 10,000.00'));
        expect(text, contains('excludes 1 approved scholar(s)'));
        expect(text, isNot(contains('50,000')));
      }
    });

    test('download CSV carries a UTF-8 BOM; clipboard CSV never does', () {
      final m = exporter.build(
        scholarships: [sch1],
        applications: [_app('b1', 'n', ApplicationStatus.submitted)],
        profiles: {'n': _profile('n', name: 'Niño Peña')},
      );
      final download = m.toDownloadCsv();
      final clipboard = m.toClipboardCsv();
      expect(download.startsWith(kUtf8Bom), isTrue);
      expect(kUtf8Bom.codeUnits, [0xFEFF]);
      expect(clipboard.contains(kUtf8Bom), isFalse);
      expect(download, '$kUtf8Bom$clipboard');
      expect(clipboard, contains('Niño Peña'));
    });

    test('formula escaping is preserved in download and clipboard CSV', () {
      final m = exporter.build(
        scholarships: [_scholarship(id: 'f', title: '=HYPERLINK("x")')],
        applications: [_app('f1', 'f', ApplicationStatus.submitted, scholarshipId: 'f')],
        profiles: {'f': _profile('f', name: '@SUM(A1:A2)', school: '+cmd')},
      );
      for (final csv in [m.toClipboardCsv(), m.toDownloadCsv().substring(1)]) {
        final row = _parseCsv(csv)[1];
        expect(row[1], "'@SUM(A1:A2)");
        expect(row[2], "'+cmd");
        expect(row[9], "'=HYPERLINK(\"x\")");
      }
    });

    test('formatPesos groups thousands', () {
      expect(formatPesos(0), 'PHP 0.00');
      expect(formatPesos(1234567.5), 'PHP 1,234,567.50');
      expect(formatPesos(999), 'PHP 999.00');
    });
  });
}
