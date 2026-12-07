// lib/features/vault/models/lgu_document_presets.dart
//
// Philippine LGU scholarship document presets for the Student Vault.
//
// The Vault stores a document `kind` limited by the 0044 check constraint
// (transcript, report_card, coe, income_proof, id, other) plus a free label
// (1-120 chars). LGU documents therefore map onto an existing kind and supply
// a standard label, so no schema change is needed and the server rules for
// each kind keep applying. In particular, every income document (indigency,
// ITR / non-filing) uses `income_proof`, which keeps the under-18 guardian
// consent rule from 0044.

import 'vault_document.dart';

/// A ready-made Vault entry for a common LGU scholarship requirement.
enum LguDocumentPreset {
  barangayIndigency(
    label: 'Barangay Certificate of Indigency',
    shortLabel: 'Barangay Indigency',
    kind: VaultDocumentKind.incomeProof,
    applicationDocumentType: 'certificate_of_indigency',
    hint:
        'Issued by your barangay hall. Most LGUs accept one issued within '
        'the last 6 months.',
  ),
  certificateOfResidency(
    label: 'Certificate of Residency',
    shortLabel: 'Residency',
    kind: VaultDocumentKind.other,
    applicationDocumentType: 'other',
    hint:
        'Issued by your barangay. Shows you live in the city or '
        'municipality offering the scholarship.',
  ),
  votersCertificate(
    label: "Voter's Certificate (Parent/Student)",
    shortLabel: "Voter's Certificate",
    kind: VaultDocumentKind.other,
    applicationDocumentType: 'other',
    hint:
        "From the local COMELEC office. Some LGUs ask for a parent's "
        "certificate when the student is not yet a registered voter.",
  ),
  form138(
    label: 'Form 138 (Report Card)',
    shortLabel: 'Form 138',
    kind: VaultDocumentKind.reportCard,
    applicationDocumentType: 'certificate_of_grades',
    hint: 'Your latest senior high school report card.',
  ),
  certificateOfRegistration(
    label: 'Certificate of Registration (COR)',
    shortLabel: 'COR',
    kind: VaultDocumentKind.coe,
    applicationDocumentType: 'enrollment_certificate',
    hint: "Your college's certificate of registration for the current term.",
  ),
  itrOrNonFiling(
    label: 'ITR / Certificate of Non-Filing',
    shortLabel: 'ITR / Non-Filing',
    kind: VaultDocumentKind.incomeProof,
    applicationDocumentType: 'other',
    hint:
        "Your parent's or guardian's latest Income Tax Return, or a BIR "
        'Certificate of Tax Exemption / Non-Filing if they do not file.',
  );

  const LguDocumentPreset({
    required this.label,
    required this.shortLabel,
    required this.kind,
    required this.applicationDocumentType,
    required this.hint,
  });

  /// Saved as the Vault document label (within the 120-character limit).
  final String label;

  /// Compact chip text.
  final String shortLabel;

  /// Existing Vault kind the document is stored under.
  final VaultDocumentKind kind;

  /// Default `application_documents.document_type` (0017) when attached.
  final String applicationDocumentType;

  /// One-line guidance shown to the student.
  final String hint;

  /// Whether saving this preset requires guardian consent for students
  /// under 18 (true for every income document; see vault_rules.dart).
  bool get isIncomeDocument => kind == VaultDocumentKind.incomeProof;

  /// The preset whose label matches [label] (case-insensitive, trimmed), or
  /// null. Lets the Vault UI show which LGU requirements are already saved.
  static LguDocumentPreset? fromLabel(String? label) {
    final key = label?.trim().toLowerCase();
    if (key == null || key.isEmpty) return null;
    for (final preset in values) {
      if (preset.label.toLowerCase() == key) return preset;
    }
    return null;
  }

  /// Presets not yet covered by a non-deleted document in [documents]
  /// (matched by label), in display order.
  static List<LguDocumentPreset> missingFrom(
    Iterable<VaultDocument> documents,
  ) {
    final saved = {
      for (final d in documents)
        if (!d.isDeleted) fromLabel(d.label),
    };
    return [
      for (final p in values)
        if (!saved.contains(p)) p,
    ];
  }
}
