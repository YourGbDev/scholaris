// lib/features/suggested_scholars/models/scholarship_invitation.dart
//
// One row of public.scholarship_invitations (migration 0053). Rows are
// created only by invite_scholar_to_scholarship and answered only by the
// invited student through respond_to_scholarship_invitation.

import 'package:flutter/foundation.dart';

enum InvitationStatus {
  pending('pending'),
  accepted('accepted'),
  declined('declined');

  const InvitationStatus(this.code);
  final String code;

  /// Null for unknown values; [fromCode] throws instead.
  static InvitationStatus? tryFromCode(Object? code) {
    for (final status in values) {
      if (status.code == code) return status;
    }
    return null;
  }

  static InvitationStatus fromCode(Object? code) =>
      tryFromCode(code) ??
      (throw FormatException('Unknown invitation status: $code'));
}

@immutable
class ScholarshipInvitation {
  const ScholarshipInvitation({
    required this.id,
    required this.scholarshipId,
    required this.studentId,
    required this.invitedBy,
    required this.status,
    required this.createdAt,
    this.message,
    this.respondedAt,
  });

  final String id;
  final String scholarshipId;
  final String studentId;

  /// Profile id of the provider (org admin or individual sponsor) who sent it.
  final String invitedBy;

  /// Optional note from the sponsor (<= 280 characters).
  final String? message;
  final InvitationStatus status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  bool get isPending => status == InvitationStatus.pending;

  factory ScholarshipInvitation.fromJson(Map<String, dynamic> json) =>
      ScholarshipInvitation(
        id: json['id'] as String,
        scholarshipId: json['scholarship_id'] as String,
        studentId: json['student_id'] as String,
        invitedBy: json['invited_by'] as String,
        message: json['message'] as String?,
        status: InvitationStatus.fromCode(json['status']),
        createdAt: DateTime.parse(json['created_at'] as String),
        respondedAt: json['responded_at'] == null
            ? null
            : DateTime.parse(json['responded_at'] as String),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'scholarship_id': scholarshipId,
    'student_id': studentId,
    'invited_by': invitedBy,
    'message': message,
    'status': status.code,
    'created_at': createdAt.toUtc().toIso8601String(),
    'responded_at': respondedAt?.toUtc().toIso8601String(),
  };

  ScholarshipInvitation copyWith({
    InvitationStatus? status,
    DateTime? respondedAt,
  }) => ScholarshipInvitation(
    id: id,
    scholarshipId: scholarshipId,
    studentId: studentId,
    invitedBy: invitedBy,
    message: message,
    status: status ?? this.status,
    createdAt: createdAt,
    respondedAt: respondedAt ?? this.respondedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is ScholarshipInvitation &&
      other.id == id &&
      other.scholarshipId == scholarshipId &&
      other.studentId == studentId &&
      other.invitedBy == invitedBy &&
      other.message == message &&
      other.status == status &&
      other.createdAt == createdAt &&
      other.respondedAt == respondedAt;

  @override
  int get hashCode => Object.hash(
    id,
    scholarshipId,
    studentId,
    invitedBy,
    message,
    status,
    createdAt,
    respondedAt,
  );

  @override
  String toString() => 'ScholarshipInvitation($id, ${status.code})';
}
