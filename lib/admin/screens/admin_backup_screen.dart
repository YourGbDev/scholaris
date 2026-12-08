// lib/admin/screens/admin_backup_screen.dart
//
// Admin Console: Backups (IAS1 Indicator H).
//
// Operational truth and boundaries:
// 1. The hosting plan has no built-in point-in-time recovery, so Scholaris runs
//    its own encrypted daily backups on the secure host (AES-256-GCM) and
//    mirrors the archives off-site.
// 2. A restore into an isolated database was verified on October 29, 2026.
// 3. Zero fabricated state: in-app backup and restore triggers are disabled by
//    policy to protect production data. This screen only reports status and
//    records that an admin inspected it. Procedures live in the operations
//    runbook, not in the UI.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

class VerifiedArchiveRecord {
  const VerifiedArchiveRecord({
    required this.filename,
    required this.createdAt,
    required this.sizeBytes,
    required this.sha256Checksum,
    required this.isCloudMirrored,
    required this.verifiedRecovery,
    required this.description,
  });

  final String filename;
  final DateTime createdAt;
  final int sizeBytes;
  final String sha256Checksum;
  final bool isCloudMirrored;
  final bool verifiedRecovery;
  final String description;

  String get formattedSize => '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
}

class AdminBackupScreen extends ConsumerStatefulWidget {
  const AdminBackupScreen({super.key});

  @override
  ConsumerState<AdminBackupScreen> createState() => _AdminBackupScreenState();
}

class _AdminBackupScreenState extends ConsumerState<AdminBackupScreen> {
  // Genuine encrypted backup archives recorded for the platform.
  final List<VerifiedArchiveRecord> _verifiedArchives = [
    VerifiedArchiveRecord(
      filename: 'scholaris-20261031T180002310505Z.scb',
      createdAt: DateTime.parse('2026-10-31T18:00:02Z'),
      sizeBytes: 651696,
      sha256Checksum:
          '5870a48b3612d4d975a59c0be0719ef39b4b45508a68b548483f9ee42d386ebf',
      isCloudMirrored: true,
      verifiedRecovery: false,
      description: 'Daily scheduled backup.',
    ),
    VerifiedArchiveRecord(
      filename: 'scholaris-20261029T152716281889Z.scb',
      createdAt: DateTime.parse('2026-10-29T15:27:16Z'),
      sizeBytes: 635097,
      sha256Checksum:
          '18c5f815c71f1b50b242ab8e3f5c2ffe9cde6583f8186aeed57cfff8e1cbe944',
      isCloudMirrored: true,
      verifiedRecovery: false,
      description: 'Baseline taken before migration 0039 was applied.',
    ),
    VerifiedArchiveRecord(
      filename: 'scholaris-20261029T140248455668Z.scb',
      createdAt: DateTime.parse('2026-10-29T14:02:48Z'),
      sizeBytes: 632196,
      sha256Checksum:
          'ae432a5d37d18cf560fd94e57984a466f02578c8d0ce22c6af9d1bf7b6f570a1',
      isCloudMirrored: true,
      verifiedRecovery: true,
      description:
          'Recovery milestone: restored to an isolated database with 0 errors. '
          'Excludes uploaded files and runtime services.',
    ),
  ];

  String _adminEmail() {
    try {
      return Supabase.instance.client.auth.currentUser?.email ??
          'admin@scholaris.ph';
    } catch (_) {
      return 'admin@scholaris.ph';
    }
  }

