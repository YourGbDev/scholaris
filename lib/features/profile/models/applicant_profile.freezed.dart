// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'applicant_profile.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ApplicantProfile {

 String get id;@JsonKey(name: 'full_name') String get fullName;@JsonKey(name: 'school') String? get school;@JsonKey(name: 'course') String get course;@JsonKey(name: 'year_level') int get yearLevel;@JsonKey(name: 'gpa') double get gpa;@JsonKey(name: 'region') String get region;@JsonKey(name: 'province') String? get province;@JsonKey(name: 'city_municipality') String? get cityMunicipality;@JsonKey(name: 'barangay') String? get barangay;@JsonKey(name: 'setup_complete') bool get setupComplete;@JsonKey(name: 'monthly_family_income') double? get monthlyFamilyIncome;@JsonKey(name: 'bio', fromJson: optionalTextFromJson) String? get bio;@JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson) List<PortfolioLink> get portfolioLinks;@JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson) List<ShowcaseItem> get showcaseItems;
/// Create a copy of ApplicantProfile
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ApplicantProfileCopyWith<ApplicantProfile> get copyWith => _$ApplicantProfileCopyWithImpl<ApplicantProfile>(this as ApplicantProfile, _$identity);

  /// Serializes this ApplicantProfile to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ApplicantProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.fullName, fullName) || other.fullName == fullName)&&(identical(other.school, school) || other.school == school)&&(identical(other.course, course) || other.course == course)&&(identical(other.yearLevel, yearLevel) || other.yearLevel == yearLevel)&&(identical(other.gpa, gpa) || other.gpa == gpa)&&(identical(other.region, region) || other.region == region)&&(identical(other.province, province) || other.province == province)&&(identical(other.cityMunicipality, cityMunicipality) || other.cityMunicipality == cityMunicipality)&&(identical(other.barangay, barangay) || other.barangay == barangay)&&(identical(other.setupComplete, setupComplete) || other.setupComplete == setupComplete)&&(identical(other.monthlyFamilyIncome, monthlyFamilyIncome) || other.monthlyFamilyIncome == monthlyFamilyIncome)&&(identical(other.bio, bio) || other.bio == bio)&&const DeepCollectionEquality().equals(other.portfolioLinks, portfolioLinks)&&const DeepCollectionEquality().equals(other.showcaseItems, showcaseItems));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,fullName,school,course,yearLevel,gpa,region,province,cityMunicipality,barangay,setupComplete,monthlyFamilyIncome,bio,const DeepCollectionEquality().hash(portfolioLinks),const DeepCollectionEquality().hash(showcaseItems));

@override
String toString() {
  return 'ApplicantProfile(id: $id, fullName: $fullName, school: $school, course: $course, yearLevel: $yearLevel, gpa: $gpa, region: $region, province: $province, cityMunicipality: $cityMunicipality, barangay: $barangay, setupComplete: $setupComplete, monthlyFamilyIncome: $monthlyFamilyIncome, bio: $bio, portfolioLinks: $portfolioLinks, showcaseItems: $showcaseItems)';
}


}

