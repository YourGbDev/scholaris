// lib/features/suggested_scholars/models/suggested_scholar.dart
//
// One row of public.suggested_scholars_for_scholarship (migration 0053):
// an opted-in adult student who has not applied to, and was never invited
// to, the scholarship. Only academic and showcase columns exist here by
// design; income, birth date, contact details, gender, disability,
// indigenous status and guardian details are never returned by the RPC.

import 'package:flutter/foundation.dart';

import '../../profile/models/portfolio.dart';
import '../../profile/models/student_profile.dart';

/// PostgREST may encode `numeric` as a JSON number or a string.
num? _toNum(Object? value) =>
    value is num ? value : (value is String ? num.tryParse(value) : null);

@immutable
class SuggestedScholar {
  const SuggestedScholar({
    required this.id,
    this.fullName = '',
    this.school,
    this.course = '',
    this.yearLevel = 1,
    this.gpa = 0,
    this.gpaScale,
    this.region = '',
    this.bio,
    this.portfolioLinks = const [],
    this.showcaseItems = const [],
  });

  final String id;
  final String fullName;
  final String? school;
  final String course;
  final int yearLevel;
  final double gpa;

  /// Stored grading-scale code: `four_point`, `five_point` or `percentage`.
  final String? gpaScale;
  final String region;
  final String? bio;
  final List<PortfolioLink> portfolioLinks;
  final List<ShowcaseItem> showcaseItems;

  factory SuggestedScholar.fromJson(Map<String, dynamic> json) =>
      SuggestedScholar(
        id: json['id'] as String,
        fullName: json['full_name'] as String? ?? '',
        school: json['school'] as String?,
        course: json['course'] as String? ?? '',
        yearLevel: _toNum(json['year_level'])?.toInt() ?? 1,
        gpa: _toNum(json['gpa'])?.toDouble() ?? 0,
        gpaScale: json['gpa_scale'] as String?,
        region: json['region'] as String? ?? '',
        bio: optionalTextFromJson(json['bio']),
        portfolioLinks: portfolioLinksFromJson(json['portfolio_links']),
        showcaseItems: showcaseItemsFromJson(json['showcase_items']),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': fullName,
    'school': school,
    'course': course,
    'year_level': yearLevel,
    'gpa': gpa,
    'gpa_scale': gpaScale,
    'region': region,
    'bio': bio,
    'portfolio_links': portfolioLinksToJson(portfolioLinks),
    'showcase_items': showcaseItemsToJson(showcaseItems),
  };

  /// A matching-only [StudentProfile] carrying just the academic fields the
  /// sponsor may see. Income stays null and PWD/indigenous stay false, so
  /// the engine can never infer sensitive attributes; callers must treat
  /// those criteria as "confirmed by the student when applying".
  StudentProfile toMatchingProfile() => StudentProfile(
    id: id,
    fullName: fullName,
    school: school,
    course: course,
    yearLevel: yearLevel,
    gpa: gpa,
    gpaScale: gpaScale,
    region: region,
  );

  @override
  bool operator ==(Object other) =>
      other is SuggestedScholar &&
      other.id == id &&
      other.fullName == fullName &&
      other.school == school &&
      other.course == course &&
      other.yearLevel == yearLevel &&
      other.gpa == gpa &&
      other.gpaScale == gpaScale &&
      other.region == region &&
      other.bio == bio &&
      listEquals(other.portfolioLinks, portfolioLinks) &&
      listEquals(other.showcaseItems, showcaseItems);

  @override
  int get hashCode => Object.hash(
    id,
    fullName,
    school,
    course,
    yearLevel,
    gpa,
    gpaScale,
    region,
    bio,
    Object.hashAll(portfolioLinks),
    Object.hashAll(showcaseItems),
  );

  @override
  String toString() => 'SuggestedScholar($id, $fullName)';
}
