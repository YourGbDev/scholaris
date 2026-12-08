// lib/features/provider/services/provider_masterlist_exporter.dart
//
// Pure-Dart masterlist for LGU / Local Scholarship Board sign-off (Track 6).
// Builds per-applicant rows, barangay and school breakdowns, an RFC 4180 CSV
// and a plain-text printable summary from data the provider can already see.
//
// Privacy (RA 10173): the only applicant data accepted is ApplicantProfile,
// the column-minimized provider view (provider_applicant_profiles). Even of
// that, only academic and residency fields are exported: name, school,
// course, year level, city/municipality, barangay and GPA. Household income
// and showcase content are never exported. Draft and withdrawn applications
// are always dropped, even if a caller passes them in.
//
// CSV safety: every cell that begins with =, +, -, @, tab or carriage return
// is prefixed with an apostrophe so spreadsheet apps do not evaluate it as a
// formula (CSV/formula injection), then quoted per RFC 4180 when it contains
// a comma, double quote, CR or LF. Records end with CRLF.

import 'package:flutter/foundation.dart';

import '../../applications/models/application.dart';
import '../../profile/models/applicant_profile.dart';
import '../../profile/models/residency.dart';
import '../../scholarships/models/scholarship.dart';

/// Label used when an applicant has not provided a barangay or school.
const String kMasterlistUnspecified = 'Unspecified';

/// Award cell/summary label when a scholarship has no usable award amount.
/// The exporter never substitutes a default peso figure.
const String kMasterlistAwardNotSpecified = 'Not specified';

/// UTF-8 byte-order mark. Prepended to downloaded CSV files so Excel shows
/// ñ and other non-ASCII names correctly; never part of clipboard text.
const String kUtf8Bom = '﻿';

/// The scholarship's per-scholar award, or null when it is not a finite,
/// positive amount. A missing or unusable amount is reported as
/// [kMasterlistAwardNotSpecified], never replaced with an invented figure.
double? masterlistAwardAmount(Scholarship scholarship) {
  final amount = scholarship.amount;
  return amount.isFinite && amount > 0 ? amount : null;
}

/// Award text for summaries: pesos, or [kMasterlistAwardNotSpecified].
String formatAwardAmount(double? amount) =>
    amount == null ? kMasterlistAwardNotSpecified : formatPesos(amount);

/// Exact CSV header row, in column order.
const List<String> kMasterlistCsvHeaders = [
  'Application ID',
  'Applicant Name',
  'School',
  'Course',
  'Year Level',
  'City/Municipality',
  'Barangay',
  'GPA',
  'Status',
  'Scholarship',
  'Award Amount (PHP)',
  'Submitted At',
];

/// Statuses that can never appear in a masterlist.
const Set<ApplicationStatus> kMasterlistExcludedStatuses = {
  ApplicationStatus.draft,
  ApplicationStatus.withdrawn,
};

/// Statuses that count as approved and commit the scholarship's award.
const Set<ApplicationStatus> kMasterlistApprovedStatuses = {
  ApplicationStatus.approved,
  ApplicationStatus.awarded,
};

/// Human status label used in the CSV and summary.
String masterlistStatusLabel(ApplicationStatus status) => switch (status) {
  ApplicationStatus.draft => 'Draft',
  ApplicationStatus.submitted => 'Submitted',
  ApplicationStatus.underReview => 'Endorsed (under review)',
  ApplicationStatus.approved => 'Approved',
  ApplicationStatus.rejected => 'Rejected',
  ApplicationStatus.withdrawn => 'Withdrawn',
  ApplicationStatus.awarded => 'Awarded',
};

/// One exported applicant/application line.
@immutable
class MasterlistRow {
  const MasterlistRow({
    required this.applicationId,
    required this.applicantName,
    required this.school,
    required this.course,
    required this.yearLevel,
    required this.cityMunicipality,
    required this.barangay,
    required this.gpa,
    required this.status,
    required this.scholarshipId,
    required this.scholarshipTitle,
    required this.awardAmount,
    required this.submittedAt,
  });

  final String applicationId;
  final String applicantName;
  final String? school;
  final String? course;
  final int? yearLevel;
  final String? cityMunicipality;
  final String? barangay;

  /// Null when the applicant profile has no GPA recorded (stored as 0).
  final double? gpa;
  final ApplicationStatus status;
  final String scholarshipId;
  final String scholarshipTitle;

  /// The scholarship's per-scholar award amount in pesos, or null when the
  /// scholarship has no usable amount (see [masterlistAwardAmount]).
  final double? awardAmount;
  final DateTime? submittedAt;