/// @nodoc
abstract mixin class $ApplicantProfileCopyWith<$Res>  {
  factory $ApplicantProfileCopyWith(ApplicantProfile value, $Res Function(ApplicantProfile) _then) = _$ApplicantProfileCopyWithImpl;
@useResult
$Res call({
 String id,@JsonKey(name: 'full_name') String fullName,@JsonKey(name: 'school') String? school,@JsonKey(name: 'course') String course,@JsonKey(name: 'year_level') int yearLevel,@JsonKey(name: 'gpa') double gpa,@JsonKey(name: 'region') String region,@JsonKey(name: 'province') String? province,@JsonKey(name: 'city_municipality') String? cityMunicipality,@JsonKey(name: 'barangay') String? barangay,@JsonKey(name: 'setup_complete') bool setupComplete,@JsonKey(name: 'monthly_family_income') double? monthlyFamilyIncome,@JsonKey(name: 'bio', fromJson: optionalTextFromJson) String? bio,@JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson) List<PortfolioLink> portfolioLinks,@JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson) List<ShowcaseItem> showcaseItems
});




}
/// @nodoc
class _$ApplicantProfileCopyWithImpl<$Res>
    implements $ApplicantProfileCopyWith<$Res> {
  _$ApplicantProfileCopyWithImpl(this._self, this._then);

  final ApplicantProfile _self;
  final $Res Function(ApplicantProfile) _then;

/// Create a copy of ApplicantProfile
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? fullName = null,Object? school = freezed,Object? course = null,Object? yearLevel = null,Object? gpa = null,Object? region = null,Object? province = freezed,Object? cityMunicipality = freezed,Object? barangay = freezed,Object? setupComplete = null,Object? monthlyFamilyIncome = freezed,Object? bio = freezed,Object? portfolioLinks = null,Object? showcaseItems = null,}) {
  return _then(ApplicantProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,fullName: null == fullName ? _self.fullName : fullName // ignore: cast_nullable_to_non_nullable
as String,school: freezed == school ? _self.school : school // ignore: cast_nullable_to_non_nullable
as String?,course: null == course ? _self.course : course // ignore: cast_nullable_to_non_nullable
as String,yearLevel: null == yearLevel ? _self.yearLevel : yearLevel // ignore: cast_nullable_to_non_nullable
as int,gpa: null == gpa ? _self.gpa : gpa // ignore: cast_nullable_to_non_nullable
as double,region: null == region ? _self.region : region // ignore: cast_nullable_to_non_nullable
as String,province: freezed == province ? _self.province : province // ignore: cast_nullable_to_non_nullable
as String?,cityMunicipality: freezed == cityMunicipality ? _self.cityMunicipality : cityMunicipality // ignore: cast_nullable_to_non_nullable
as String?,barangay: freezed == barangay ? _self.barangay : barangay // ignore: cast_nullable_to_non_nullable
as String?,setupComplete: null == setupComplete ? _self.setupComplete : setupComplete // ignore: cast_nullable_to_non_nullable
as bool,monthlyFamilyIncome: freezed == monthlyFamilyIncome ? _self.monthlyFamilyIncome : monthlyFamilyIncome // ignore: cast_nullable_to_non_nullable
as double?,bio: freezed == bio ? _self.bio : bio // ignore: cast_nullable_to_non_nullable
as String?,portfolioLinks: null == portfolioLinks ? _self.portfolioLinks : portfolioLinks // ignore: cast_nullable_to_non_nullable
as List<PortfolioLink>,showcaseItems: null == showcaseItems ? _self.showcaseItems : showcaseItems // ignore: cast_nullable_to_non_nullable
as List<ShowcaseItem>,
  ));
}

}


