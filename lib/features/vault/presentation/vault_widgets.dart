// lib/features/vault/presentation/vault_widgets.dart
//
// Small pieces shared by the Vault screen and the choose-from-Vault sheet.

import 'package:flutter/material.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../models/vault_document.dart';

TextStyle vaultText(
  AppTextRole role,
  double size,
  Color color, {
  double height = 1.4,
}) =>
    AppTypography.style(
      role,
      fontSize: size,
      color: color,
      height: height,
      letterSpacing: 0,
    );

String _monthDay(DateTime d) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final local = d.toLocal();
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}

/// "Report card · 1.2 MB · PDF · Nov 10, 2026"
String vaultDocumentDetails(VaultDocument doc) => [
      doc.kind.label,
      doc.formattedSize,
      doc.extension.toUpperCase(),
      _monthDay(doc.createdAt),
    ].where((s) => s.isNotEmpty).join(' · ');

/// One saved document as a row-style card. [trailing] holds the actions.
class VaultDocumentTile extends StatelessWidget {
  const VaultDocumentTile({
    super.key,
    required this.doc,
    this.onTap,
    this.trailing,
    this.selected = false,
  });

  final VaultDocument doc;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(kRadiusCard);
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: colors.surface,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            decoration: colors.cardDecoration.copyWith(
              border: selected
                  ? Border.all(color: colors.brand, width: 1.5)
                  : null,
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(doc.kind.icon, size: 20, color: colors.brand),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc.label,
                        style: vaultText(
                          AppTextRole.bodyEmphasis,
                          14,
                          colors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        vaultDocumentDetails(doc),
                        style: vaultText(
                          AppTextRole.caption,
                          12,
                          colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) trailing! else const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet bordered notice used for empty states and the consent rule.
class VaultNotice extends StatelessWidget {
  const VaultNotice({super.key, required this.message, this.icon});

  final String message;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.fromBorderSide(colors.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: colors.textSecondary),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              message,
              style: vaultText(AppTextRole.body, 13, colors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
