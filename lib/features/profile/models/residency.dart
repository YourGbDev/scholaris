// lib/features/profile/models/residency.dart
//
// Residency (city/municipality and barangay) helpers shared by the student
// profile, the matching engine and provider reports. They mirror the database
// helpers in migration 0054 exactly:
//   clean_place_name  -> cleanPlaceName  (trim + collapse whitespace, blank -> null)
//   place_name_key    -> placeNameKey    (cleaned + lower-cased)
//   place_matches     -> placeMatches    (null/empty restriction = any)
//   clean_place_list  -> cleanPlaceList  (cleaned, case-insensitive de-dupe)

/// Longest city/municipality or barangay name the database accepts.
const int kPlaceNameMaxLength = 100;

/// Most entries a scholarship residency restriction list may hold.
const int kPlaceListMaxEntries = 50;

/// City of the LGU pilot (Ormoc City, Leyte, Region VIII).
const String kLguPilotCity = 'Ormoc City';

/// Region of the LGU pilot city, spelled as in `kPhilippineRegions`.
const String kLguPilotRegion = 'Region VIII';

final RegExp _whitespace = RegExp(r'\s+');

/// Trims [value] and collapses internal whitespace; blank becomes null.
/// Case is preserved.
String? cleanPlaceName(String? value) {
  if (value == null) return null;
  final cleaned = value.replaceAll(_whitespace, ' ').trim();
  return cleaned.isEmpty ? null : cleaned;
}

/// Case-insensitive comparison key for a place name, or null when blank.
String? placeNameKey(String? value) => cleanPlaceName(value)?.toLowerCase();

/// Whether a restriction is set (non-null with at least one non-blank entry).
bool isPlaceRestricted(List<String>? allowed) =>
    allowed != null && allowed.any((a) => placeNameKey(a) != null);

/// True when [allowed] is null/empty (no restriction) or [value] equals one
/// entry ignoring case and extra whitespace. A blank [value] never matches a
/// restriction.
bool placeMatches(String? value, List<String>? allowed) {
  if (!isPlaceRestricted(allowed)) return true;
  final key = placeNameKey(value);
  if (key == null) return false;
  return allowed!.any((a) => placeNameKey(a) == key);
}

/// Cleaned list with blanks and case-insensitive duplicates removed (first
/// spelling wins); null when nothing is left. Use before saving a
/// scholarship's `required_cities` / `required_barangays`.
List<String>? cleanPlaceList(Iterable<String>? values) {
  if (values == null) return null;
  final seen = <String>{};
  final result = <String>[];
  for (final value in values) {
    final cleaned = cleanPlaceName(value);
    if (cleaned == null) continue;
    if (seen.add(cleaned.toLowerCase())) result.add(cleaned);
  }
  return result.isEmpty ? null : List.unmodifiable(result);
}

/// Client-side validation message for a residency field, or null when valid.
String? validatePlaceName(String? value, {String field = 'This field'}) {
  final cleaned = cleanPlaceName(value);
  if (cleaned == null) return null;
  if (cleaned.length > kPlaceNameMaxLength) {
    return '$field must be $kPlaceNameMaxLength characters or fewer.';
  }
  if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(cleaned)) {
    return '$field contains characters that are not allowed.';
  }
  return null;
}