/// Adds pattern-matching-related methods to [ApplicantProfile].
extension ApplicantProfilePatterns on ApplicantProfile {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ApplicantProfile value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ApplicantProfile() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ApplicantProfile value)  $default,){
final _that = this;
switch (_that) {
case _ApplicantProfile():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ApplicantProfile value)?  $default,){
final _that = this;
switch (_that) {
case _ApplicantProfile() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'full_name')  String fullName, @JsonKey(name: 'school')  String? school, @JsonKey(name: 'course')  String course, @JsonKey(name: 'year_level')  int yearLevel, @JsonKey(name: 'gpa')  double gpa, @JsonKey(name: 'region')  String region, @JsonKey(name: 'province')  String? province, @JsonKey(name: 'city_municipality')  String? cityMunicipality, @JsonKey(name: 'barangay')  String? barangay, @JsonKey(name: 'setup_complete')  bool setupComplete, @JsonKey(name: 'monthly_family_income')  double? monthlyFamilyIncome, @JsonKey(name: 'bio', fromJson: optionalTextFromJson)  String? bio, @JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson)  List<PortfolioLink> portfolioLinks, @JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson)  List<ShowcaseItem> showcaseItems)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ApplicantProfile() when $default != null:
return $default(_that.id,_that.fullName,_that.school,_that.course,_that.yearLevel,_that.gpa,_that.region,_that.province,_that.cityMunicipality,_that.barangay,_that.setupComplete,_that.monthlyFamilyIncome,_that.bio,_that.portfolioLinks,_that.showcaseItems);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id, @JsonKey(name: 'full_name')  String fullName, @JsonKey(name: 'school')  String? school, @JsonKey(name: 'course')  String course, @JsonKey(name: 'year_level')  int yearLevel, @JsonKey(name: 'gpa')  double gpa, @JsonKey(name: 'region')  String region, @JsonKey(name: 'province')  String? province, @JsonKey(name: 'city_municipality')  String? cityMunicipality, @JsonKey(name: 'barangay')  String? barangay, @JsonKey(name: 'setup_complete')  bool setupComplete, @JsonKey(name: 'monthly_family_income')  double? monthlyFamilyIncome, @JsonKey(name: 'bio', fromJson: optionalTextFromJson)  String? bio, @JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson)  List<PortfolioLink> portfolioLinks, @JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson)  List<ShowcaseItem> showcaseItems)  $default,) {final _that = this;
switch (_that) {
case _ApplicantProfile():
return $default(_that.id,_that.fullName,_that.school,_that.course,_that.yearLevel,_that.gpa,_that.region,_that.province,_that.cityMunicipality,_that.barangay,_that.setupComplete,_that.monthlyFamilyIncome,_that.bio,_that.portfolioLinks,_that.showcaseItems);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id, @JsonKey(name: 'full_name')  String fullName, @JsonKey(name: 'school')  String? school, @JsonKey(name: 'course')  String course, @JsonKey(name: 'year_level')  int yearLevel, @JsonKey(name: 'gpa')  double gpa, @JsonKey(name: 'region')  String region, @JsonKey(name: 'province')  String? province, @JsonKey(name: 'city_municipality')  String? cityMunicipality, @JsonKey(name: 'barangay')  String? barangay, @JsonKey(name: 'setup_complete')  bool setupComplete, @JsonKey(name: 'monthly_family_income')  double? monthlyFamilyIncome, @JsonKey(name: 'bio', fromJson: optionalTextFromJson)  String? bio, @JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson)  List<PortfolioLink> portfolioLinks, @JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson)  List<ShowcaseItem> showcaseItems)?  $default,) {final _that = this;
switch (_that) {
case _ApplicantProfile() when $default != null:
return $default(_that.id,_that.fullName,_that.school,_that.course,_that.yearLevel,_that.gpa,_that.region,_that.province,_that.cityMunicipality,_that.barangay,_that.setupComplete,_that.monthlyFamilyIncome,_that.bio,_that.portfolioLinks,_that.showcaseItems);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ApplicantProfile extends ApplicantProfile {
  const _ApplicantProfile({required this.id, @JsonKey(name: 'full_name') this.fullName = '', @JsonKey(name: 'school') this.school, @JsonKey(name: 'course') this.course = '', @JsonKey(name: 'year_level') this.yearLevel = 1, @JsonKey(name: 'gpa') this.gpa = 0.0, @JsonKey(name: 'region') this.region = '', @JsonKey(name: 'province') this.province, @JsonKey(name: 'city_municipality') this.cityMunicipality, @JsonKey(name: 'barangay') this.barangay, @JsonKey(name: 'setup_complete') this.setupComplete = false, @JsonKey(name: 'monthly_family_income') this.monthlyFamilyIncome, @JsonKey(name: 'bio', fromJson: optionalTextFromJson) this.bio, @JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson)  List<PortfolioLink> portfolioLinks = const <PortfolioLink>[], @JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson)  List<ShowcaseItem> showcaseItems = const <ShowcaseItem>[]}): _portfolioLinks = portfolioLinks,_showcaseItems = showcaseItems,super._();
  factory _ApplicantProfile.fromJson(Map<String, dynamic> json) => _$ApplicantProfileFromJson(json);

@override final  String id;
@override@JsonKey(name: 'full_name') final  String fullName;
@override@JsonKey(name: 'school') final  String? school;
@override@JsonKey(name: 'course') final  String course;
@override@JsonKey(name: 'year_level') final  int yearLevel;
@override@JsonKey(name: 'gpa') final  double gpa;
@override@JsonKey(name: 'region') final  String region;
@override@JsonKey(name: 'province') final  String? province;
@override@JsonKey(name: 'city_municipality') final  String? cityMunicipality;
@override@JsonKey(name: 'barangay') final  String? barangay;
@override@JsonKey(name: 'setup_complete') final  bool setupComplete;
@override@JsonKey(name: 'monthly_family_income') final  double? monthlyFamilyIncome;
@override@JsonKey(name: 'bio', fromJson: optionalTextFromJson) final  String? bio;
 final  List<PortfolioLink> _portfolioLinks;
@override@JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson) List<PortfolioLink> get portfolioLinks {
  if (_portfolioLinks is EqualUnmodifiableListView) return _portfolioLinks;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_portfolioLinks);
}

 final  List<ShowcaseItem> _showcaseItems;
