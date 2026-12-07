// Suggested Scholars: reverse-matching service, repository (with fakes) and
// Riverpod providers (0053).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/models/portfolio.dart';
import 'package:scholaris/features/profile/models/portfolio_validator.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/services/matching_engine.dart';
import 'package:scholaris/features/suggested_scholars/models/scholarship_invitation.dart';
import 'package:scholaris/features/suggested_scholars/models/suggested_scholar.dart';
import 'package:scholaris/features/suggested_scholars/providers/suggested_scholars_providers.dart';
import 'package:scholaris/features/suggested_scholars/repositories/suggested_scholars_repository.dart';
import 'package:scholaris/features/suggested_scholars/services/suggested_scholars_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _now = DateTime(2026, 12, 7, 15);

Scholarship _scholarship({
  String id = 's1',
  double minGpa = 0,
  List<int>? years,
  List<String>? courses,
  String? region,
  double? maxIncome,
  bool forPwd = false,
  bool isActive = true,
  DateTime? deadline,
}) => Scholarship(
  id: id,
  title: 'Grant',
  minGpa: minGpa,
  requiredYearLevels: years,
  requiredCourses: courses,
  locationRestriction: region,
  maxMonthlyIncome: maxIncome,
  forPwd: forPwd,
  isActive: isActive,
  deadline: deadline ?? DateTime(2027, 1, 31),
);

SuggestedScholar _scholar(
  String id, {
  String course = 'BS Computer Science',
  int year = 2,
  double gpa = 1.75,
  String? scale = 'five_point',
  String region = 'Region VIII',
}) => SuggestedScholar(
  id: id,
  fullName: 'Scholar $id',
  course: course,
  yearLevel: year,
  gpa: gpa,
  gpaScale: scale,
  region: region,
);

Map<String, dynamic> _invitationRow(
  String id, {
  String scholarshipId = 's1',
  String studentId = 'stu',
  String status = 'pending',
}) => {
  'id': id,
  'scholarship_id': scholarshipId,
  'student_id': studentId,
  'invited_by': 'prov',
  'message': null,
  'status': status,
  'created_at': '2026-12-07T01:00:00Z',
  'responded_at': status == 'pending' ? null : '2026-12-07T02:00:00Z',
};

class FakeSuggestedScholarsDataSource implements SuggestedScholarsDataSource {
  List<Map<String, dynamic>> suggestions = [];
  List<Map<String, dynamic>> invitations = [];
  Object? throwOnCall;
  final calls = <String>[];
  Map<String, Object?>? lastInvite;

