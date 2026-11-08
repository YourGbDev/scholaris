// lib/shared/theme/appearance_provider.dart
//
// The System / Light / Dark appearance choice, persisted locally.
//
// Dark mode is on by default (rollout finished Nov 9, 2026). Building with
// `--dart-define=SCHOLARIS_DARK_MODE=false` is a kill switch: the app stays
// light and Settings hides the Appearance control.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bool kDarkModeAvailable = bool.fromEnvironment(
  'SCHOLARIS_DARK_MODE',
  defaultValue: true,
);

/// Whether this build offers dark mode. Overridable for previews and tests.
final darkModeAvailableProvider = Provider<bool>((ref) => kDarkModeAvailable);

const _prefsKey = 'scholaris.appearance';

class AppearanceNotifier extends Notifier<ThemeMode> {
  bool _chosen = false;

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = _decode(prefs.getString(_prefsKey));
      // A choice made while storage was loading wins over the stored one.
      if (!_chosen && saved != null && saved != state) state = saved;
    } catch (_) {
      // No storage (tests, private web windows): keep the default.
    }
  }

  Future<void> select(ThemeMode mode) async {
    _chosen = true;
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, mode.name);
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  static ThemeMode? _decode(String? raw) {
    for (final mode in ThemeMode.values) {
      if (mode.name == raw) return mode;
    }
    return null;
  }
}

/// The saved preference (defaults to System).
final appearanceModeProvider = NotifierProvider<AppearanceNotifier, ThemeMode>(
  AppearanceNotifier.new,
);

/// The mode MaterialApp should use: the preference when dark mode is
/// available, otherwise always light.
final effectiveThemeModeProvider = Provider<ThemeMode>((ref) {
  if (!ref.watch(darkModeAvailableProvider)) return ThemeMode.light;
  return ref.watch(appearanceModeProvider);
});