@override@JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson) List<ShowcaseItem> get showcaseItems {
  if (_showcaseItems is EqualUnmodifiableListView) return _showcaseItems;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_showcaseItems);
}


/// Create a copy of ApplicantProfile
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ApplicantProfileCopyWith<_ApplicantProfile> get copyWith => __$ApplicantProfileCopyWithImpl<_ApplicantProfile>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ApplicantProfileToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ApplicantProfile&&(identical(other.id, id) || other.id == id)&&(identical(other.fullName, fullName) || other.fullName == fullName)&&(identical(other.school, school) || other.school == school)&&(identical(other.course, course) || other.course == course)&&(identical(other.yearLevel, yearLevel) || other.yearLevel == yearLevel)&&(identical(other.gpa, gpa) || other.gpa == gpa)&&(identical(other.region, region) || other.region == region)&&(identical(other.province, province) || other.province == province)&&(identical(other.cityMunicipality, cityMunicipality) || other.cityMunicipality == cityMunicipality)&&(identical(other.barangay, barangay) || other.barangay == barangay)&&(identical(other.setupComplete, setupComplete) || other.setupComplete == setupComplete)&&(identical(other.monthlyFamilyIncome, monthlyFamilyIncome) || other.monthlyFamilyIncome == monthlyFamilyIncome)&&(identical(other.bio, bio) || other.bio == bio)&&const DeepCollectionEquality().equals(other._portfolioLinks, _portfolioLinks)&&const DeepCollectionEquality().equals(other._showcaseItems, _showcaseItems));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,fullName,school,course,yearLevel,gpa,region,province,cityMunicipality,barangay,setupComplete,monthlyFamilyIncome,bio,const DeepCollectionEquality().hash(_portfolioLinks),const DeepCollectionEquality().hash(_showcaseItems));

@override
String toString() {
  return 'ApplicantProfile(id: $id, fullName: $fullName, school: $school, course: $course, yearLevel: $yearLevel, gpa: $gpa, region: $region, province: $province, cityMunicipality: $cityMunicipality, barangay: $barangay, setupComplete: $setupComplete, monthlyFamilyIncome: $monthlyFamilyIncome, bio: $bio, portfolioLinks: $portfolioLinks, showcaseItems: $showcaseItems)';
}


}

