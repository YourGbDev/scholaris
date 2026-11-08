import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';

import 'app_theme.dart' show kBorderLight;
import 'scholaris_colors.dart';

// Operational surfaces stay neutral; brand actions and real status colors are separate.
const kWorkspaceSubtle = Color(0xFFF6F6F6);
const kWorkspaceSelected = Color(0xFF25282A);
const kWorkspaceInk = Color(0xFF202428);
const kWorkspaceMuted = Color(0xFF62666B);
const kWorkspaceBorder = kBorderLight;

ThemeData workspaceTheme(ThemeData base) {
  final dark = base.brightness == Brightness.dark;
  Color a(Color c) => dark ? scholarisDarkVariant(c) : c;
  return base.copyWith(
    scaffoldBackgroundColor: a(Colors.white),
    colorScheme: base.colorScheme.copyWith(
      surface: a(Colors.white),
      surfaceContainerLowest: a(Colors.white),
      surfaceContainerLow: a(kWorkspaceSubtle),
      surfaceContainer: a(Color(0xFFF0F0F0)),
      surfaceContainerHigh: a(Color(0xFFEAEAEA)),
      surfaceContainerHighest: a(Color(0xFFE3E3E3)),
      surfaceTint: Colors.transparent,
      primaryContainer: a(kWorkspaceSubtle),
      onPrimaryContainer: a(kWorkspaceInk),
      secondaryContainer: a(kWorkspaceSubtle),
      onSecondaryContainer: a(kWorkspaceInk),
      tertiaryContainer: a(kWorkspaceSubtle),
      onTertiaryContainer: a(kWorkspaceInk),
      outlineVariant: a(kWorkspaceBorder),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      fillColor: a(kWorkspaceSubtle),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: a(Colors.white),
      selectedColor: a(kWorkspaceSelected),
      secondarySelectedColor: a(kWorkspaceSelected),
      disabledColor: a(kWorkspaceSubtle),
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? a(kWorkspaceSubtle)
            : states.contains(WidgetState.selected)
            ? a(kWorkspaceSelected)
            : a(Colors.white),
      ),
      labelStyle:
          AppTypography.style(
            AppTextRole.badge,
            fontSize: 12,
            height: 1.4,
            letterSpacing: 0,
          ).copyWith(
            color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? a(kWorkspaceMuted)
                  : states.contains(WidgetState.selected)
                  ? a(Colors.white)
                  : a(kWorkspaceInk),
            ),
          ),
      secondaryLabelStyle: AppTypography.style(
        AppTextRole.badge,
        fontSize: 12,
        color: a(Colors.white),
        height: 1.4,
        letterSpacing: 0,
      ),
      checkmarkColor: a(Colors.white),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? a(kWorkspaceSelected)
              : a(kWorkspaceBorder),
        ),
      ),
      elevation: 0,
      pressElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
