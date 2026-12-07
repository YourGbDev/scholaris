// lib/features/profile/models/portfolio_validator.dart
//
// Pure validation for the optional student showcase and the sponsor opt-in.
// Mirrors migration 0053's CHECK constraints and trigger so the UI can show
// errors before a save; the database remains the authority.

import 'academic_level.dart';
import 'portfolio.dart';

// Same pattern as public.is_safe_https_url: https only, dotted host of
// letters/digits/hyphens, optional port, optional path/query/fragment.
// Userinfo (`user@host`) is rejected because `@` cannot appear in the host.
final RegExp _httpsUrl = RegExp(
  r'^https://[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?'
  r'(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+'
  r'(:[0-9]{1,5})?([/?#].*)?$',
);
final RegExp _forbiddenUrlChars = RegExp(r'[\s\x00-\x1F\x7F<>"\\]');
final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');
// Bio allows tab/newline/carriage return, like the database constraint.
final RegExp _bioControlChars = RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]');

/// Errors for one portfolio link row; null fields are valid.
class PortfolioLinkErrors {
  const PortfolioLinkErrors({this.label, this.url});
  final String? label;
  final String? url;
  bool get isValid => label == null && url == null;
}

/// Errors for one showcase item row; null fields are valid.
class ShowcaseItemErrors {
  const ShowcaseItemErrors({this.title, this.subtitle, this.period, this.url});
  final String? title;
  final String? subtitle;
  final String? period;
  final String? url;
  bool get isValid =>
      title == null && subtitle == null && period == null && url == null;
}

/// Whole-showcase validation result. [links] and [items] are index-aligned
/// with the input lists.
class ShowcaseErrors {
  const ShowcaseErrors({
    this.bio,
    this.linksLimit,
    this.itemsLimit,
    this.links = const [],
    this.items = const [],
  });

  final String? bio;
  final String? linksLimit;
  final String? itemsLimit;
  final List<PortfolioLinkErrors> links;
  final List<ShowcaseItemErrors> items;

  bool get isValid =>
      bio == null &&
      linksLimit == null &&
      itemsLimit == null &&
      links.every((e) => e.isValid) &&
      items.every((e) => e.isValid);
}

class PortfolioValidator {
  const PortfolioValidator();

  /// Trims and lower-cases the scheme (`HTTPS://x.ph` → `https://x.ph`).
  /// Does not add a scheme: a bare `github.com/me` is rejected, so the
  /// student sees exactly what will be stored.
  String normalizeUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.length >= 8 && trimmed.substring(0, 8).toLowerCase() == 'https://') {
      return 'https://${trimmed.substring(8)}';
    }
    return trimmed;
  }

  /// True when [url] (already normalized) satisfies the database rule.
  bool isSafeHttpsUrl(String url) =>
      url.length >= 12 &&
      url.length <= kMaxShowcaseUrlLength &&
      !_forbiddenUrlChars.hasMatch(url) &&
      _httpsUrl.hasMatch(url);

  String? urlError(String input) {
    final url = normalizeUrl(input);
    if (url.isEmpty) return 'Enter a link.';
    if (url.length > kMaxShowcaseUrlLength) {
      return 'Links can be up to $kMaxShowcaseUrlLength characters.';
    }
    if (!url.toLowerCase().startsWith('https://')) {
      return 'Use a secure link that starts with https://';
    }
    if (!isSafeHttpsUrl(url)) return 'Enter a valid https:// link.';
    return null;
  }

  String? bioError(String? bio) {
    if (bio == null) return null;
    if (bio.length > kMaxBioLength) {
      return 'Keep your bio to $kMaxBioLength characters.';
    }
    if (_bioControlChars.hasMatch(bio)) return 'Remove unsupported characters.';
    return null;
  }

  PortfolioLinkErrors linkErrors(PortfolioLink link) {
    final label = link.label.trim();
    return PortfolioLinkErrors(
      label: label.isEmpty
          ? 'Add a label, like GitHub or Portfolio.'
          : label.length > kMaxPortfolioLabelLength
          ? 'Labels can be up to $kMaxPortfolioLabelLength characters.'
          : _controlChars.hasMatch(link.label)
          ? 'Remove unsupported characters.'
          : null,
      url: urlError(link.url),
    );
  }

  ShowcaseItemErrors itemErrors(ShowcaseItem item) {
    final title = item.title.trim();
    String? optionalText(String? value, int max, String what) {
      if (value == null) return null;
      if (value.length > max) return '$what can be up to $max characters.';
      if (_controlChars.hasMatch(value)) return 'Remove unsupported characters.';
      return null;
    }

    return ShowcaseItemErrors(
      title: title.isEmpty
          ? 'Add a title.'
          : title.length > kMaxShowcaseTitleLength
          ? 'Titles can be up to $kMaxShowcaseTitleLength characters.'
          : _controlChars.hasMatch(item.title)
          ? 'Remove unsupported characters.'
          : null,
      subtitle: optionalText(item.subtitle, kMaxShowcaseSubtitleLength, 'Details'),
      period: optionalText(item.period, kMaxShowcasePeriodLength, 'Dates'),
      url: item.url == null ? null : urlError(item.url!),
    );
  }

  ShowcaseErrors validate({
    String? bio,
    List<PortfolioLink> links = const [],
    List<ShowcaseItem> items = const [],
  }) => ShowcaseErrors(
    bio: bioError(bio),
    linksLimit: links.length > kMaxPortfolioLinks
        ? 'You can add up to $kMaxPortfolioLinks links.'
        : null,
    itemsLimit: items.length > kMaxShowcaseItems
        ? 'You can add up to $kMaxShowcaseItems entries.'
        : null,
    links: [for (final link in links) linkErrors(link)],
    items: [for (final item in items) itemErrors(item)],
  );

  /// Trimmed copy ready to save: blank bio → null, URLs normalized, blank
  /// optional item fields → null.
  ({String? bio, List<PortfolioLink> links, List<ShowcaseItem> items}) normalize({
    String? bio,
    List<PortfolioLink> links = const [],
    List<ShowcaseItem> items = const [],
  }) {
    String? blankToNull(String? v) =>
        v == null || v.trim().isEmpty ? null : v.trim();
    return (
      bio: blankToNull(bio),
      links: [
        for (final link in links)
          PortfolioLink(label: link.label.trim(), url: normalizeUrl(link.url)),
      ],
      items: [
        for (final item in items)
          ShowcaseItem(
            type: item.type,
            title: item.title.trim(),
            subtitle: blankToNull(item.subtitle),
            period: blankToNull(item.period),
            url: blankToNull(item.url) == null ? null : normalizeUrl(item.url!),
          ),
      ],
    );
  }

  /// RA 10173 opt-in rule, same as the database: only a student whose birth
  /// date proves they are 18 or older may be discoverable by sponsors. An
  /// unknown birth date fails closed.
  bool canOptInToSponsors(DateTime? birthDate, {DateTime? now}) =>
      birthDate != null && !isMinor(birthDate, now: now);

  /// User-facing reason the opt-in is unavailable, or null when allowed.
  String? sponsorOptInError(DateTime? birthDate, {DateTime? now}) {
    if (birthDate == null) {
      return 'Add your date of birth to your profile to use this option.';
    }
    if (isMinor(birthDate, now: now)) {
      return 'Sponsor discovery is available once you turn 18.';
    }
    return null;
  }
}
