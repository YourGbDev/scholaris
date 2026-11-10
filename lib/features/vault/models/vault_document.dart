// lib/features/vault/models/vault_document.dart
//
// A file the student saved once in their Vault (public.student_documents,
// migration 0044) to reuse across scholarship applications.

import 'package:flutter/material.dart';

/// What a saved document is. Values match the `kind` check in 0044.
enum VaultDocumentKind {
  transcript('transcript', 'Transcript of records', Icons.school_outlined,
      'transcript'),
  reportCard('report_card', 'Report card', Icons.grade_outlined,
      'certificate_of_grades'),
  coe('coe', 'Certificate of enrollment', Icons.assignment_turned_in_outlined,
      'enrollment_certificate'),
  incomeProof('income_proof', 'Proof of income',
      Icons.account_balance_wallet_outlined, 'other'),
  id('id', 'Valid ID', Icons.badge_outlined, 'id_document'),
  other('other', 'Other document', Icons.attach_file_rounded, 'other');

  const VaultDocumentKind(
    this.dbValue,
    this.label,
    this.icon,
    this.applicationDocumentType,
  );

  final String dbValue;
  final String label;
  final IconData icon;

  /// The closest `application_documents.document_type` (migration 0017), used
  /// as the default type when this file is attached to an application.
  final String applicationDocumentType;

  static VaultDocumentKind fromDb(String? value) => VaultDocumentKind.values
      .firstWhere((k) => k.dbValue == value, orElse: () => other);

  /// The Vault kind for a file uploaded straight to an application as
  /// [documentType] (`application_documents.document_type`). A certificate of
  /// indigency is income information, so it is saved as proof of income and
  /// keeps the under-18 guardian consent rule.
  static VaultDocumentKind fromApplicationDocumentType(String documentType) =>
      switch (documentType) {
        'transcript' => transcript,
        'certificate_of_grades' => reportCard,
        'enrollment_certificate' => coe,
        'certificate_of_indigency' => incomeProof,
        'id_document' => id,
        _ => other,
      };
}

class VaultDocument {
  const VaultDocument({
    required this.id,
    required this.userId,
    required this.kind,
    required this.label,
    required this.storagePath,
    required this.sizeBytes,
    required this.mime,
    required this.createdAt,
    this.deletedAt,
  });

  final String id;
  final String userId;
  final VaultDocumentKind kind;
  final String label;
  final String storagePath;
  final int sizeBytes;
  final String mime;
  final DateTime createdAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// File extension taken from the stored path (pdf, jpg, png or heic).
  String get extension {
    final dot = storagePath.lastIndexOf('.');
    return dot < 0 ? '' : storagePath.substring(dot + 1).toLowerCase();
  }

  /// A readable file name for the application copy: the label plus extension.
  String get fileName {
    final base = label.trim().isEmpty ? kind.label : label.trim();
    return extension.isEmpty ? base : '$base.$extension';
  }

  String get formattedSize => formatVaultBytes(sizeBytes);

  factory VaultDocument.fromJson(Map<String, dynamic> json) => VaultDocument(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        kind: VaultDocumentKind.fromDb(json['kind'] as String?),
        label: (json['label'] as String?) ?? '',
        storagePath: json['storage_path'] as String,
        sizeBytes: (json['size_bytes'] as num).toInt(),
        mime: json['mime'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        deletedAt: json['deleted_at'] == null
            ? null
            : DateTime.parse(json['deleted_at'] as String),
      );

  VaultDocument copyWith({String? label, VaultDocumentKind? kind}) =>
      VaultDocument(
        id: id,
        userId: userId,
        kind: kind ?? this.kind,
        label: label ?? this.label,
        storagePath: storagePath,
        sizeBytes: sizeBytes,
        mime: mime,
        createdAt: createdAt,
        deletedAt: deletedAt,
      );
}

String formatVaultBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