  void _maybeThrow() {
    if (throwOnCall != null) throw throwOnCall!;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSuggestedScholars(String scholarshipId) async {
    calls.add('suggest:$scholarshipId');
    _maybeThrow();
    return suggestions;
  }

  @override
  Future<Map<String, dynamic>> inviteScholar({
    required String scholarshipId,
    required String studentId,
    String? message,
  }) async {
    calls.add('invite');
    lastInvite = {'scholarship': scholarshipId, 'student': studentId, 'message': message};
    _maybeThrow();
    return {..._invitationRow('inv-new', scholarshipId: scholarshipId, studentId: studentId), 'message': message};
  }

  @override
  Future<Map<String, dynamic>> respondToInvitation({
    required String invitationId,
    required String status,
  }) async {
    calls.add('respond:$status');
    _maybeThrow();
    return _invitationRow(invitationId, status: status);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForStudent(String studentId) async {
    calls.add('mine:$studentId');
    return invitations;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForScholarship(String scholarshipId) async {
    calls.add('sent:$scholarshipId');
    return invitations;
  }
}

class RecordingProfileDataSource extends ProfileDataSource {
  final updates = <Map<String, dynamic>>[];
  Object? throwOnUpdate;

  @override
  Future<Map<String, dynamic>?> fetchProfile(String userId) async => null;
  @override
  Future<Map<String, dynamic>?> fetchApplicantProfile(String userId) async => null;
  @override
  Future<List<Map<String, dynamic>>> fetchAllProfiles() async => const [];
  @override
  Future<void> upsertProfile(String userId, Map<String, dynamic> row) async {}
  @override
  Future<void> updateProfile(String userId, Map<String, dynamic> row) async {
    if (throwOnUpdate != null) throw throwOnUpdate!;
    updates.add({'__id': userId, ...row});
  }
}

void main() {
  const service = SuggestedScholarsService();

  group('SuggestedScholarsService.match', () {
    test('filters by scoutable criteria using the shared MatchingEngine', () {
      final s = _scholarship(minGpa: 1.75, years: [2, 3], courses: ['BS Computer Science'], region: 'Region VIII');
      final result = service.match(s, [
        _scholar('ok'),
        _scholar('low-gpa', gpa: 2.5), // 1.0–5.0 cutoff: 2.5 is worse than 1.75
        _scholar('wrong-year', year: 4),
        _scholar('wrong-course', course: 'BS Nursing'),
        _scholar('wrong-region', region: 'NCR'),
      ], now: _now);
      expect(result.map((m) => m.scholar.id), ['ok']);
      expect(result.single.matchedCriteria, [
        EligibilityCriterion.gpa,
        EligibilityCriterion.yearLevel,
        EligibilityCriterion.course,
        EligibilityCriterion.region,
      ]);
      expect(result.single.toConfirmOnApplication, isEmpty);
    });

    test('never evaluates income/PWD; reports them as confirm-on-application', () {
      final s = _scholarship(maxIncome: 20000, forPwd: true);
      final result = service.match(s, [_scholar('a')], now: _now);
      expect(result.single.scholar.id, 'a');
      expect(result.single.matchedCriteria, isEmpty);
      expect(result.single.toConfirmOnApplication, [
        EligibilityCriterion.income,
        EligibilityCriterion.pwd,
      ]);
    });

    test('closed or inactive scholarships produce no suggestions', () {
      expect(service.match(_scholarship(isActive: false), [_scholar('a')], now: _now), isEmpty);
      expect(service.match(_scholarship(deadline: DateTime(2026, 12, 6)), [_scholar('a')], now: _now), isEmpty);
      // Deadline today still accepts applications, like the database.
      expect(service.match(_scholarship(deadline: DateTime(2026, 12, 7)), [_scholar('a')], now: _now), hasLength(1));
    });

    test('keeps server order and drops duplicate ids', () {
      final result = service.match(_scholarship(), [_scholar('b'), _scholar('a'), _scholar('b')], now: _now);
      expect(result.map((m) => m.scholar.id), ['b', 'a']);
    });

    test('matching profile carries no sensitive attributes', () {
      final p = _scholar('a').toMatchingProfile();
      expect(p.monthlyFamilyIncome, isNull);
      expect(p.hasDisability, isFalse);
      expect(p.isIndigenous, isFalse);
      expect(p.birthDate, isNull);
      expect(p.email, isNull);
      expect(p.gender, isNull);
    });
  });

  group('SuggestedScholar JSON', () {
    test('decodes an RPC row including numeric strings and showcase', () {
      final s = SuggestedScholar.fromJson({
        'id': 'a',
        'full_name': 'Ana',
        'school': 'EVSU',
        'course': 'BS Biology',
        'year_level': 3,
        'gpa': '1.50',
        'gpa_scale': 'five_point',
        'region': 'Region VIII',
        'bio': 'Marine biology',
        'portfolio_links': [
          {'label': 'GitHub', 'url': 'https://github.com/ana'},
        ],
        'showcase_items': [
          {'type': 'achievement', 'title': 'Science fair'},
        ],
      });
      expect(s.gpa, 1.5);
      expect(s.portfolioLinks.single.label, 'GitHub');
      expect(SuggestedScholar.fromJson(s.toJson()), s);
    });
  });

  group('SuggestedScholarsRepository', () {
    late FakeSuggestedScholarsDataSource source;
    late SuggestedScholarsRepository repo;
    String? user = 'prov';
    setUp(() {
      user = 'prov';
      source = FakeSuggestedScholarsDataSource();
      repo = SuggestedScholarsRepository(dataSource: source, currentUserId: () => user);
    });

    test('invite trims the message and sends blank as null', () async {
      await repo.invite(scholarshipId: 's1', studentId: 'stu', message: '  Hello  ');
      expect(source.lastInvite!['message'], 'Hello');
      final inv = await repo.invite(scholarshipId: 's1', studentId: 'stu', message: '   ');
      expect(source.lastInvite!['message'], isNull);
      expect(inv.status, InvitationStatus.pending);
      expect(inv.isPending, isTrue);
    });

    test('over-long message is rejected before any server call', () async {
      await expectLater(
        repo.invite(scholarshipId: 's1', studentId: 'stu', message: 'x' * (kMaxInvitationMessageLength + 1)),
        throwsA(isA<InvitationException>()),
      );
      expect(source.calls, isEmpty);
    });

    test('server refusals surface as InvitationException with the server message', () async {
      source.throwOnCall = const PostgrestException(message: 'This student was already invited to this scholarship.', code: '23505');
      await expectLater(
        repo.invite(scholarshipId: 's1', studentId: 'stu'),
        throwsA(isA<InvitationException>().having((e) => e.message, 'message', contains('already invited'))),
      );
      await expectLater(repo.fetchSuggestedScholars('s1'), throwsA(isA<InvitationException>()));
    });

    test('signed-out calls are refused locally', () async {
      user = null;
      await expectLater(repo.invite(scholarshipId: 's1', studentId: 'stu'), throwsA(isA<InvitationException>()));
      expect(await repo.fetchMyInvitations(), isEmpty);
      expect(source.calls, isEmpty);
    });

    test('fetchMyInvitations is bound to the session user and filters foreign rows', () async {
      user = 'stu';
      source.invitations = [_invitationRow('i1'), _invitationRow('i2', studentId: 'someone-else')];
      final mine = await repo.fetchMyInvitations();
      expect(source.calls, ['mine:stu']);
      expect(mine.map((i) => i.id), ['i1']);
    });

    test('respond rejects pending and confirms the server result', () async {
      user = 'stu';
      await expectLater(
        repo.respond(invitationId: 'i1', status: InvitationStatus.pending),
        throwsA(isA<InvitationException>()),
      );
      final updated = await repo.respond(invitationId: 'i1', status: InvitationStatus.declined);
      expect(updated.status, InvitationStatus.declined);
      expect(updated.respondedAt, isNotNull);
      expect(source.calls, ['respond:declined']);
    });
  });

  group('ScholarshipInvitation JSON', () {
    test('round-trip and unknown status', () {
      final inv = ScholarshipInvitation.fromJson(_invitationRow('i1', status: 'accepted'));
      expect(ScholarshipInvitation.fromJson(inv.toJson()), inv);
      expect(() => ScholarshipInvitation.fromJson(_invitationRow('i1', status: 'spam')), throwsFormatException);
    });
  });

  group('ProfileRepository showcase writes', () {
    late RecordingProfileDataSource source;
    late ProfileRepository repo;
    setUp(() {
      source = RecordingProfileDataSource();
      repo = ProfileRepository(dataSource: source, currentUserId: () => 'stu');
    });

    test('saveShowcase writes only the three showcase columns, normalized', () async {
      await repo.saveShowcase(
        bio: '  Future engineer  ',
        links: const [PortfolioLink(label: ' GitHub ', url: 'HTTPS://github.com/stu')],
        items: const [ShowcaseItem(type: ShowcaseItemType.project, title: ' App ', subtitle: ' ')],
      );
      expect(source.updates.single, {
        '__id': 'stu',
        'bio': 'Future engineer',
        'portfolio_links': [
          {'label': 'GitHub', 'url': 'https://github.com/stu'},
        ],
        'showcase_items': [
          {'type': 'project', 'title': 'App'},
        ],
      });
    });

    test('invalid showcase is rejected without a write', () async {
      await expectLater(
        repo.saveShowcase(links: const [PortfolioLink(label: 'x', url: 'http://insecure.ph')]),
        throwsA(isA<ShowcaseValidationException>().having((e) => e.errors.links.single.url, 'url error', isNotNull)),
      );
      expect(source.updates, isEmpty);
    });

    test('signed-out showcase save is refused', () async {
      final signedOut = ProfileRepository(dataSource: source, currentUserId: () => null);
      await expectLater(signedOut.saveShowcase(bio: 'x'), throwsA(isA<ProfileNotAuthenticatedException>()));
      await expectLater(signedOut.setDiscoverableBySponsors(true), throwsA(isA<ProfileNotAuthenticatedException>()));
    });

    test('setDiscoverableBySponsors writes only the flag and maps the adult-only refusal', () async {
      await repo.setDiscoverableBySponsors(false);
      expect(source.updates.single, {'__id': 'stu', 'discoverable_by_sponsors': false});
      source.throwOnUpdate = const PostgrestException(
        message: 'Only students aged 18 or older can be discoverable by sponsors.',
        code: '42501',
        hint: 'discoverability_requires_adult_student',
      );
      await expectLater(repo.setDiscoverableBySponsors(true), throwsA(isA<SponsorDiscoverabilityException>()));
      source.throwOnUpdate = const PostgrestException(message: 'other', code: '500');
      await expectLater(repo.setDiscoverableBySponsors(true), throwsA(isA<PostgrestException>()));
    });

    test('validator agrees with the repository on the same input', () {
      const v = PortfolioValidator();
      expect(v.validate(bio: 'x' * 281).isValid, isFalse);
    });
  });

  group('Providers', () {
    ProviderContainer container(FakeSuggestedScholarsDataSource source, String? user) {
      final c = ProviderContainer(overrides: [
        currentUserIdProvider.overrideWithValue(user),
        suggestedScholarsRepositoryProvider.overrideWithValue(
          SuggestedScholarsRepository(dataSource: source, currentUserId: () => user),
        ),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('suggestedScholarsProvider fetches and matches', () async {
      final source = FakeSuggestedScholarsDataSource()
        ..suggestions = [_scholar('a').toJson(), _scholar('b', course: 'BS Nursing').toJson()];
      final c = container(source, 'prov');
      final s = _scholarship(courses: ['BS Computer Science'], deadline: DateTime.now().add(const Duration(days: 30)));
      final result = await c.read(suggestedScholarsProvider(s).future);
      expect(result.map((m) => m.scholar.id), ['a']);
      expect(source.calls, ['suggest:s1']);
    });

    test('closed scholarship or signed out: no server call', () async {
      final source = FakeSuggestedScholarsDataSource()..suggestions = [_scholar('a').toJson()];
      final c = container(source, 'prov');
      final closed = _scholarship(deadline: DateTime.now().subtract(const Duration(days: 2)));
      expect(await c.read(suggestedScholarsProvider(closed).future), isEmpty);
      final signedOut = container(source, null);
      expect(await signedOut.read(suggestedScholarsProvider(_scholarship(deadline: DateTime.now().add(const Duration(days: 3)))).future), isEmpty);
      expect(source.calls, isEmpty);
    });

    test('studentInvitationsProvider and pendingInvitationCountProvider', () async {
      final source = FakeSuggestedScholarsDataSource()
        ..invitations = [_invitationRow('i1'), _invitationRow('i2', status: 'declined'), _invitationRow('i3')];
      final c = container(source, 'stu');
      final sub = c.listen(pendingInvitationCountProvider, (_, _) {});
      final list = await c.read(studentInvitationsProvider.future);
      expect(list, hasLength(3));
      expect(c.read(pendingInvitationCountProvider), 2);
      sub.close();
    });

    test('scholarshipInvitationsProvider lists sent invitations for that scholarship only', () async {
      final source = FakeSuggestedScholarsDataSource()
        ..invitations = [_invitationRow('i1'), _invitationRow('i2', scholarshipId: 's2')];
      final c = container(source, 'prov');
      final sent = await c.read(scholarshipInvitationsProvider('s1').future);
      expect(sent.map((i) => i.id), ['i1']);
    });
  });
}
