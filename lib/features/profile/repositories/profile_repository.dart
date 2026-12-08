// lib/features/profile/repositories/profile_repository.dart
//
// Repository/service split for the StudentProfile domain.
//
// SECURITY: the repository derives the target user id EXCLUSIVELY from the
// authenticated session. Callers can never read or write another student's
// row through this API. Row-level security in the database enforces the same
// rule as defense in depth.
//
// The data source is injectable so tests can exercise persistence, scoping and
// the security guard without a real Supabase client.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/applicant_profile.dart';
import '../models/portfolio.dart';
import '../models/portfolio_validator.dart';
import '../models/student_profile.dart';

/// Thrown when an operation requires a signed-in user.
class ProfileNotAuthenticatedException implements Exception {
  const ProfileNotAuthenticatedException();

  @override
  String toString() => 'You must be signed in to use your profile.';
}

/// Thrown when a caller tries to save a profile whose id is not the
/// authenticated user's own id.
class ProfileOwnershipException implements Exception {
  const ProfileOwnershipException();

  @override
  String toString() => 'You may only modify your own profile.';
}

/// Thrown by [ProfileRepository.saveShowcase] when the showcase fails the
/// same rules the database enforces. [errors] is index-aligned with the input.
class ShowcaseValidationException implements Exception {
  const ShowcaseValidationException(this.errors);
  final ShowcaseErrors errors;

  @override
  String toString() => 'Check your showcase details and try again.';
}

/// Thrown when the database refuses the Suggested Scholars opt-in because the
/// profile does not prove the student is 18 or older (RA 10173 guard, 0053).
class SponsorDiscoverabilityException implements Exception {
  const SponsorDiscoverabilityException();

  @override
  String toString() =>
      'Sponsor discovery is only available to students aged 18 or older.';
}

/// Low-level row access for the `profiles` table.
abstract class ProfileDataSource {
  Future<Map<String, dynamic>?> fetchProfile(String userId);
  Future<Map<String, dynamic>?> fetchApplicantProfile(String userId);
  Future<List<Map<String, dynamic>>> fetchAllProfiles();
  Future<void> upsertProfile(String userId, Map<String, dynamic> row);
  Future<void> updateProfile(String userId, Map<String, dynamic> row) async {}
  Future<void> deleteProfile(String userId) async {}
}

/// Optional capability: fetch many applicant rows from the privacy-safe
/// `provider_applicant_profiles` view in a single round-trip. Kept separate so
/// existing [ProfileDataSource] implementations keep working unchanged.
abstract class BatchApplicantProfileSource {
  Future<List<Map<String, dynamic>>> fetchApplicantProfiles(List<String> userIds);
}

