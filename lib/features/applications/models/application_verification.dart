/// A reviewer's record that they checked one item of an application against
/// its supporting evidence: the declared family income, or one document.
/// Mirrors `get_application_verifications` (migration 0041).
class ApplicationVerification {
  const ApplicationVerification({
    required this.id,
    required this.kind,
    required this.verifiedBy,
    required this.verifiedAt,
    this.documentId,
    this.verifierName,
    this.note,
  });

  final String id;
  final VerificationKind kind;
  final String? documentId;
  final String verifiedBy;
  final String? verifierName;
  final DateTime verifiedAt;
  final String? note;

  factory ApplicationVerification.fromJson(Map<String, dynamic> json) =>
      ApplicationVerification(
        id: json['id'] as String,
        kind: VerificationKind.parse(json['item_kind'] as String),
        documentId: json['document_id'] as String?,
        verifiedBy: json['verified_by'] as String,
        verifierName: (json['verifier_name'] as String?)?.trim(),
        verifiedAt: DateTime.parse(json['verified_at'] as String),
        note: json['note'] as String?,
      );
}

enum VerificationKind {
  income('income'),
  document('document');

  const VerificationKind(this.dbValue);
  final String dbValue;

  static VerificationKind parse(String value) =>
      values.firstWhere((k) => k.dbValue == value);
}

extension ApplicationVerificationLookup on List<ApplicationVerification> {
  ApplicationVerification? get income =>
      where((v) => v.kind == VerificationKind.income).firstOrNull;

  ApplicationVerification? forDocument(String documentId) => where(
    (v) => v.kind == VerificationKind.document && v.documentId == documentId,
  ).firstOrNull;
}
