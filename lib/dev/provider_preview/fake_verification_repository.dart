// Local UI review only. Fictional verification records; no Supabase.
import 'package:scholaris/features/applications/models/application_verification.dart';
import 'package:scholaris/features/applications/repositories/verification_repository.dart';

typedef PreviewVerificationSeed = ({
  VerificationKind kind,
  int? documentIndex,
  String name,
  int daysAgo,
});

/// In-memory verifications. [actorName] is the signed-in preview reviewer.
/// [seeds] are pre-existing checks per applicant user id, applied the first
/// time that applicant's application loads ([userOf] maps application ids).
class PreviewVerificationRepository implements VerificationRepository {
  PreviewVerificationRepository({
    required this.actorName,
    required this.userOf,
    this.seeds = const {},
  });

  final String actorName;
  final Future<String?> Function(String applicationId) userOf;
  final Map<String, List<PreviewVerificationSeed>> seeds;

  final _rows = <(String, ApplicationVerification)>[];
  final _seeded = <String>{};
  var _seq = 0;

  Future<void> _applySeeds(String applicationId) async {
    if (!_seeded.add(applicationId)) return;
    final items = seeds[await userOf(applicationId)];
    if (items == null) return;
    for (final s in items) {
      _rows.add((
        applicationId,
        ApplicationVerification(
          id: 'ver-${_seq++}',
          kind: s.kind,
          // Matches the preview document ids ('<app>-doc-<i>').
          documentId: s.documentIndex == null
              ? null
              : '$applicationId-doc-${s.documentIndex}',
          verifiedBy: 'preview-reviewer',
          verifierName: s.name,
          verifiedAt: DateTime.now().subtract(Duration(days: s.daysAgo)),
        ),
      ));
    }
  }

  @override
  Future<List<ApplicationVerification>> load(String applicationId) async {
    await _applySeeds(applicationId);
    return [
      for (final (app, v) in _rows)
        if (app == applicationId) v,
    ];
  }

  @override
  Future<void> setVerified({
    required String applicationId,
    required VerificationKind kind,
    String? documentId,
    required bool verified,
    String? note,
  }) async {
    await _applySeeds(applicationId);
    bool same((String, ApplicationVerification) r) =>
        r.$1 == applicationId &&
        r.$2.kind == kind &&
        r.$2.documentId == documentId;
    if (!verified) {
      _rows.removeWhere(same);
      return;
    }
    if (_rows.any(same)) return;
    _rows.add((
      applicationId,
      ApplicationVerification(
        id: 'ver-${_seq++}',
        kind: kind,
        documentId: documentId,
        verifiedBy: 'prov-1',
        verifierName: actorName,
        verifiedAt: DateTime.now(),
        note: note,
      ),
    ));
  }
}