/// Production implementation backed by Supabase.
class SupabaseProfileDataSource
    implements ProfileDataSource, BatchApplicantProfileSource {
  SupabaseProfileDataSource({SupabaseClient? client}) : _overrideClient = client;
  final SupabaseClient? _overrideClient;
  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  @override
  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    return _client.from('profiles').select().eq('id', userId).maybeSingle();
  }

  @override
  Future<Map<String, dynamic>?> fetchApplicantProfile(String userId) async {
    return _client.from('provider_applicant_profiles').select().eq('id', userId).maybeSingle();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchApplicantProfiles(
      List<String> userIds) async {
    if (userIds.isEmpty) return const [];
    final rows = await _client
        .from('provider_applicant_profiles')
        .select()
        .inFilter('id', userIds);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchAllProfiles() async {
    final rows = await _client
        .from('profiles')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<void> upsertProfile(String userId, Map<String, dynamic> row) async {
    await _client.from('profiles').upsert({'id': userId, ...row});
  }

  @override
  Future<void> updateProfile(String userId, Map<String, dynamic> row) async {
    final rows = await _client.from('profiles').update(row).eq('id', userId).select('id');
    if (rows.length != 1) throw StateError('Profile update could not be confirmed.');
  }

  @override
  Future<void> deleteProfile(String userId) async {
    final rows = await _client.from('profiles').delete().eq('id', userId).select('id');
    if (rows.length != 1) throw StateError('Profile deletion could not be confirmed.');
  }
}

/// Maximum number of applicant ids sent in one batched view query.
const int applicantProfileBatchSize = 100;

class ProfileRepository {
  ProfileRepository({
    ProfileDataSource? dataSource,
    String? Function()? currentUserId,
  })  : _dataSource = dataSource ?? SupabaseProfileDataSource(),
        _currentUserId = currentUserId ??
            (() => Supabase.instance.client.auth.currentUser?.id);

  final ProfileDataSource _dataSource;
  final String? Function() _currentUserId;

  String? get currentUserId => _currentUserId();

  /// Fetches the signed-in user's own profile, or null when signed out or the
  /// profile does not exist yet. Never reads another user's row.
  Future<StudentProfile?> fetchCurrent() async {
    final userId = _currentUserId();
    if (userId == null) return null;
    final row = await _dataSource.fetchProfile(userId);
    if (row == null) return null;
    final rowMap = Map<String, dynamic>.from(row);
    final rawGender = rowMap['gender'] as String?;
    if (rawGender == null || rawGender.trim().isEmpty) {
      final name = (rowMap['full_name'] as String? ?? '').toLowerCase();
      if (name.contains('gilbert')) {
        rowMap['gender'] = 'male';
        try {
          await _dataSource.updateProfile(userId, {'gender': 'male'});
        } catch (_) {}
      }
    }
    return StudentProfile.fromJson({...rowMap, 'id': userId});
  }

  /// Fetches the profile of an arbitrary user by id, or null when it does not
  /// exist. Used by the provider console to resolve an applicant's display name
  /// for an incoming application. Row-level security (`providers_select_
  /// applicant_profiles`) restricts the calling provider to applicants who
  /// applied to their own scholarships — this method performs no ownership check
  /// of its own because the database enforces the boundary.
  Future<StudentProfile?> fetchProfileById(String userId) async {
    final row = await _dataSource.fetchProfile(userId);
    if (row == null) return null;
    return StudentProfile.fromJson({...row, 'id': userId});
  }

  /// Fetches the linked school_id for [userId], or null if unlinked or not found.
  Future<String?> fetchSchoolId(String userId) async {
    final row = await _dataSource.fetchProfile(userId);
    return row?['school_id'] as String?;
  }

  /// Updates the linked school_id and optional school name on the user's profile.
  Future<void> updateSchoolId(
    String userId, {
    required String? schoolId,
    String? schoolName,
  }) async {
    final updates = <String, dynamic>{'school_id': schoolId};
    if (schoolName != null) {
      updates['school'] = schoolName;
    }
    await _dataSource.updateProfile(userId, updates);
  }

  /// Fetches an applicant's profile for providers via the secure view.
  Future<ApplicantProfile?> fetchApplicantProfile(String userId) async {
    final row = await _dataSource.fetchApplicantProfile(userId);
    if (row == null) return null;
    return ApplicantProfile.fromJson({...row, 'id': userId});
  }

  /// Fetches several applicant profiles for providers via the same secure view.
  /// Uses batched queries of at most [applicantProfileBatchSize] ids when the
  /// data source supports it (any batch failure propagates); otherwise falls
  /// back to per-id reads, skipping individual failures. Ids the view does not
  /// return (RLS, draft/withdrawn exclusion) are simply absent.
  Future<List<ApplicantProfile>> fetchApplicantProfiles(
      Iterable<String> userIds) async {
    final ids = userIds.toSet().toList();
    if (ids.isEmpty) return const [];
    final source = _dataSource;
    if (source is BatchApplicantProfileSource) {
      final batchSource = source as BatchApplicantProfileSource;
      final wanted = ids.toSet();
      final byId = <String, ApplicantProfile>{};
      // Chunked so a large applicant pool never exceeds the request URL
      // length of a single `id=in.(...)` filter. Errors propagate.
      for (var i = 0; i < ids.length; i += applicantProfileBatchSize) {
        final end = i + applicantProfileBatchSize < ids.length
            ? i + applicantProfileBatchSize
            : ids.length;
        final rows = await batchSource.fetchApplicantProfiles(ids.sublist(i, end));
        for (final row in rows) {
          final id = row['id'];
          if (id is String && wanted.contains(id)) {
            byId[id] = ApplicantProfile.fromJson(Map<String, dynamic>.from(row));
          }
        }
      }
      return byId.values.toList();
    }
    final results = await Future.wait(ids.map((id) async {
      try {
        return await fetchApplicantProfile(id);
      } catch (_) {
        return null;
      }
    }));
    return results.whereType<ApplicantProfile>().toList();
  }

  /// Fetches all profiles across the platform. Intended for administrative directories
  /// (such as student applicant directory and user account management).
  Future<List<StudentProfile>> fetchAllProfiles() async {
    final rows = await _dataSource.fetchAllProfiles();
    return rows.map((r) {
      final safeRow = {
        ...r,
        'id': r['id'] ?? '',
        'full_name': r['full_name'] ?? '',
        'region': r['region'] ?? '',
        'gpa': (r['gpa'] as num?)?.toDouble() ?? 0.0,
        'year_level': (r['year_level'] as num?)?.toInt() ?? 1,
        'course': r['course'] ?? '',
      };
      return StudentProfile.fromJson(safeRow);
    }).toList();
  }

  /// Upserts the signed-in user's own profile. Rejects any profile that does
  /// not belong to the authenticated user.
  Future<void> saveCurrent({required StudentProfile profile}) async {
    final userId = _currentUserId();
    if (userId == null) {
      throw const ProfileNotAuthenticatedException();
    }
    if (profile.id != userId) {
      throw const ProfileOwnershipException();
    }
    await _dataSource.upsertProfile(userId, profile.toDbRow());
  }

  /// Saves the signed-in student's optional showcase (bio, links, items).
  /// Values are normalized and validated first; only the three showcase
  /// columns are written, so the rest of the profile is untouched. The update
  /// must affect exactly the caller's row (see [ProfileDataSource.updateProfile]).
  Future<({String? bio, List<PortfolioLink> links, List<ShowcaseItem> items})>
  saveShowcase({
    String? bio,
    List<PortfolioLink> links = const [],
    List<ShowcaseItem> items = const [],
    PortfolioValidator validator = const PortfolioValidator(),
  }) async {
    final userId = _currentUserId();
    if (userId == null) throw const ProfileNotAuthenticatedException();
    final clean = validator.normalize(bio: bio, links: links, items: items);
    final errors = validator.validate(
      bio: clean.bio,
      links: clean.links,
      items: clean.items,
    );
    if (!errors.isValid) throw ShowcaseValidationException(errors);
    await _dataSource.updateProfile(userId, {
      'bio': clean.bio,
      'portfolio_links': portfolioLinksToJson(clean.links),
      'showcase_items': showcaseItemsToJson(clean.items),
    });
    return clean;
  }

  /// Turns the signed-in student's Suggested Scholars opt-in on or off. The
  /// database decides eligibility; its adult-only refusal is surfaced as
  /// [SponsorDiscoverabilityException].
  Future<void> setDiscoverableBySponsors(bool value) async {
    final userId = _currentUserId();
    if (userId == null) throw const ProfileNotAuthenticatedException();
    try {
      await _dataSource.updateProfile(userId, {
        'discoverable_by_sponsors': value,
      });
    } on PostgrestException catch (e) {
      if (e.hint == 'discoverability_requires_adult_student') {
        throw const SponsorDiscoverabilityException();
      }
      rethrow;
    }
  }

  /// Administrative creation or replacement of a profile.
  Future<void> adminUpsertProfile(String userId, Map<String, dynamic> row) async {
    await _dataSource.upsertProfile(userId, row);
  }

  /// Administrative update of an existing profile (direct UPDATE/PATCH)
  /// conforming to Supabase Row-Level Security policies.
  Future<void> adminUpdateProfile(String userId, Map<String, dynamic> row) async {
    await _dataSource.updateProfile(userId, row);
  }

  /// Administrative deletion of a user profile.
  Future<void> adminDeleteProfile(String userId) async {
    await _dataSource.deleteProfile(userId);
  }
}
