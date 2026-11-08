import 'package:flutter/material.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import 'worst_case_fixtures.dart';

/// Dev-only segmented control (bottom-center). Plain on purpose: it is chrome
/// around the design under test, not part of it. Rendered only by the preview
/// entry point, never by production code.
class PreviewDataToggle extends StatelessWidget {
  const PreviewDataToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PreviewData value;
  final ValueChanged<PreviewData> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: const Color(0xFFE5E5E5),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Wrap(
          spacing: 2,
          children: [
            for (final d in PreviewData.values)
              Semantics(
                button: true,
                selected: d == value,
                label: 'Preview data: ${d.label}',
                child: GestureDetector(
                  onTap: () => onChanged(d),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: d == value ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      d.label,
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 11,
                        height: 1.2,
                        color: const Color(0xFF171717),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
