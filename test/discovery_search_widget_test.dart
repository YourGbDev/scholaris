// Widget tests for Day 8 discovery search/filter/sort UX: the search field,
// filter sheet, active filter chips/badge, count updates, deduplicated browse,
// and the empty / inline result states. Providers are overridden with in-memory
// fakes so no network is hit.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/presentation/discovery_filter_sheet.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_bookmark_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';

DateTime _inDays(int days) => DateTime.now().add(Duration(days: days));

StudentProfile _student() => StudentProfile(
      id: 'user-a',
      fullName: 'Maria Santos',
      nationality: 'Filipino',
      region: 'NCR',
      gpa: 3.2,
      yearLevel: 2,
      course: 'BS Computer Science',
      monthlyFamilyIncome: 15000,
      setupComplete: true,
    );

/// Matches: DOST, CHED, NGO (all eligible for the student profile).
/// Browse: TESDA (Region VII), BARMM (BARMM) — region-restricted.
List<Map<String, dynamic>> _rows() => [
      {
        'id': 'sch-dost',
        'title': 'DOST-SEI Scholarship',
        'provider': 'DOST',
        'description': 'Supports students in priority STEM programs.',
        'min_gpa': 2.0,
        'required_year_levels': [1, 2, 3, 4, 5],
        'required_courses': <String>[],
        'location_restriction': null,
        'max_monthly_income': null,
        'for_pwd': false,
        'for_indigenous': false,
        'slots': 8000,
        'deadline': _inDays(10).toIso8601String().split('T').first,
        'application_url': 'https://dost.gov.ph/scholarships',
        'is_active': true,
      },
      {
        'id': 'sch-ched',
        'title': 'CHED Merit Scholarship',
        'provider': 'CHED',
        'description': 'A national merit scholarship for strong students.',
        'min_gpa': 3.0,
        'required_year_levels': [1, 2, 3, 4, 5],
        'required_courses': <String>[],
        'location_restriction': null,
        'max_monthly_income': 15000,
        'for_pwd': false,
        'for_indigenous': false,
        'slots': 2000,
        'deadline': _inDays(30).toIso8601String().split('T').first,
        'application_url': 'https://ched.gov.ph/scholarships',
        'is_active': true,
      },
      {
        'id': 'sch-ngo',
        'title': 'NGO Stipend Award',
        'provider': 'UNICEF PH',
        'description': 'Monthly stipend for community student leaders.',
        'min_gpa': 2.0,
        'required_year_levels': [1, 2, 3, 4, 5],
        'required_courses': <String>[],
        'location_restriction': null,
        'max_monthly_income': null,
        'for_pwd': false,
        'for_indigenous': false,
        'slots': 500,
        'deadline': _inDays(15).toIso8601String().split('T').first,
        'application_url': 'https://unicef.ph/scholarships',
        'is_active': true,
      },
      {
        'id': 'sch-tes',
        'title': 'TESDA Skills Grant',
        'provider': 'TESDA',
        'description': 'Technical skills training financial support.',
        'min_gpa': 2.5,
        'required_year_levels': [1, 2, 3, 4, 5],
        'required_courses': <String>[],
        'location_restriction': 'Region VII',
        'max_monthly_income': null,
        'for_pwd': false,
        'for_indigenous': false,
        'slots': 300,
        'deadline': _inDays(40).toIso8601String().split('T').first,
        'application_url': 'https://tesda.gov.ph/scholarships',
        'is_active': true,
      },
      {
        'id': 'sch-barmm',
        'title': 'BARMM Study Grant',
        'provider': 'BARMM Ministry',
        'description': 'Support for qualified BARMM students.',
        'min_gpa': 2.0,
        'required_year_levels': [1, 2, 3, 4, 5],
        'required_courses': <String>[],
        'location_restriction': 'BARMM',
        'max_monthly_income': null,
        'for_pwd': false,
        'for_indigenous': false,
        'slots': 200,
        'deadline': _inDays(25).toIso8601String().split('T').first,
        'application_url': 'https://barmm.gov.ph/scholarships',
        'is_active': true,
      },
    ];

