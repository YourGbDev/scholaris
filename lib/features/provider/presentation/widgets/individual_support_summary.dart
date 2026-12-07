import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/support_ledger.dart';
import '../../repositories/support_repository.dart';
import '../org/org_provider_theme.dart';
import '../workspace/ws_tokens.dart';
import 'provider_overview_card.dart';

class IndividualSupportSummary extends ConsumerWidget {
  const IndividualSupportSummary({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(supportLedgerProvider);
    return ProviderOverviewCard(
      heading: Text(
        'Your support at a glance',
        style: AppTypography.style(
          AppTextRole.cardTitle,
          fontSize: 17,
          height: 1.2,
          color: context.adapt(kOrgTextPrimary),
          letterSpacing: -0.15,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ledger.when(
            loading: () => Text('Loading your support records…',
                style: AppTypography.style(AppTextRole.body,
                    color: context.adapt(WsColors.n500))),
            error: (_, _) => Text(
              'Support records are unavailable. Open Budget & support to retry.',
              style: AppTypography.style(AppTextRole.body,
                  color: context.adapt(WsColors.red700)),
            ),
            data: (data) {
              final committed = data.commitments.fold<int>(
                0,
                (n, r) => n + (r['amount_cents'] as num).toInt(),
              );
              final sent = data.payments
                  .where((p) => p['voided_at'] == null)
                  .fold<int>(
                    0,
                    (n, r) => n + (r['amount_cents'] as num).toInt(),
                  );
              Widget figure(String label, int cents) => Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      supportMoney(cents),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.style(
                        AppTextRole.metric,
                        fontSize: 20,
                        color: context.adapt(WsColors.n900),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: AppTypography.style(
                        AppTextRole.caption,
                        color: context.adapt(WsColors.n500),
                      ),
                    ),
                  ],
                ),
              );
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    figure('Promised', committed),
                    const SizedBox(width: 12),
                    figure('Marked sent', sent),
                  ],
                ),
              );
            },
          ),
          TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: const Text('Open Budget & support'),
          ),
        ],
      ),
    );
  }
}
