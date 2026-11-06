// lib/admin/screens/applications/application_record.dart
//
// Domain model and data providers for the super-admin Applications screen.
// Strictly real data from public.applications, public.profiles and
// public.scholarships; missing values stay null (rendered as "Not recorded").

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// =============================================================================
// 1. Domain Model: ApplicationRecord
// =============================================================================

class ApplicationRecord {
  const ApplicationRecord({
    required this.id,
    required this.userId,
    required this.scholarshipId,
    required this.status,
    required this.notes,
    required this.appliedAt,
    required this.updatedAt,
    this.applicantName,
    this.school,
    this.course,
    this.yearLevel,
    this.gpa,
    this.region,
    this.cityMunicipality,
    this.email,
    this.scholarshipTitle,
    this.scholarshipAmount,
    this.scholarshipProvider,
    this.scholarshipCreatedBy,
  });

  final String id;
  final String userId;
  final String scholarshipId;
  final String status;
  final String? notes;
  final DateTime? appliedAt;
  final DateTime updatedAt;

  // Joined from public.profiles
  final String? applicantName;
  final String? school;
  final String? course;
  final int? yearLevel;
  final double? gpa;
  final String? region;
  final String? cityMunicipality;
  final String? email;

  // Joined from public.scholarships
  final String? scholarshipTitle;
  final double? scholarshipAmount;
  final String? scholarshipProvider;
  final String? scholarshipCreatedBy;

  factory ApplicationRecord.fromMap(
    Map<String, dynamic> row, {
    Map<String, dynamic>? profile,
  }) {
    // 1. Check if scholarship was embedded in query
    final scholarshipMap = row['scholarships'] as Map<String, dynamic>?;

    // 2. Parse applied_at and updated_at
    final appliedAtStr = row['applied_at'] as String?;
    final appliedAt = appliedAtStr != null && appliedAtStr.isNotEmpty
        ? DateTime.tryParse(appliedAtStr)
        : null;

    final updatedAtStr = row['updated_at'] as String?;
    final updatedAt = updatedAtStr != null && updatedAtStr.isNotEmpty
        ? DateTime.parse(updatedAtStr)
        : DateTime.now();

    // 3. Extract profile details: strictly from public.profiles, null if missing
    final applicantName = (profile?['full_name'] as String?)?.trim();
    final school = (profile?['school'] as String?)?.trim();
    final course = (profile?['course'] as String?)?.trim();
    final yearLevel = profile?['year_level'] as int?;
    final gpa = (profile?['gpa'] as num?)?.toDouble();
    final region = (profile?['region'] as String?)?.trim();
    final cityMunicipality = (profile?['city_municipality'] as String?)?.trim();
    final email = (profile?['email'] as String?)?.trim();

    final title = scholarshipMap?['title'] as String?;
    final amount = (scholarshipMap?['amount'] as num?)?.toDouble();

    return ApplicationRecord(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      scholarshipId: row['scholarship_id'] as String,
      status: row['status'] as String? ?? 'draft',
      notes: row['notes'] as String?,
      appliedAt: appliedAt,
      updatedAt: updatedAt,
      applicantName: (applicantName != null && applicantName.isNotEmpty)
          ? applicantName
          : null,
      school: (school != null && school.isNotEmpty) ? school : null,
      course: (course != null && course.isNotEmpty) ? course : null,
      yearLevel: yearLevel,
      gpa: gpa,
      region: (region != null && region.isNotEmpty) ? region : null,
      cityMunicipality:
          (cityMunicipality != null && cityMunicipality.isNotEmpty)
          ? cityMunicipality
          : null,
      email: (email != null && email.isNotEmpty) ? email : null,
      scholarshipTitle: title,
      scholarshipAmount: amount,
      scholarshipProvider: _nonEmpty(scholarshipMap?['provider']),
      scholarshipCreatedBy: _nonEmpty(scholarshipMap?['created_by']),
    );
  }
}

// =============================================================================
// 2. Data Fetching State Providers
// =============================================================================

final adminApplicationsProvider = FutureProvider<List<ApplicationRecord>>((
  ref,
) async {
  final supabase = Supabase.instance.client;

  // Step 1: Fetch applications with scholarships join
  final appsResponse = await supabase
      .from('applications')
      .select('''
        id,
        user_id,
        scholarship_id,
        status,
        notes,
        applied_at,
        updated_at,
        scholarships!scholarship_id (
          title,
          amount,
          provider,
          created_by
        )
      ''')
      .order('updated_at', ascending: false);

  final appsList = List<Map<String, dynamic>>.from(appsResponse);

  // Step 2: Collect all unique user_ids from result, then fetch their profiles
  final userIds = appsList.map((a) => a['user_id'] as String).toSet().toList();
  final profilesResponse = await supabase
      .from('profiles')
      .select(
        'id, full_name, school, course, year_level, gpa, region, city_municipality, email',
      )
      .inFilter('id', userIds);

  // Build a lookup map
  final profileMap = <String, Map<String, dynamic>>{
    for (final p in profilesResponse) p['id'] as String: p,
  };

  // Step 3: When building ApplicationRecord, look up profile from profileMap
  return appsList
      .map(
        (app) => ApplicationRecord.fromMap(
          app,
          profile: profileMap[app['user_id'] as String],
        ),
      )
      .toList();
});

final adminApplicationSearchQueryProvider = StateProvider.autoDispose<String>(
  (ref) => '',
);

final adminApplicationStatusFilterProvider = StateProvider.autoDispose<String>(
  (ref) => 'all',
);

String? _nonEmpty(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

/// Shown wherever a value was never recorded (no invented fallbacks).
const kApplicationNotRecorded = 'Not recorded';