/// @nodoc
abstract mixin class _$ApplicantProfileCopyWith<$Res> implements $ApplicantProfileCopyWith<$Res> {
  factory _$ApplicantProfileCopyWith(_ApplicantProfile value, $Res Function(_ApplicantProfile) _then) = __$ApplicantProfileCopyWithImpl;
@override @useResult
$Res call({
 String id,@JsonKey(name: 'full_name') String fullName,@JsonKey(name: 'school') String? school,@JsonKey(name: 'course') String course,@JsonKey(name: 'year_level') int yearLevel,@JsonKey(name: 'gpa') double gpa,@JsonKey(name: 'region') String region,@JsonKey(name: 'province') String? province,@JsonKey(name: 'city_municipality') String? cityMunicipality,@JsonKey(name: 'barangay') String? barangay,@JsonKey(name: 'setup_complete') bool setupComplete,@JsonKey(name: 'monthly_family_income') double? monthlyFamilyIncome,@JsonKey(name: 'bio', fromJson: optionalTextFromJson) String? bio,@JsonKey(name: 'portfolio_links', fromJson: portfolioLinksFromJson, toJson: portfolioLinksToJson) List<PortfolioLink> portfolioLinks,@JsonKey(name: 'showcase_items', fromJson: showcaseItemsFromJson, toJson: showcaseItemsToJson) List<ShowcaseItem> showcaseItems
});




}
/// @nodoc
class __$ApplicantProfileCopyWithImpl<$Res>
    implements _$ApplicantProfileCopyWith<$Res> {
  __$ApplicantProfileCopyWithImpl(this._self, this._then);

  final _ApplicantProfile _self;
  final $Res Function(_ApplicantProfile) _then;

/// Create a copy of ApplicantProfile
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? fullName = null,Object? school = freezed,Object? course = null,Object? yearLevel = null,Object? gpa = null,Object? region = null,Object? province = freezed,Object? cityMunicipality = freezed,Object? barangay = freezed,Object? setupComplete = null,Object? monthlyFamilyIncome = freezed,Object? bio = freezed,Object? portfolioLinks = null,Object? showcaseItems = null,}) {
  return _then(_ApplicantProfile(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,fullName: null == fullName ? _self.fullName : fullName // ignore: cast_nullable_to_non_nullable
as String,school: freezed == school ? _self.school : school // ignore: cast_nullable_to_non_nullable
as String?,course: null == course ? _self.course : course // ignore: cast_nullable_to_non_nullable
as String,yearLevel: null == yearLevel ? _self.yearLevel : yearLevel // ignore: cast_nullable_to_non_nullable
as int,gpa: null == gpa ? _self.gpa : gpa // ignore: cast_nullable_to_non_nullable
as double,region: null == region ? _self.region : region // ignore: cast_nullable_to_non_nullable
as String,province: freezed == province ? _self.province : province // ignore: cast_nullable_to_non_nullable
as String?,cityMunicipality: freezed == cityMunicipality ? _self.cityMunicipality : cityMunicipality // ignore: cast_nullable_to_non_nullable
as String?,barangay: freezed == barangay ? _self.barangay : barangay // ignore: cast_nullable_to_non_nullable
as String?,setupComplete: null == setupComplete ? _self.setupComplete : setupComplete // ignore: cast_nullable_to_non_nullable
as bool,monthlyFamilyIncome: freezed == monthlyFamilyIncome ? _self.monthlyFamilyIncome : monthlyFamilyIncome // ignore: cast_nullable_to_non_nullable
as double?,bio: freezed == bio ? _self.bio : bio // ignore: cast_nullable_to_non_nullable
as String?,portfolioLinks: null == portfolioLinks ? _self._portfolioLinks : portfolioLinks // ignore: cast_nullable_to_non_nullable
as List<PortfolioLink>,showcaseItems: null == showcaseItems ? _self._showcaseItems : showcaseItems // ignore: cast_nullable_to_non_nullable
as List<ShowcaseItem>,
  ));
}


}

// dart format on