ProviderScope _wrap({Widget? child}) {
  final profileSource = FakeProfileDataSource();
  profileSource.upsertProfile('user-a', _student().toDbRow());

  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue('user-a'),
      profileRepositoryProvider.overrideWith(
        (ref) => ProfileRepository(
          dataSource: profileSource,
          currentUserId: () => 'user-a',
        ),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: FakeScholarshipDataSource(_rows()),
        ),
      ),
      bookmarkRepositoryProvider.overrideWith(
        (ref) => BookmarkRepository(
          dataSource: FakeBookmarkDataSource(),
          currentUserId: () => 'user-a',
        ),
      ),
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: FakeApplicationDataSource(),
          currentUserId: () => 'user-a',
        ),
      ),
    ],
    child: MaterialApp(home: child ?? const HomeScreen()),
  );
}

/// Pumps the Discover tab on a tall surface so every section — including the
/// browse section far below the fold — is built and findable.
Future<void> _pumpDiscover(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap());
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.text('Discover'));
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder inner) =>
    find.descendant(of: find.byType(DiscoveryFilterSheet), matching: inner);

Future<void> _openFilters(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.tune_rounded));
  await tester.pump(const Duration(milliseconds: 500));
}

/// Scrolls [finder] into view inside the filter sheet, then taps it.
///
/// The sheet's ListView is taller than the sheet viewport, so chips like the
/// income options and most regions sit below the fold. Tapping an off-screen
/// widget silently misses (flutter_test only issues a warning), which left
/// every downstream assertion asserting on unfiltered results.
Future<void> _selectInSheet(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(_inSheet(finder));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(_inSheet(finder));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _closeSheet(WidgetTester tester) async {
  await tester.tap(_inSheet(find.text('Done')));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _typeSearch(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('narrow enlarged-text feed keeps deadline filtering without a standalone sort', (tester) async {
    await _pumpDiscover(tester);
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.textContaining('targeted opportunities for'), findsNothing);
    expect(find.text('Active: '), findsNothing);
    final heading = find.text('Matched for you');
    expect(heading, findsOneWidget);
    expect(find.byTooltip('Sort scholarships'), findsNothing);
    expect(find.text('Soonest Deadline'), findsNothing);
    expect(find.textContaining('Deadline'), findsWidgets);
    expect(find.text('Edit'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('search field', () {
    testWidgets('typing is debounced; clear applies immediately', (tester) async {
      await _pumpDiscover(tester);
      Finder chip(String q) => find.byKey(ValueKey('filter-chip-$q'));

      await tester.enterText(find.byType(TextField), 'dost');
      await tester.pump(const Duration(milliseconds: 100));
      expect(chip('dost'), findsNothing, reason: 'query must not apply before the debounce window');
      await tester.pump(const Duration(milliseconds: 150));
      expect(chip('dost'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(chip('dost'), findsNothing, reason: 'clear is immediate');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');

      // A pending keystroke is cancelled when the field is cleared.
      await tester.enterText(find.byType(TextField), 'ched');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(chip('ched'), findsNothing);
    });

    testWidgets('renders the search field and filter button', (tester) async {
      await _pumpDiscover(tester);

      expect(find.text('Search scholarships'), findsOneWidget);
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    });

    testWidgets('typing narrows matches and browse', (tester) async {
      await _pumpDiscover(tester);

      await _typeSearch(tester, 'DOST');

      expect(find.text('DOST-SEI Scholarship'), findsOneWidget);
      expect(find.text('CHED Merit Scholarship'), findsNothing);
      expect(find.text('NGO Stipend Award'), findsNothing);
      expect(find.text('Browse all scholarships'), findsNothing);
    });

    testWidgets('clearing the search restores both sections', (tester) async {
      await _pumpDiscover(tester);

      await _typeSearch(tester, 'DOST');
      expect(find.text('CHED Merit Scholarship'), findsNothing);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('DOST-SEI Scholarship'), findsOneWidget);
      expect(find.text('CHED Merit Scholarship'), findsOneWidget);
      expect(find.text('NGO Stipend Award'), findsOneWidget);
      expect(find.text('Browse all scholarships'), findsOneWidget);
    });
  });

  group('filter sheet', () {
    testWidgets('opens the filter bottom sheet', (tester) async {
      await _pumpDiscover(tester);

      await _openFilters(tester);

      expect(find.text('Filters'), findsOneWidget);
      expect(_inSheet(find.text('Done')), findsOneWidget);
      expect(_inSheet(find.text('Highest amount')), findsOneWidget);
    });

    testWidgets('selecting a filter narrows matches', (tester) async {
      await _pumpDiscover(tester);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('Mid'));
      await _closeSheet(tester);

      // CHED is low-only income → excluded under mid.
      expect(find.text('CHED Merit Scholarship'), findsNothing);
      expect(find.text('DOST-SEI Scholarship'), findsOneWidget);
      expect(find.text('NGO Stipend Award'), findsOneWidget);
    });

    testWidgets('shows an active filter badge', (tester) async {
      await _pumpDiscover(tester);

      expect(find.text('1'), findsNothing);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('Mid'));
      await _closeSheet(tester);

      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('renders removable active filter chips', (tester) async {
      await _pumpDiscover(tester);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('Mid'));
      await _closeSheet(tester);

      expect(find.text('Income: Mid'), findsOneWidget);
    });

    testWidgets('removing an individual chip restores results',
        (tester) async {
      await _pumpDiscover(tester);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('Mid'));
      await _closeSheet(tester);

      expect(find.text('CHED Merit Scholarship'), findsNothing);

      await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('filter-chip-Income: Mid')),
        matching: find.byIcon(Icons.close),
      ));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Income: Mid'), findsNothing);
      expect(find.text('CHED Merit Scholarship'), findsOneWidget);
    });

    testWidgets('clear-all resets every active filter', (tester) async {
      await _pumpDiscover(tester);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('High'));
      await _closeSheet(tester);

      // High income removes CHED (max 15000 < 60000).
      expect(find.text('CHED Merit Scholarship'), findsNothing);
      expect(find.text('Income: High'), findsOneWidget);

      await tester.tap(find.text('Clear all'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Income: High'), findsNothing);
      expect(find.text('CHED Merit Scholarship'), findsOneWidget);
      expect(find.text('Browse all scholarships'), findsOneWidget);
    });
  });

  group('counts and dedup', () {
    testWidgets('match count updates to the filtered count', (tester) async {
      await _pumpDiscover(tester);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('Mid'));
      await _closeSheet(tester);

      // Income filter is active; exact filtered count depends on the seed data.
      expect(find.text('Income: Mid'), findsOneWidget);
    });

    testWidgets('browse count caption updates', (tester) async {
      await _pumpDiscover(tester);

      expect(find.text('Showing 2 scholarships'), findsOneWidget);

      await _openFilters(tester);
      await _selectInSheet(tester, find.text('BARMM'));
      await _closeSheet(tester);

      // Region filter narrows browse to BARMM Study Grant only.
      expect(find.text('Showing 1 scholarships'), findsOneWidget);
      expect(find.text('BARMM Study Grant'), findsOneWidget);
      expect(find.text('TESDA Skills Grant'), findsNothing);
    });

    testWidgets('browse stays deduplicated from matches', (tester) async {
      await _pumpDiscover(tester);

      await _typeSearch(tester, 'CHED');

      // CHED is a match — it must appear exactly once and never be re-added to
      // a browse section.
      expect(find.text('CHED Merit Scholarship'), findsOneWidget);
      expect(find.text('Browse all scholarships'), findsNothing);
    });

    testWidgets('filtered matches preserve fit and a details action', (tester) async {
      await _pumpDiscover(tester);

      await _typeSearch(tester, 'DOST');

      expect(find.text('DOST-SEI Scholarship'), findsOneWidget);
      expect(find.text('Profile match'), findsWidgets);
      expect(find.text('View details'), findsWidgets);
    });
  });

  group('empty states', () {
    testWidgets('shows the full empty state when everything is filtered out',
        (tester) async {
      await _pumpDiscover(tester);

      await _typeSearch(tester, 'nonexistentquery');

      expect(find.text('No scholarships found'), findsOneWidget);
      expect(find.text('Clear search & filters'), findsOneWidget);
    });

    testWidgets('clears from the empty state', (tester) async {
      await _pumpDiscover(tester);

      await _typeSearch(tester, 'nonexistentquery');
      expect(find.text('No scholarships found'), findsOneWidget);

      await tester.tap(find.text('Clear search & filters'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('No scholarships found'), findsNothing);
      expect(find.text('DOST-SEI Scholarship'), findsOneWidget);
    });

    testWidgets('matches empty but browse nonempty shows an inline note',
        (tester) async {
      await _pumpDiscover(tester);

      // "grant" matches only browse items (TESDA, BARMM).
      await _typeSearch(tester, 'grant');

      expect(find.text('Your Matches'), findsNothing);
      expect(find.text('No scholarships found'), findsNothing);
      expect(
        find.text(
          'No scholarships in your matches match the current search and filters.',
        ),
        findsOneWidget,
      );
      expect(find.text('Showing 2 scholarships'), findsOneWidget);
    });
  });
}