  bool get isApproved => kMasterlistApprovedStatuses.contains(status);

  /// Cells in [kMasterlistCsvHeaders] order, before CSV escaping.
  List<String> toCells() => [
    applicationId,
    applicantName,
    school ?? '',
    course ?? '',
    yearLevel?.toString() ?? '',
    cityMunicipality ?? '',
    barangay ?? '',
    gpa == null ? '' : gpa!.toStringAsFixed(2),
    masterlistStatusLabel(status),
    scholarshipTitle,
    awardAmount == null
        ? kMasterlistAwardNotSpecified
        : awardAmount!.toStringAsFixed(2),
    submittedAt == null ? '' : formatPhilippineDateTime(submittedAt!),
  ];
}

/// Applicants, approvals and committed pesos for one barangay.
@immutable
class BarangayBreakdown {
  const BarangayBreakdown({
    required this.barangay,
    required this.applicantCount,
    required this.approvedCount,
    required this.committedPesos,
  });

  final String barangay;
  final int applicantCount;
  final int approvedCount;

  /// Sum of known award amounts for approved/awarded applications.
  final double committedPesos;

  @override
  bool operator ==(Object other) =>
      other is BarangayBreakdown &&
      other.barangay == barangay &&
      other.applicantCount == applicantCount &&
      other.approvedCount == approvedCount &&
      other.committedPesos == committedPesos;

  @override
  int get hashCode =>
      Object.hash(barangay, applicantCount, approvedCount, committedPesos);

  @override
  String toString() =>
      'BarangayBreakdown($barangay, $applicantCount, $approvedCount, $committedPesos)';
}

/// Applicants and approvals for one school.
@immutable
class SchoolBreakdown {
  const SchoolBreakdown({
    required this.school,
    required this.applicantCount,
    required this.approvedCount,
  });

  final String school;
  final int applicantCount;
  final int approvedCount;

  @override
  bool operator ==(Object other) =>
      other is SchoolBreakdown &&
      other.school == school &&
      other.applicantCount == applicantCount &&
      other.approvedCount == approvedCount;

  @override
  int get hashCode => Object.hash(school, applicantCount, approvedCount);

  @override
  String toString() =>
      'SchoolBreakdown($school, $applicantCount, $approvedCount)';
}

/// A built masterlist: rows plus aggregates, with CSV and summary renderers.
@immutable
class ProviderMasterlist {
  const ProviderMasterlist({
    required this.scholarships,
    required this.rows,
    required this.barangayBreakdown,
    required this.schoolBreakdown,
  });

  /// Scholarships in scope, in the order given.
  final List<Scholarship> scholarships;

  /// Sorted by scholarship title, applicant name, then application id.
  final List<MasterlistRow> rows;

  /// Sorted by applicant count (desc), then name; "Unspecified" last.
  final List<BarangayBreakdown> barangayBreakdown;

  /// Sorted by applicant count (desc), then name; "Unspecified" last.
  final List<SchoolBreakdown> schoolBreakdown;

  int get applicantCount => rows.length;
  int get approvedCount => rows.where((r) => r.isApproved).length;
  double get committedPesos => rows
      .where((r) => r.isApproved)
      .fold(0.0, (sum, r) => sum + (r.awardAmount ?? 0));

  /// Approved/awarded rows whose scholarship has no usable award amount;
  /// these are excluded from [committedPesos] rather than estimated.
  int get approvedWithoutAwardCount =>
      rows.where((r) => r.isApproved && r.awardAmount == null).length;

  /// RFC 4180 CSV with a header row and CRLF record endings. Set
  /// [excelBom] to prepend a UTF-8 byte-order mark ([kUtf8Bom]) so Excel
  /// shows ñ and other non-ASCII names correctly.
  String toCsv({bool excelBom = false}) {
    final buffer = StringBuffer();
    if (excelBom) buffer.write(kUtf8Bom);
    buffer.write(csvRecord(kMasterlistCsvHeaders));
    for (final row in rows) {
      buffer.write(csvRecord(row.toCells()));
    }
    return buffer.toString();
  }

  /// CSV for a downloaded `.csv` file: UTF-8 BOM first.
  String toDownloadCsv() => toCsv(excelBom: true);

  /// CSV for the clipboard: no BOM (it would paste as a stray character).
  String toClipboardCsv() => toCsv();

