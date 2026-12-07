// lib/features/profile/models/portfolio.dart
//
// Optional student showcase (migration 0053): portfolio links and
// projects/achievements/organizations. Stored on `profiles` as jsonb arrays
// (`portfolio_links`, `showcase_items`) and exposed to reviewing providers
// through `provider_applicant_profiles`.
//
// The limits below mirror the database CHECK constraints exactly; the
// database stays authoritative. Parsing is lenient (malformed entries are
// dropped) so one bad row can never break a screen.

import 'package:flutter/foundation.dart';

/// Max characters in `profiles.bio`.
const int kMaxBioLength = 280;

/// Max entries in `profiles.portfolio_links`.
const int kMaxPortfolioLinks = 8;

/// Max characters in a portfolio link label (after trimming).
const int kMaxPortfolioLabelLength = 40;

/// Max entries in `profiles.showcase_items`.
const int kMaxShowcaseItems = 12;

/// Max characters in a showcase item title (after trimming).
const int kMaxShowcaseTitleLength = 80;

/// Max characters in a showcase item subtitle.
const int kMaxShowcaseSubtitleLength = 120;

/// Max characters in a showcase item period (e.g. "2024–2026").
const int kMaxShowcasePeriodLength = 40;

/// Max characters in any showcase URL.
const int kMaxShowcaseUrlLength = 300;

/// Max characters in a sponsor's invitation message.
const int kMaxInvitationMessageLength = 280;

/// One labelled `https://` link, e.g. GitHub, LinkedIn, Behance, Drive.
@immutable
class PortfolioLink {
  const PortfolioLink({required this.label, required this.url});

  final String label;
  final String url;

  /// Returns null when [json] is not a well-formed `{label, url}` object.
  static PortfolioLink? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final label = json['label'];
    final url = json['url'];
    if (label is! String || url is! String) return null;
    return PortfolioLink(label: label, url: url);
  }

  factory PortfolioLink.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ??
      (throw FormatException('Invalid portfolio link: $json'));

  Map<String, dynamic> toJson() => {'label': label, 'url': url};

  PortfolioLink copyWith({String? label, String? url}) =>
      PortfolioLink(label: label ?? this.label, url: url ?? this.url);

  @override
  bool operator ==(Object other) =>
      other is PortfolioLink && other.label == label && other.url == url;

  @override
  int get hashCode => Object.hash(label, url);

  @override
  String toString() => 'PortfolioLink($label, $url)';
}

/// Kind of showcase entry. [code] is the stored `type` value.
enum ShowcaseItemType {
  project('project'),
  achievement('achievement'),
  organization('organization');

  const ShowcaseItemType(this.code);
  final String code;

  static ShowcaseItemType? fromCode(Object? code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    return null;
  }
}

/// A project, achievement, or organization/leadership entry.
@immutable
class ShowcaseItem {
  const ShowcaseItem({
    required this.type,
    required this.title,
    this.subtitle,
    this.period,
    this.url,
  });

  final ShowcaseItemType type;
  final String title;

  /// Role, tools, or a short description (optional).
  final String? subtitle;

  /// Free-text period such as "2025" or "2024–2026" (optional).
  final String? period;

  /// Optional `https://` link to evidence (repository, article, certificate).
  final String? url;

  /// Returns null when [json] is not a well-formed showcase object.
  static ShowcaseItem? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final type = ShowcaseItemType.fromCode(json['type']);
    final title = json['title'];
    if (type == null || title is! String) return null;
    String? optional(String key) {
      final value = json[key];
      return value is String ? value : null;
    }

    return ShowcaseItem(
      type: type,
      title: title,
      subtitle: optional('subtitle'),
      period: optional('period'),
      url: optional('url'),
    );
  }

  factory ShowcaseItem.fromJson(Map<String, dynamic> json) =>
      tryFromJson(json) ??
      (throw FormatException('Invalid showcase item: $json'));

  /// Omits null optional fields (the database accepts both forms).
  Map<String, dynamic> toJson() => {
    'type': type.code,
    'title': title,
    if (subtitle != null) 'subtitle': subtitle,
    if (period != null) 'period': period,
    if (url != null) 'url': url,
  };

  ShowcaseItem copyWith({
    ShowcaseItemType? type,
    String? title,
    String? subtitle,
    String? period,
    String? url,
    bool clearSubtitle = false,
    bool clearPeriod = false,
    bool clearUrl = false,
  }) => ShowcaseItem(
    type: type ?? this.type,
    title: title ?? this.title,
    subtitle: clearSubtitle ? null : (subtitle ?? this.subtitle),
    period: clearPeriod ? null : (period ?? this.period),
    url: clearUrl ? null : (url ?? this.url),
  );

  @override
  bool operator ==(Object other) =>
      other is ShowcaseItem &&
      other.type == type &&
      other.title == title &&
      other.subtitle == subtitle &&
      other.period == period &&
      other.url == url;

  @override
  int get hashCode => Object.hash(type, title, subtitle, period, url);

  @override
  String toString() => 'ShowcaseItem(${type.code}, $title)';
}

/// Lenient decoder for the `portfolio_links` jsonb column.
List<PortfolioLink> portfolioLinksFromJson(Object? json) => json is List
    ? List.unmodifiable(json.map(PortfolioLink.tryFromJson).whereType<PortfolioLink>())
    : const [];

List<Map<String, dynamic>> portfolioLinksToJson(List<PortfolioLink> links) =>
    [for (final link in links) link.toJson()];

/// Lenient decoder for the `showcase_items` jsonb column.
List<ShowcaseItem> showcaseItemsFromJson(Object? json) => json is List
    ? List.unmodifiable(json.map(ShowcaseItem.tryFromJson).whereType<ShowcaseItem>())
    : const [];

List<Map<String, dynamic>> showcaseItemsToJson(List<ShowcaseItem> items) =>
    [for (final item in items) item.toJson()];

/// Lenient decoder for an optional text column.
String? optionalTextFromJson(Object? json) => json is String ? json : null;

/// Lenient decoder for a non-null boolean column that may be absent.
bool boolOrFalseFromJson(Object? json) => json == true;
