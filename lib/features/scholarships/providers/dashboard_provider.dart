// lib/features/scholarships/providers/dashboard_provider.dart
//
// Derived, read-only dashboard state for the Discover home surface. It composes
// the existing matches / catalog / bookmarks / applications providers into the
// compact "at a glance" summary (match, closing-soon, saved, applied counts)
// plus the deadline-urgent closing-soon list.
//
// No database access: every input already flows through the existing providers.
// Deadline math is deterministic — the reference time can be injected via
// [dashboardReferenceNowProvider] so tests never depend on an uncontrolled
// DateTime.now().

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../applications/models/application.dart';
import '../../applications/providers/applications_provider.dart';
import '../../applications/services/application_filters.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../../shared/utils/constants.dart';
import '../models/scholarship.dart';
import 'scholarships_provider.dart';

/// The derived counts + closing-soon list that power the Discover dashboard.
class DashboardInfo {
  const DashboardInfo({
    required this.matchCount,
    required this.closingSoonCount,
    required this.savedCount,
    required this.appliedCount,
    required this.pendingApplicationCount,
    required this.closingSoonScholarships,
  });

  /// Number of personalized matches for the signed-in student.
  final int matchCount;

  /// Every open scholarship closing within the "closing soon" window, matches
  /// included. Powers the Home tile, so it can be larger than
  /// [closingSoonScholarships] (which leaves out matches already shown above).
  final int closingSoonCount;

  /// Number of scholarships the signed-in student has saved.
  final int savedCount;

  /// Number of active (non-withdrawn) applications the signed-in student has
  /// submitted. Matches the "Applied" badge semantics on Discover/Saved —
  /// see [ApplicationFilters.isActive] — so the pill and the badges agree.
  final int appliedCount;

  /// Applications still in flight (draft / submitted / under review).
  final int pendingApplicationCount;

  /// Deadline-urgent scholarships, soonest first. Already deduplicated against
  /// the personalized matches (see [buildDashboardInfo]).
  final List<Scholarship> closingSoonScholarships;
}

/// Injectable reference time used for deadline math. Defaults to the current
/// time; tests override this to keep closing-soon calculations deterministic.
/// Home's pull-to-refresh invalidates it so a long-open app re-reads the clock.
final dashboardReferenceNowProvider = Provider<DateTime>(
  (ref) => DateTime.now(),
);

/// Scholarships in [catalog] that close within the same "closing soon" window
/// the discovery filter uses ([isClosingSoon]) and are still open, sorted by
/// soonest deadline. "Open" is day-granular ([isDeadlinePassed]), so a
/// scholarship stays listed for the whole of its deadline day.
/// Deterministic and unit-testable.
List<Scholarship> closingSoonScholarships(
  List<Scholarship> catalog, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final soon = catalog
      .where((s) => isClosingSoon(s.deadline.difference(reference).inDays))
      .where((s) => !isDeadlinePassed(s.deadline, now: reference))
      .toList()
    ..sort((a, b) {
      final deadlineCmp = a.deadline.compareTo(b.deadline);
      if (deadlineCmp != 0) return deadlineCmp;
      return 0;
    });
  return soon;
}

/// Pure derivation of the dashboard summary from existing provider state.
///
/// The closing-soon surface is built from the browse remainder (catalog minus
/// the personalized matches) — the exact deduplication semantics Day 8
/// established for the browse section. A scholarship that is both a match and
/// part of the catalog therefore appears exactly once on the dashboard, and it
/// is never shown twice on the same screen (the matches section already
/// surfaces it with its urgency chip).
///
/// The count differs on purpose: [DashboardInfo.closingSoonCount] counts every
/// open scholarship closing soon, matches included, so the Home tile reflects
/// all urgent deadlines rather than only the ones listed in that section.
DashboardInfo buildDashboardInfo({
  required List<Scholarship> matches,
  required List<Scholarship> catalog,
  required Set<String> bookmarkIds,
  required List<Application> applications,
  required DateTime now,
}) {
  final matchIds = matches.map((s) => s.id).toSet();
  final browse = catalog.where((s) => !matchIds.contains(s.id)).toList();
  final closingSoon = closingSoonScholarships(browse, now: now);
  final seenIds = <String>{};
  final everything = [
    ...matches,
    ...catalog,
  ].where((s) => seenIds.add(s.id)).toList();
  final closingSoonTotal = closingSoonScholarships(everything, now: now).length;

  return DashboardInfo(
    matchCount: matches.length,
    closingSoonCount: closingSoonTotal,
    savedCount: bookmarkIds.length,
    appliedCount:
        applications.where(ApplicationFilters.isActive).length,
    pendingApplicationCount: ApplicationFilters.pendingCount(applications),
    closingSoonScholarships: closingSoon,
  );
}

/// The Discover dashboard, composed from the existing matches / catalog /
/// bookmarks / applications providers. Bound to the authenticated user through
/// those providers, so it can never leak another user's state. When a
/// dependency fails to load the dashboard surfaces nothing rather than showing
/// misleading zero counts.
final dashboardProvider = FutureProvider<DashboardInfo>((ref) async {
  final matches = await ref.watch(matchesProvider.future);
  final catalog = await ref.watch(scholarshipsProvider.future);
  final bookmarkIds = await ref.watch(bookmarksProvider.future);
  final applications = await ref.watch(applicationsProvider.future);
  final now = ref.watch(dashboardReferenceNowProvider);

  return buildDashboardInfo(
    matches: matches,
    catalog: catalog,
    bookmarkIds: bookmarkIds,
    applications: applications,
    now: now,
  );
});
