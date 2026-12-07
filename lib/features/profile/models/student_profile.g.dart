// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'student_profile.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_StudentProfile _$StudentProfileFromJson(Map<String, dynamic> json) =>
    _StudentProfile(
      id: json['id'] as String,
      fullName: json['full_name'] as String? ?? '',
      nationality: json['nationality'] as String? ?? 'Filipino',
      birthDate: _dateFromJson(json['birth_date']),
      gender: json['gender'] as String?,
      region: json['region'] as String? ?? '',
      province: json['province'] as String?,
      cityMunicipality: json['city_municipality'] as String?,
      barangay: json['barangay'] as String?,
      gpa: (json['gpa'] as num?)?.toDouble() ?? 0.0,
      gpaScale: json['gpa_scale'] as String?,
      gpaBasis: json['gpa_basis'] as String?,
      guardianName: json['guardian_name'] as String?,
      guardianRelationship: json['guardian_relationship'] as String?,
      guardianMobile: json['guardian_mobile'] as String?,
      guardianConsentAt: json['guardian_consent_at'] == null
          ? null
          : DateTime.parse(json['guardian_consent_at'] as String),
      profileSetupStep: (json['profile_setup_step'] as num?)?.toInt() ?? 1,
      yearLevel: (json['year_level'] as num?)?.toInt() ?? 1,
      course: json['course'] as String? ?? '',
      school: json['school'] as String?,
      monthlyFamilyIncome: (json['monthly_family_income'] as num?)?.toDouble(),
      hasDisability: json['has_disability'] as bool? ?? false,
      isIndigenous: json['is_indigenous'] as bool? ?? false,
      setupComplete: json['setup_complete'] as bool? ?? false,
      role: json['role'] as String? ?? 'student',
      email: json['email'] as String?,
      status: json['status'] as String? ?? 'active',
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] == null
          ? null
          : DateTime.parse(json['updated_at'] as String),
      bio: optionalTextFromJson(json['bio']),
      portfolioLinks: json['portfolio_links'] == null
          ? const <PortfolioLink>[]
          : portfolioLinksFromJson(json['portfolio_links']),
      showcaseItems: json['showcase_items'] == null
          ? const <ShowcaseItem>[]
          : showcaseItemsFromJson(json['showcase_items']),
      discoverableBySponsors: json['discoverable_by_sponsors'] == null
          ? false
          : boolOrFalseFromJson(json['discoverable_by_sponsors']),
    );

Map<String, dynamic> _$StudentProfileToJson(_StudentProfile instance) =>
    <String, dynamic>{
      'id': instance.id,
      'full_name': instance.fullName,
      'nationality': instance.nationality,
      'birth_date': _dateToJson(instance.birthDate),
      'gender': instance.gender,
      'region': instance.region,
      'province': instance.province,
      'city_municipality': instance.cityMunicipality,
      'barangay': instance.barangay,
      'gpa': instance.gpa,
      'gpa_scale': instance.gpaScale,
      'gpa_basis': instance.gpaBasis,
      'guardian_name': instance.guardianName,
      'guardian_relationship': instance.guardianRelationship,
      'guardian_mobile': instance.guardianMobile,
      'guardian_consent_at': instance.guardianConsentAt?.toIso8601String(),
      'profile_setup_step': instance.profileSetupStep,
      'year_level': instance.yearLevel,
      'course': instance.course,
      'school': instance.school,
      'monthly_family_income': instance.monthlyFamilyIncome,
      'has_disability': instance.hasDisability,
      'is_indigenous': instance.isIndigenous,
      'setup_complete': instance.setupComplete,
      'role': instance.role,
      'email': instance.email,
      'status': instance.status,
      'created_at': instance.createdAt?.toIso8601String(),
      'updated_at': instance.updatedAt?.toIso8601String(),
      'bio': instance.bio,
      'portfolio_links': portfolioLinksToJson(instance.portfolioLinks),
      'showcase_items': showcaseItemsToJson(instance.showcaseItems),
      'discoverable_by_sponsors': instance.discoverableBySponsors,
    };
