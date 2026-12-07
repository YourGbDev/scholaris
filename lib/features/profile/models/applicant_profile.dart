import 'package:freezed_annotation/freezed_annotation.dart';
import 'portfolio.dart';
import 'student_profile.dart'; // To access incomeBracketName

part 'applicant_profile.freezed.dart';
part 'applicant_profile.g.dart';

@freezed
abstract class ApplicantProfile with _$ApplicantProfile {
  const factory ApplicantProfile({
    required String id,
    @JsonKey(name: 'full_name') @Default('') String fullName,
    @JsonKey(name: 'school') String? school,
    @JsonKey(name: 'course') @Default('') String course,
    @JsonKey(name: 'year_level') @Default(1) int yearLevel,
    @JsonKey(name: 'gpa') @Default(0.0) double gpa,
    @JsonKey(name: 'region') @Default('') String region,
    @JsonKey(name: 'province') String? province,
    @JsonKey(name: 'city_municipality') String? cityMunicipality,
    // Barangay of residence from provider_applicant_profiles (0054). Missing
    // column decodes to null.
    @JsonKey(name: 'barangay') String? barangay,
    @JsonKey(name: 'setup_complete') @Default(false) bool setupComplete,
    @JsonKey(name: 'monthly_family_income') double? monthlyFamilyIncome,
    // Optional showcase context from provider_applicant_profiles (0053).
    // Missing columns decode to empty, so older rows and fakes keep working.
    @JsonKey(name: 'bio', fromJson: optionalTextFromJson) String? bio,
    @JsonKey(
      name: 'portfolio_links',
      fromJson: portfolioLinksFromJson,
      toJson: portfolioLinksToJson,
    )
    @Default(<PortfolioLink>[])
    List<PortfolioLink> portfolioLinks,
    @JsonKey(
      name: 'showcase_items',
      fromJson: showcaseItemsFromJson,
      toJson: showcaseItemsToJson,
    )
    @Default(<ShowcaseItem>[])
    List<ShowcaseItem> showcaseItems,
  }) = _ApplicantProfile;

  factory ApplicantProfile.fromJson(Map<String, dynamic> json) =>
      _$ApplicantProfileFromJson(json);

  const ApplicantProfile._();

  /// Income bracket consumed by the matching engine
  String? get incomeBracket => incomeBracketName(monthlyFamilyIncome);

  /// True when the applicant shared any optional showcase context.
  bool get hasShowcase =>
      (bio?.trim().isNotEmpty ?? false) ||
      portfolioLinks.isNotEmpty ||
      showcaseItems.isNotEmpty;
}