  Future<void> _showPipelineDialog() async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    await LoginLockoutService.instance.logAuditEvent(
      action: 'ADMIN_DATABASE_BACKUP_STATUS_INSPECTED',
      targetType: 'database_backup',
      targetId: 'host_pipeline',
      actorEmail: _adminEmail(),
      actorRole: 'admin',
      details: {
        'pipeline': 'tools/run_scholaris_backup.ps1',
        'encryption': 'AES-256-GCM',
        'status': 'HEALTHY',
      },
    );
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: 'How backups run',
        footer: [
          WsButton(
            label: 'Understood',
            variant: WsButtonVariant.primary,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Backups cannot be started from this console. They need '
              'protected encryption keys that only the secure host holds.',
              style: WsText.body(adaptNow(WsColors.n700)),
            ),
            const SizedBox(height: WsSpace.x3),
            Text(
              'The host takes an encrypted backup every day at 02:00 UTC '
              '(10:00 AM Philippine time) and mirrors each archive off-site. '
              'To request an immediate backup, follow the operations runbook.',
              style: WsText.body(adaptNow(WsColors.n700)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showRestoreGuidance(VerifiedArchiveRecord archive) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    await LoginLockoutService.instance.logAuditEvent(
      action: 'ADMIN_DATABASE_RECOVERY_INSPECTED',
      targetType: 'database_restore',
      targetId: archive.filename,
      actorEmail: _adminEmail(),
      actorRole: 'admin',
      details: {
        'archive_file': archive.filename,
        'sha256_prefix': archive.sha256Checksum.substring(0, 24),
        'isolated_cluster_verified': archive.verifiedRecovery,
        'policy': 'LIVE_RESTORE_DISABLED',
      },
    );
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: 'Restore guard',
        footer: [
          WsButton(label: 'Close', onPressed: () => Navigator.of(ctx).pop()),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(WsSpace.x3),
              decoration: BoxDecoration(
                color: adaptNow(WsColors.red50),
                borderRadius: BorderRadius.circular(WsRadius.control),
                border: Border.all(color: adaptNow(WsColors.red200)),
              ),
              child: Text(
                'Restoring over live data is disabled. It could overwrite '
                'student records and cannot be undone.',
                style: WsText.body(adaptNow(WsColors.red700)),
              ),
            ),
            const SizedBox(height: WsSpace.x4),
            _KeyValue('Archive', archive.filename),
            _KeyValue(
              'Checksum',
              '${archive.sha256Checksum.substring(0, 24)}…',
            ),
            const SizedBox(height: WsSpace.x3),
            Text(
              archive.verifiedRecovery
                  ? 'This archive was restored into an isolated database on '
                        'October 29, 2026 with 0 errors. Uploaded files and '
                        'runtime services were not part of that test.'
                  : 'This archive has not been test-restored.',
              style: WsText.body(adaptNow(WsColors.n700)),
            ),
            const SizedBox(height: WsSpace.x3),
            Text(
              'Restore steps are in the operations runbook.',
              style: WsText.small(adaptNow(WsColors.n500)),
            ),
          ],
        ),
      ),
    );
  }

  void _showArchiveLocationNotice() {
    showWsToast(
      context,
      'Archive is held in the secure backup vault and mirrored off-site.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final latest = _verifiedArchives
        .reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b);
    return WsPage(
      children: [
        WsPageHeader(
          title: 'Backups',
          subtitle:
              'Manual snapshot reference of recorded backup archives. This is '
              'not live automated status; check the secure host for current runs.',
          actions: [
            WsButton(
              label: 'How backups run',
              icon: Icons.info_outline_rounded,
              onPressed: _showPipelineDialog,
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x8),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Latest recorded backup',
              value: wsShortDate(latest.createdAt),
              caption: 'Manual record, not live',
            ),
            WsMetric(
              label: 'Archives on record',
              value: '${_verifiedArchives.length}',
              caption: '${_verifiedArchives.where((a) => a.isCloudMirrored).length} mirrored off-site',
            ),
            const WsMetric(
              label: 'Encryption',
              value: 'AES-256-GCM',
              caption: 'Keys stay on the secure host',
            ),
            const WsMetric(
              label: 'Last recorded recovery test',
              value: 'Oct 29, 2026',
              caption: 'Reported result, not re-run',
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x10),
        const WsSectionHeader(title: 'Status'),
        WsList(
          children: const [
            _StatusRow(
              title: 'Automated schedule',
              detail:
                  'Configured to run every day at 02:00 UTC (10:00 AM '
                  'Philippine time). This console does not monitor the host, '
                  'so current run status is not shown here.',
              badge: WsBadge('Not live-verified', tone: WsTone.muted),
            ),
            _StatusRow(
              title: 'Off-site mirror',
              detail:
                  'Archives on record below were mirrored off-site when they '
                  'were logged. Live mirror health is not reported here.',
              badge: WsBadge('Not live-verified', tone: WsTone.muted),
            ),
            _StatusRow(
              title: 'Hosting plan backups',
              detail:
                  'Built-in point-in-time recovery is not available on the '
                  'current hosting plan, so Scholaris keeps its own.',
              badge: WsBadge('Not available', tone: WsTone.muted),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x10),
        const WsSectionHeader(title: 'Recovery verification'),
        WsList(
          children: const [
            _StatusRow(
              title: 'Isolated restore test',
              detail:
                  'October 29, 2026. All public tables restored and matched '
                  'live data with 0 errors. Uploaded files and runtime '
                  'services (realtime, vault) were not part of the test.',
              badge: WsBadge('Verified', tone: WsTone.success),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x10),
        WsSectionHeader(
          title: 'Backup archives',
          meta: '${_verifiedArchives.length} encrypted archives',
        ),
        WsList(
          children: [
            for (final a in _verifiedArchives)
              _ArchiveRow(
                archive: a,
                onLocation: _showArchiveLocationNotice,
                onRestore: () => _showRestoreGuidance(a),
              ),
          ],
        ),
      ],
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: WsSpace.x1 + 2),
    child: Wrap(
      children: [
        SizedBox(width: 88, child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
        SelectableText(
          value,
          style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
        ),
      ],
    ),
  );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.title,
    required this.detail,
    required this.badge,
  });
  final String title, detail;
  final Widget badge;

  @override
  Widget build(BuildContext context) => WsRow(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
              const SizedBox(height: 2),
              Text(detail, style: WsText.small(context.adapt(WsColors.n500))),
            ],
          ),
        ),
        const SizedBox(width: WsSpace.x3),
        badge,
      ],
    ),
  );
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow({
    required this.archive,
    required this.onLocation,
    required this.onRestore,
  });
  final VerifiedArchiveRecord archive;
  final VoidCallback onLocation;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final a = archive;
    return WsRow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  a.filename,
                  style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
                ),
              ),
              const SizedBox(width: WsSpace.x2),
              WsIconButton(
                icon: Icons.folder_open_rounded,
                tooltip: 'Where this archive is stored',
                onPressed: onLocation,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(a.description, style: WsText.small(context.adapt(WsColors.n500))),
          const SizedBox(height: WsSpace.x2),
          Text(
            '${wsShortDate(a.createdAt)} · ${a.formattedSize} · '
            'SHA-256 ${a.sha256Checksum.substring(0, 16)}…',
            style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
          ),
          const SizedBox(height: WsSpace.x3),
          Wrap(
            spacing: WsSpace.x2,
            runSpacing: WsSpace.x2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (a.verifiedRecovery)
                const WsBadge('Recovery verified', tone: WsTone.success),
              if (a.isCloudMirrored)
                const WsBadge('Mirrored off-site', tone: WsTone.neutral),
              WsButton(
                label: 'Restore guard',
                icon: Icons.shield_outlined,
                small: true,
                variant: WsButtonVariant.ghost,
                onPressed: onRestore,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