  /// Plain-text summary for printing or pasting into a memo. [generatedAt]
  /// is shown in Philippine time.
  String toSummaryText({
    String title = 'Scholarship Masterlist Summary',
    required DateTime generatedAt,
    String? preparedBy,
  }) {
    final b = StringBuffer()
      ..writeln(title)
      ..writeln('=' * title.length)
      ..writeln('Generated: ${formatPhilippineDateTime(generatedAt)} (PHT)');
    if (preparedBy != null && preparedBy.trim().isNotEmpty) {
      b.writeln('Prepared by: ${preparedBy.trim()}');
    }
    b
      ..writeln()
      ..writeln('Scholarships:');
    for (final s in scholarships) {
      final award = masterlistAwardAmount(s);
      b.writeln(
        award == null
            ? '  - ${s.title} (award amount $kMasterlistAwardNotSpecified)'
            : '  - ${s.title} (award ${formatPesos(award)} per scholar)',
      );
    }
    b
      ..writeln()
      ..writeln('Applicants (excluding drafts and withdrawn): $applicantCount')
      ..writeln('Approved / awarded scholars: $approvedCount')
      ..writeln('Committed amount: ${formatPesos(committedPesos)}');
    final unpriced = approvedWithoutAwardCount;
    if (unpriced > 0) {
      b.writeln(
        '  (excludes $unpriced approved scholar(s) whose award amount is '
        '${kMasterlistAwardNotSpecified.toLowerCase()})',
      );
    }
    b
      ..writeln()
      ..writeln('By barangay')
      ..writeln('-----------');
    for (final r in barangayBreakdown) {
      b.writeln(
        '  ${r.barangay}: ${r.applicantCount} applicant(s), '
        '${r.approvedCount} approved, ${formatPesos(r.committedPesos)} committed',
      );
    }
    if (barangayBreakdown.isEmpty) b.writeln('  (none)');
    b
      ..writeln()
      ..writeln('By school')
      ..writeln('---------');
    for (final r in schoolBreakdown) {
      b.writeln(
        '  ${r.school}: ${r.applicantCount} applicant(s), '
        '${r.approvedCount} approved',
      );
    }
    if (schoolBreakdown.isEmpty) b.writeln('  (none)');
    b
      ..writeln()
      ..writeln(
        'Contains academic and residency details only. Handle under '
        'the Data Privacy Act of 2012 (RA 10173).',
      )
      ..writeln()
      ..writeln('Reviewed by: ______________________   Date: __________')
      ..writeln('Approved by: ______________________   Date: __________');
    return b.toString();
  }
}

/// Builds [ProviderMasterlist]s. Stateless and side-effect free.
class ProviderMasterlistExporter {
  const ProviderMasterlistExporter();

  /// Builds a masterlist for [scholarships].
  ///
  /// Applications whose scholarship is not in [scholarships], and every
  /// draft or withdrawn application, are dropped. [statuses] optionally
  /// narrows the export further (for example to approved and awarded only
  /// for a sign-off list). [profiles] maps applicant user id to the
  /// privacy-safe ApplicantProfile; a missing profile exports blank applicant
  /// fields rather than failing.
  ProviderMasterlist build({
    required List<Scholarship> scholarships,
    required Iterable<Application> applications,
    required Map<String, ApplicantProfile> profiles,
    Set<ApplicationStatus>? statuses,
  }) {
    final byId = {for (final s in scholarships) s.id: s};
    final seen = <String>{};
    final rows = <MasterlistRow>[];
    for (final app in applications) {
      if (kMasterlistExcludedStatuses.contains(app.status)) continue;
      if (statuses != null && !statuses.contains(app.status)) continue;
      final scholarship = byId[app.scholarshipId];
      if (scholarship == null) continue;
      if (!seen.add(app.id)) continue;
      final profile = profiles[app.userId];
      final gpa = profile?.gpa;
      rows.add(
        MasterlistRow(
          applicationId: app.id,
          applicantName: cleanPlaceName(profile?.fullName) ?? '',
          school: cleanPlaceName(profile?.school),
          course: cleanPlaceName(profile?.course),
          yearLevel: profile?.yearLevel,
          cityMunicipality: cleanPlaceName(profile?.cityMunicipality),
          barangay: cleanPlaceName(profile?.barangay),
          gpa: gpa == null || gpa <= 0 ? null : gpa,
          status: app.status,
          scholarshipId: scholarship.id,
          scholarshipTitle: scholarship.title,
          awardAmount: masterlistAwardAmount(scholarship),
          submittedAt: app.appliedAt,
        ),
      );
    }
    rows.sort((a, b) {
      final t = a.scholarshipTitle.toLowerCase().compareTo(
        b.scholarshipTitle.toLowerCase(),
      );
      if (t != 0) return t;
      final n = a.applicantName.toLowerCase().compareTo(
        b.applicantName.toLowerCase(),
      );
      if (n != 0) return n;
      return a.applicationId.compareTo(b.applicationId);
    });

    return ProviderMasterlist(
      scholarships: List.unmodifiable(scholarships),
      rows: List.unmodifiable(rows),
      barangayBreakdown: List.unmodifiable(barangayBreakdownOf(rows)),
      schoolBreakdown: List.unmodifiable(schoolBreakdownOf(rows)),
    );
  }

