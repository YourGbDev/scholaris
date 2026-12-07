// lib/features/community/services/reviews_community_validator.dart
//
// Pure client-side checks mirroring migration 0055. They give earlier,
// friendlier form errors; the server repeats every check. Lengths count
// Unicode code points, matching PostgreSQL char_length.

import '../models/community_models.dart';

class ReviewsCommunityValidator {
  const ReviewsCommunityValidator._();

  // Tab, line feed and carriage return are allowed in multi-line text.
  static final RegExp _multilineControl = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',
  );
  static final RegExp _anyControl = RegExp(r'[\x00-\x1F\x7F]');

  static int _length(String value) => value.runes.length;

  /// Trimmed text, or null when [value] is null or blank.
  static String? normalizeOptional(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  /// Trimmed text ('' for null).
  static String normalize(String? value) => value?.trim() ?? '';

  static bool hasForbiddenControlChars(String value, {bool multiline = true}) =>
      (multiline ? _multilineControl : _anyControl).hasMatch(value);

  /// Null when [rating] is a whole number from 1 to 5.
  static String? validateRating(int? rating) {
    if (rating == null) return 'Choose a rating.';
    if (rating < kMinRating || rating > kMaxRating) {
      return 'Ratings go from $kMinRating to $kMaxRating.';
    }
    return null;
  }

  /// Optional tip: blank is fine, otherwise <= 400 plain characters.
  static String? validateTip(String? tip) =>
      _optionalText(tip, kMaxReviewTipLength, 'Tips');

  /// Provider reply: required, <= 400 plain characters.
  static String? validateReply(String? reply) {
    if (normalizeOptional(reply) == null) return 'Write a reply first.';
    return _optionalText(reply, kMaxProviderReplyLength, 'Replies');
  }

  /// Optional moderation note: <= 280 plain characters.
  static String? validateModerationNote(String? note) =>
      _optionalText(note, kMaxModerationNoteLength, 'Notes');

  /// Post title: 3..120 characters on one line.
  static String? validateTitle(String? title) {
    final value = normalize(title);
    final length = _length(value);
    if (length < kMinPostTitleLength || length > kMaxPostTitleLength) {
      return 'Titles need $kMinPostTitleLength to $kMaxPostTitleLength characters.';
    }
    if (hasForbiddenControlChars(value, multiline: false)) {
      return 'Keep the title on one line.';
    }
    return null;
  }

  /// Post body: 10..1000 plain characters (line breaks allowed).
  static String? validateBody(String? body) {
    final value = normalize(body);
    final length = _length(value);
    if (length < kMinPostBodyLength || length > kMaxPostBodyLength) {
      return 'Posts need $kMinPostBodyLength to $kMaxPostBodyLength characters.';
    }
    if (hasForbiddenControlChars(value)) {
      return 'Remove unsupported characters.';
    }
    return null;
  }

  /// First error for a review, or null when all fields are valid.
  static String? validateReview({
    required int? clarity,
    required int? communication,
    required int? process,
    String? tip,
  }) =>
      validateRating(clarity) ??
      validateRating(communication) ??
      validateRating(process) ??
      validateTip(tip);

  /// First error for a post, or null when all fields are valid.
  static String? validatePost({
    required CommunityTopic? topic,
    required String? title,
    required String? body,
  }) {
    if (topic == null) return 'Choose a topic.';
    return validateTitle(title) ?? validateBody(body);
  }

  static String? _optionalText(String? value, int max, String noun) {
    final clean = normalizeOptional(value);
    if (clean == null) return null;
    if (_length(clean) > max) return '$noun are limited to $max characters.';
    if (hasForbiddenControlChars(clean)) {
      return 'Remove unsupported characters.';
    }
    return null;
  }
}
