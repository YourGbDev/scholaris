// lib/features/community/models/community_models.dart
//
// Verified-applicant scholarship reviews and moderated community posts
// (migration 0055). Rows are written only through SECURITY DEFINER RPCs;
// these models parse both the RPC/view shapes (no identities) and the
// author/admin table shapes (with ids and moderation fields).

import 'package:flutter/foundation.dart';

/// Averages are shown only once a scholarship has this many published
/// reviews. The server enforces the same threshold; this constant only
/// drives UI copy such as "3 of 5 reviews needed".
const int kReviewSummaryThreshold = 5;

/// Field limits shared with the 0055 CHECK constraints and RPCs.
const int kMinRating = 1;
const int kMaxRating = 5;
const int kMaxReviewTipLength = 400;
const int kMaxProviderReplyLength = 400;
const int kMinPostTitleLength = 3;
const int kMaxPostTitleLength = 120;
const int kMinPostBodyLength = 10;
const int kMaxPostBodyLength = 1000;
const int kMaxModerationNoteLength = 280;

DateTime _date(Object? value) => DateTime.parse(value as String);
DateTime? _dateOrNull(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

int _int(Object? value) => switch (value) {
  final int v => v,
  final num v => v.toInt(),
  final String v => int.parse(v),
  _ => throw FormatException('Expected an integer, got $value'),
};

double? _doubleOrNull(Object? value) => switch (value) {
  null => null,
  final num v => v.toDouble(),
  final String v => double.parse(v),
  _ => throw FormatException('Expected a number, got $value'),
};

/// Sentinel so copyWith can set a nullable field back to null.
const Object _unset = Object();

/// Review visibility. Only active platform admins change it.
enum ReviewStatus {
  published('published'),
  hidden('hidden');

  const ReviewStatus(this.code);
  final String code;

  static ReviewStatus? tryFromCode(Object? code) {
    for (final s in values) {
      if (s.code == code) return s;
    }
    return null;
  }

  static ReviewStatus fromCode(Object? code) =>
      tryFromCode(code) ??
      (throw FormatException('Unknown review status: $code'));
}

/// Community post moderation state. Every post starts [pending].
enum ModerationStatus {
  pending('pending', 'Pending review'),
  approved('approved', 'Published'),
  rejected('rejected', 'Not published');

  const ModerationStatus(this.code, this.label);
  final String code;

  /// Plain-language label for the author's own post list.
  final String label;

  static ModerationStatus? tryFromCode(Object? code) {
    for (final s in values) {
      if (s.code == code) return s;
    }
    return null;
  }

  static ModerationStatus fromCode(Object? code) =>
      tryFromCode(code) ??
      (throw FormatException('Unknown moderation status: $code'));
}

/// Curated community topics (the 0055 CHECK list, in display order).
enum CommunityTopic {
  dost('dost', 'DOST'),
  ched('ched', 'CHED'),
  ormocLgu('ormoc_lgu', 'Ormoc LGU'),
  documentGuides('document_guides', 'Document Guides'),
  interviewTips('interview_tips', 'Interview Tips'),
  general('general', 'General');

  const CommunityTopic(this.code, this.label);
  final String code;
  final String label;

  static CommunityTopic? tryFromCode(Object? code) {
    for (final t in values) {
      if (t.code == code) return t;
    }
    return null;
  }

  static CommunityTopic fromCode(Object? code) =>
      tryFromCode(code) ??
      (throw FormatException('Unknown community topic: $code'));
}

/// One scholarship review.
///
/// From `list_scholarship_reviews` (everyone): [studentId] and
/// [providerRepliedBy] are null, [status] is published, [isMine] is set.
/// From the table (author or admin): ids and [status] are present.
@immutable
class ScholarshipReview {
  const ScholarshipReview({
    required this.id,
    required this.scholarshipId,
    required this.clarityRating,
    required this.communicationRating,
    required this.processRating,
    required this.createdAt,
    required this.updatedAt,
    this.studentId,
    this.tipText,
    this.isVerifiedScholar = false,
    this.status = ReviewStatus.published,
    this.providerReply,
    this.providerRepliedBy,
    this.providerRepliedAt,
    this.isMine = false,
  });

  final String id;
  final String scholarshipId;

  /// Reviewer id; only present for the author's own rows and for admins.
  final String? studentId;
  final int clarityRating;
  final int communicationRating;
  final int processRating;
  final String? tipText;

  /// Server-computed: the reviewer had an approved/awarded application.
  final bool isVerifiedScholar;
  final ReviewStatus status;
  final String? providerReply;
  final String? providerRepliedBy;
  final DateTime? providerRepliedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// True when the signed-in user wrote this review.
  final bool isMine;

  bool get hasProviderReply => providerReply != null;
  bool get isHidden => status == ReviewStatus.hidden;

  /// Mean of the three ratings (1.0 to 5.0).
  double get overallRating =>
      (clarityRating + communicationRating + processRating) / 3;

  factory ScholarshipReview.fromJson(Map<String, dynamic> json) =>
      ScholarshipReview(
        id: json['id'] as String,
        scholarshipId: json['scholarship_id'] as String,
        studentId: json['student_id'] as String?,
        clarityRating: _int(json['clarity_rating']),
        communicationRating: _int(json['communication_rating']),
        processRating: _int(json['process_rating']),
        tipText: json['tip_text'] as String?,
        isVerifiedScholar: json['is_verified_scholar'] as bool? ?? false,
        status: json['status'] == null
            ? ReviewStatus.published
            : ReviewStatus.fromCode(json['status']),
        providerReply: json['provider_reply'] as String?,
        providerRepliedBy: json['provider_replied_by'] as String?,
        providerRepliedAt: _dateOrNull(json['provider_replied_at']),
        createdAt: _date(json['created_at']),
        updatedAt: _date(json['updated_at'] ?? json['created_at']),
        isMine: json['is_mine'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'scholarship_id': scholarshipId,
    'student_id': studentId,
    'clarity_rating': clarityRating,
    'communication_rating': communicationRating,
    'process_rating': processRating,
    'tip_text': tipText,
    'is_verified_scholar': isVerifiedScholar,
    'status': status.code,
    'provider_reply': providerReply,
    'provider_replied_by': providerRepliedBy,
    'provider_replied_at': providerRepliedAt?.toIso8601String(),
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'is_mine': isMine,
  };

  ScholarshipReview copyWith({
    String? id,
    String? scholarshipId,
    Object? studentId = _unset,
    int? clarityRating,
    int? communicationRating,
    int? processRating,
    Object? tipText = _unset,
    bool? isVerifiedScholar,
    ReviewStatus? status,
    Object? providerReply = _unset,
    Object? providerRepliedBy = _unset,
    Object? providerRepliedAt = _unset,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isMine,
  }) => ScholarshipReview(
    id: id ?? this.id,
    scholarshipId: scholarshipId ?? this.scholarshipId,
    studentId: identical(studentId, _unset)
        ? this.studentId
        : studentId as String?,
    clarityRating: clarityRating ?? this.clarityRating,
    communicationRating: communicationRating ?? this.communicationRating,
    processRating: processRating ?? this.processRating,
    tipText: identical(tipText, _unset) ? this.tipText : tipText as String?,
    isVerifiedScholar: isVerifiedScholar ?? this.isVerifiedScholar,
    status: status ?? this.status,
    providerReply: identical(providerReply, _unset)
        ? this.providerReply
        : providerReply as String?,
    providerRepliedBy: identical(providerRepliedBy, _unset)
        ? this.providerRepliedBy
        : providerRepliedBy as String?,
    providerRepliedAt: identical(providerRepliedAt, _unset)
        ? this.providerRepliedAt
        : providerRepliedAt as DateTime?,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    isMine: isMine ?? this.isMine,
  );

  @override
  bool operator ==(Object other) =>
      other is ScholarshipReview &&
      other.id == id &&
      other.scholarshipId == scholarshipId &&
      other.studentId == studentId &&
      other.clarityRating == clarityRating &&
      other.communicationRating == communicationRating &&
      other.processRating == processRating &&
      other.tipText == tipText &&
      other.isVerifiedScholar == isVerifiedScholar &&
      other.status == status &&
      other.providerReply == providerReply &&
      other.providerRepliedBy == providerRepliedBy &&
      other.providerRepliedAt == providerRepliedAt &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.isMine == isMine;

  @override
  int get hashCode => Object.hash(
    id,
    scholarshipId,
    studentId,
    clarityRating,
    communicationRating,
    processRating,
    tipText,
    isVerifiedScholar,
    status,
    providerReply,
    providerRepliedBy,
    providerRepliedAt,
    createdAt,
    updatedAt,
    isMine,
  );
}

/// Result of `scholarship_review_summary`. Averages are null until
/// [reviewCount] reaches [kReviewSummaryThreshold]; never substitute a
/// computed or placeholder value for them.
@immutable
class ScholarshipReviewSummary {
  const ScholarshipReviewSummary({
    required this.reviewCount,
    this.verifiedCount = 0,
    this.avgClarity,
    this.avgCommunication,
    this.avgProcess,
    this.avgOverall,
  });

  static const empty = ScholarshipReviewSummary(reviewCount: 0);

  final int reviewCount;
  final int verifiedCount;
  final double? avgClarity;
  final double? avgCommunication;
  final double? avgProcess;
  final double? avgOverall;

  /// True when the server released averages.
  bool get hasAverages => avgOverall != null;

  /// Published reviews still needed before averages appear (0 when shown).
  int get reviewsUntilAverages => hasAverages
      ? 0
      : (kReviewSummaryThreshold - reviewCount).clamp(
          0,
          kReviewSummaryThreshold,
        );

  factory ScholarshipReviewSummary.fromJson(Map<String, dynamic> json) =>
      ScholarshipReviewSummary(
        reviewCount: _int(json['review_count'] ?? 0),
        verifiedCount: _int(json['verified_count'] ?? 0),
        avgClarity: _doubleOrNull(json['avg_clarity']),
        avgCommunication: _doubleOrNull(json['avg_communication']),
        avgProcess: _doubleOrNull(json['avg_process']),
        avgOverall: _doubleOrNull(json['avg_overall']),
      );

  Map<String, dynamic> toJson() => {
    'review_count': reviewCount,
    'verified_count': verifiedCount,
    'avg_clarity': avgClarity,
    'avg_communication': avgCommunication,
    'avg_process': avgProcess,
    'avg_overall': avgOverall,
  };

  ScholarshipReviewSummary copyWith({
    int? reviewCount,
    int? verifiedCount,
    Object? avgClarity = _unset,
    Object? avgCommunication = _unset,
    Object? avgProcess = _unset,
    Object? avgOverall = _unset,
  }) => ScholarshipReviewSummary(
    reviewCount: reviewCount ?? this.reviewCount,
    verifiedCount: verifiedCount ?? this.verifiedCount,
    avgClarity: identical(avgClarity, _unset)
        ? this.avgClarity
        : avgClarity as double?,
    avgCommunication: identical(avgCommunication, _unset)
        ? this.avgCommunication
        : avgCommunication as double?,
    avgProcess: identical(avgProcess, _unset)
        ? this.avgProcess
        : avgProcess as double?,
    avgOverall: identical(avgOverall, _unset)
        ? this.avgOverall
        : avgOverall as double?,
  );

  @override
  bool operator ==(Object other) =>
      other is ScholarshipReviewSummary &&
      other.reviewCount == reviewCount &&
      other.verifiedCount == verifiedCount &&
      other.avgClarity == avgClarity &&
      other.avgCommunication == avgCommunication &&
      other.avgProcess == avgProcess &&
      other.avgOverall == avgOverall;

  @override
  int get hashCode => Object.hash(
    reviewCount,
    verifiedCount,
    avgClarity,
    avgCommunication,
    avgProcess,
    avgOverall,
  );
}

/// One community post.
///
/// From `community_feed_posts` (everyone): approved only, [authorLabel],
/// [scholarshipTitle] and [isMine] set; [authorId] and moderation fields
/// are null. From the table (author or admin): [authorId] and moderation
/// fields are present and [authorLabel] is null.
@immutable
class CommunityPost {
  const CommunityPost({
    required this.id,
    required this.topic,
    required this.title,
    required this.body,
    required this.createdAt,
    this.authorId,
    this.authorLabel,
    this.scholarshipId,
    this.scholarshipTitle,
    this.isVerifiedScholar = false,
    this.moderationStatus = ModerationStatus.approved,
    this.moderatedBy,
    this.moderatedAt,
    this.moderationNote,
    this.isMine = false,
  });

  final String id;
  final String? authorId;

  /// First name or 'Scholar'; feed rows only.
  final String? authorLabel;
  final String? scholarshipId;
  final String? scholarshipTitle;
  final CommunityTopic topic;
  final String title;
  final String body;

  /// Server-computed: the author has an approved/awarded application.
  final bool isVerifiedScholar;
  final ModerationStatus moderationStatus;
  final String? moderatedBy;
  final DateTime? moderatedAt;
  final String? moderationNote;
  final DateTime createdAt;
  final bool isMine;

  bool get isPending => moderationStatus == ModerationStatus.pending;
  bool get isApproved => moderationStatus == ModerationStatus.approved;
  bool get isRejected => moderationStatus == ModerationStatus.rejected;

  /// Display name with the same fallback the server uses.
  String get displayAuthor {
    final label = authorLabel?.trim();
    return label == null || label.isEmpty ? 'Scholar' : label;
  }

  factory CommunityPost.fromJson(Map<String, dynamic> json) => CommunityPost(
    id: json['id'] as String,
    authorId: json['author_id'] as String?,
    authorLabel: json['author_label'] as String?,
    scholarshipId: json['scholarship_id'] as String?,
    scholarshipTitle: json['scholarship_title'] as String?,
    topic: CommunityTopic.fromCode(json['topic']),
    title: json['title'] as String,
    body: json['body'] as String,
    isVerifiedScholar: json['is_verified_scholar'] as bool? ?? false,
    moderationStatus: json['moderation_status'] == null
        ? ModerationStatus.approved
        : ModerationStatus.fromCode(json['moderation_status']),
    moderatedBy: json['moderated_by'] as String?,
    moderatedAt: _dateOrNull(json['moderated_at']),
    moderationNote: json['moderation_note'] as String?,
    createdAt: _date(json['created_at']),
    isMine: json['is_mine'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'author_id': authorId,
    'author_label': authorLabel,
    'scholarship_id': scholarshipId,
    'scholarship_title': scholarshipTitle,
    'topic': topic.code,
    'title': title,
    'body': body,
    'is_verified_scholar': isVerifiedScholar,
    'moderation_status': moderationStatus.code,
    'moderated_by': moderatedBy,
    'moderated_at': moderatedAt?.toIso8601String(),
    'moderation_note': moderationNote,
    'created_at': createdAt.toIso8601String(),
    'is_mine': isMine,
  };

  CommunityPost copyWith({
    String? id,
    Object? authorId = _unset,
    Object? authorLabel = _unset,
    Object? scholarshipId = _unset,
    Object? scholarshipTitle = _unset,
    CommunityTopic? topic,
    String? title,
    String? body,
    bool? isVerifiedScholar,
    ModerationStatus? moderationStatus,
    Object? moderatedBy = _unset,
    Object? moderatedAt = _unset,
    Object? moderationNote = _unset,
    DateTime? createdAt,
    bool? isMine,
  }) => CommunityPost(
    id: id ?? this.id,
    authorId: identical(authorId, _unset) ? this.authorId : authorId as String?,
    authorLabel: identical(authorLabel, _unset)
        ? this.authorLabel
        : authorLabel as String?,
    scholarshipId: identical(scholarshipId, _unset)
        ? this.scholarshipId
        : scholarshipId as String?,
    scholarshipTitle: identical(scholarshipTitle, _unset)
        ? this.scholarshipTitle
        : scholarshipTitle as String?,
    topic: topic ?? this.topic,
    title: title ?? this.title,
    body: body ?? this.body,
    isVerifiedScholar: isVerifiedScholar ?? this.isVerifiedScholar,
    moderationStatus: moderationStatus ?? this.moderationStatus,
    moderatedBy: identical(moderatedBy, _unset)
        ? this.moderatedBy
        : moderatedBy as String?,
    moderatedAt: identical(moderatedAt, _unset)
        ? this.moderatedAt
        : moderatedAt as DateTime?,
    moderationNote: identical(moderationNote, _unset)
        ? this.moderationNote
        : moderationNote as String?,
    createdAt: createdAt ?? this.createdAt,
    isMine: isMine ?? this.isMine,
  );

  @override
  bool operator ==(Object other) =>
      other is CommunityPost &&
      other.id == id &&
      other.authorId == authorId &&
      other.authorLabel == authorLabel &&
      other.scholarshipId == scholarshipId &&
      other.scholarshipTitle == scholarshipTitle &&
      other.topic == topic &&
      other.title == title &&
      other.body == body &&
      other.isVerifiedScholar == isVerifiedScholar &&
      other.moderationStatus == moderationStatus &&
      other.moderatedBy == moderatedBy &&
      other.moderatedAt == moderatedAt &&
      other.moderationNote == moderationNote &&
      other.createdAt == createdAt &&
      other.isMine == isMine;

  @override
  int get hashCode => Object.hash(
    id,
    authorId,
    authorLabel,
    scholarshipId,
    scholarshipTitle,
    topic,
    title,
    body,
    isVerifiedScholar,
    moderationStatus,
    moderatedBy,
    moderatedAt,
    moderationNote,
    createdAt,
    isMine,
  );
}