  /// Barangay aggregates. Names are grouped case-insensitively (first
  /// spelling wins); a missing barangay is grouped as "Unspecified".
  static List<BarangayBreakdown> barangayBreakdownOf(
    Iterable<MasterlistRow> rows,
  ) {
    final groups = <String, _Group>{};
    for (final r in rows) {
      final key = placeNameKey(r.barangay) ?? '';
      final g = groups.putIfAbsent(
        key,
        () => _Group(r.barangay ?? kMasterlistUnspecified, key.isEmpty),
      );
      g.add(r);
    }
    final sorted = groups.values.toList()..sort(_compareGroups);
    return [
      for (final g in sorted)
        BarangayBreakdown(
          barangay: g.name,
          applicantCount: g.applicants,
          approvedCount: g.approved,
          committedPesos: g.committed,
        ),
    ];
  }

  /// School aggregates, grouped like [barangayBreakdownOf].
  static List<SchoolBreakdown> schoolBreakdownOf(Iterable<MasterlistRow> rows) {
    final groups = <String, _Group>{};
    for (final r in rows) {
      final key = placeNameKey(r.school) ?? '';
      final g = groups.putIfAbsent(
        key,
        () => _Group(r.school ?? kMasterlistUnspecified, key.isEmpty),
      );
      g.add(r);
    }
    final sorted = groups.values.toList()..sort(_compareGroups);
    return [
      for (final g in sorted)
        SchoolBreakdown(
          school: g.name,
          applicantCount: g.applicants,
          approvedCount: g.approved,
        ),
    ];
  }

  static int _compareGroups(_Group a, _Group b) {
    if (a.unspecified != b.unspecified) return a.unspecified ? 1 : -1;
    final c = b.applicants.compareTo(a.applicants);
    if (c != 0) return c;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }
}

class _Group {
  _Group(this.name, this.unspecified);
  final String name;
  final bool unspecified;
  int applicants = 0;
  int approved = 0;
  double committed = 0;

  void add(MasterlistRow r) {
    applicants++;
    if (r.isApproved) {
      approved++;
      committed += r.awardAmount ?? 0;
    }
  }
}

const Set<String> _formulaTriggers = {'=', '+', '-', '@', '\t', '\r'};

/// Neutralizes a cell that a spreadsheet would treat as a formula by
/// prefixing an apostrophe.
String neutralizeCsvFormula(String cell) =>
    cell.isNotEmpty && _formulaTriggers.contains(cell[0]) ? "'$cell" : cell;

/// One escaped CSV field (formula-neutralized, then RFC 4180 quoted).
String csvField(String cell) {
  final safe = neutralizeCsvFormula(cell);
  final needsQuotes =
      safe.contains(',') ||
      safe.contains('"') ||
      safe.contains('\n') ||
      safe.contains('\r');
  return needsQuotes ? '"${safe.replaceAll('"', '""')}"' : safe;
}

/// One CSV record terminated by CRLF.
String csvRecord(List<String> cells) => '${cells.map(csvField).join(',')}\r\n';

/// `yyyy-MM-dd HH:mm` in Philippine Standard Time (UTC+8, no DST).
String formatPhilippineDateTime(DateTime value) {
  final pht = value.toUtc().add(const Duration(hours: 8));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${pht.year.toString().padLeft(4, '0')}-${two(pht.month)}-'
      '${two(pht.day)} ${two(pht.hour)}:${two(pht.minute)}';
}

/// `PHP 1,234,567.50` (ASCII, safe for any printer or text encoding).
String formatPesos(double amount) {
  final fixed = amount.abs().toStringAsFixed(2);
  final dot = fixed.indexOf('.');
  final whole = fixed
      .substring(0, dot)
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  return '${amount < 0 ? '-' : ''}PHP $whole${fixed.substring(dot)}';
}
