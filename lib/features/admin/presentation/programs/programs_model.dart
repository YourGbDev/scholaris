// Data helpers for the super-admin Programs screen: provider naming,
// status/scope/provider/search filtering, sorting and the CSV export.

import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

/// Shown wherever a value was never recorded (no invented fallbacks).
const kNotRecorded = 'Not recorded';

String? _clean(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

/// Provider display name: organization, then profile name, then the
/// provider text stored on the scholarship, otherwise "Not recorded".
String adminProgramProviderName(
  Scholarship s,
  Map<String, Map<String, dynamic>> providersMap,
) {
  final info = s.createdBy != null ? providersMap[s.createdBy] : null;
  return _clean(info?['organization']) ??
      _clean(info?['full_name']) ??
      _clean(s.provider) ??
      kNotRecorded;
}

String adminIsoDate(DateTime d) => d.toIso8601String().split('T').first;

enum ProgramSortKey { title, amount, deadline, applications }

/// One scholarship with everything the table needs resolved up front.
class ProgramRow {
  const ProgramRow({
    required this.scholarship,
    required this.providerName,
    required this.demand,
    required this.verified,
  });

  final Scholarship scholarship;
  final String providerName;
  final int demand;
  final bool verified;

  String get id => scholarship.id;
  bool get isActive => scholarship.isActive;
  bool get isClosed => scholarship.deadline.isBefore(DateTime.now());
}

/// Programs that are closed, or declare no slots, need a second look.
bool programNeedsReview(Scholarship s) {
  final closed = s.deadline.isBefore(DateTime.now());
  return closed || s.slots == null || s.slots! <= 0;
}

bool programMatchesScope(Scholarship s, String scope) {
  if (scope == 'all') return true;
  final loc = (s.locationRestriction ?? '').toLowerCase();
  switch (scope) {
    case 'ncr':
      return loc.contains('ncr');
    case 'regional':
      return loc.isNotEmpty && !loc.contains('ncr');
    case 'nationwide':
      return loc.isEmpty;
  }
  return true;
}

bool programMatchesProviderType(
  Scholarship s,
  String type,
  Map<String, ProviderVerification> verifMap,
) {
  if (type == 'all') return true;
  final v = s.createdBy != null ? verifMap[s.createdBy] : null;
  final pType = v?.providerType ?? 'foundation';
  if (type == 'org') return pType == 'organization' || pType == 'foundation';
  if (type == 'individual') return pType == 'individual';
  return true;
}

bool programMatchesSearch(ProgramRow r, String query) {
  if (query.isEmpty) return true;
  final s = r.scholarship;
  final text =
      '${s.title} ${r.providerName} ${s.coverage} ${s.description ?? ''} '
              '${(s.requiredCourses ?? []).join(" ")} ${s.locationRestriction ?? ''}'
          .toLowerCase();
  return text.contains(query);
}

List<ProgramRow> sortPrograms(
  List<ProgramRow> rows,
  ProgramSortKey? key,
  bool ascending,
) {
  if (key == null) return rows;
  final out = [...rows];
  int cmp(ProgramRow a, ProgramRow b) {
    switch (key) {
      case ProgramSortKey.title:
        return a.scholarship.title.toLowerCase().compareTo(
          b.scholarship.title.toLowerCase(),
        );
      case ProgramSortKey.amount:
        return a.scholarship.amount.compareTo(b.scholarship.amount);
      case ProgramSortKey.deadline:
        return a.scholarship.deadline.compareTo(b.scholarship.deadline);
      case ProgramSortKey.applications:
        return a.demand.compareTo(b.demand);
    }
  }

  out.sort((a, b) => ascending ? cmp(a, b) : cmp(b, a));
  return out;
}

String programsCsv(List<ProgramRow> rows) {
  final buffer = StringBuffer()
    ..writeln(
      'ID,Title,Provider,Committed Amount,Frequency,Coverage,Slots,Application Demand,Deadline,Min GPA,Status,Location Restriction',
    );
  for (final r in rows) {
    final s = r.scholarship;
    buffer.writeln(
      '"${s.id}","${s.title}","${r.providerName}","${s.amount}","${s.frequency}","${s.coverage}","${s.slots ?? 0}","${r.demand}","${adminIsoDate(s.deadline)}","${s.minGpa}","${s.isActive ? 'active' : 'paused'}","${s.locationRestriction ?? 'Nationwide'}"',
    );
  }
  return buffer.toString();
}
