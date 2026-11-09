import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

void main() {
  test('native iOS uses SF Pro Text/Display by optical size', () {
    for (final (size, family) in [
      (12.0, 'CupertinoSystemText'),
      (19.9, 'CupertinoSystemText'),
      (20.0, 'CupertinoSystemDisplay'),
      (36.0, 'CupertinoSystemDisplay'),
    ]) {
      expect(
        AppTypography.resolveFontFamily(
          isWeb: false,
          platform: TargetPlatform.iOS,
          fontSize: size,
        ),
        family,
      );
    }
  });

  test('web on every platform and all non-iOS natives use bundled Inter', () {
    for (final platform in TargetPlatform.values) {
      for (final size in [12.0, 20.0, 36.0]) {
        expect(
          AppTypography.resolveFontFamily(
            isWeb: true,
            platform: platform,
            fontSize: size,
          ),
          'Inter',
        );
        if (platform != TargetPlatform.iOS) {
          expect(
            AppTypography.resolveFontFamily(
              isWeb: false,
              platform: platform,
              fontSize: size,
            ),
            'Inter',
          );
        }
      }
    }
  });

  test('every role uses the approved semantic weights (title-led, Nov 9)', () {
    final expected = <AppTextRole, FontWeight>{
      AppTextRole.display: FontWeight.w700,
      AppTextRole.screenTitle: FontWeight.w700,
      AppTextRole.metric: FontWeight.w600,
      AppTextRole.sectionTitle: FontWeight.w600,
      AppTextRole.cardTitle: FontWeight.w700,
      AppTextRole.tabBar: FontWeight.w600,
      AppTextRole.button: FontWeight.w500,
      AppTextRole.bodyEmphasis: FontWeight.w500,
      AppTextRole.label: FontWeight.w500,
      AppTextRole.navigation: FontWeight.w500,
      AppTextRole.badge: FontWeight.w500,
      AppTextRole.subtitle: FontWeight.w400,
      AppTextRole.body: FontWeight.w400,
      AppTextRole.caption: FontWeight.w400,
      AppTextRole.input: FontWeight.w400,
      AppTextRole.placeholder: FontWeight.w400,
    };
    expect(expected.keys.toSet(), AppTextRole.values.toSet());
    for (final entry in expected.entries) {
      expect(AppTypography.style(entry.key).fontWeight, entry.value);
    }
  });

  test('large headings and metrics get tight tracking unless set', () {
    expect(
      AppTypography.style(AppTextRole.screenTitle, fontSize: 24).letterSpacing,
      closeTo(-0.48, 1e-9),
    );
    expect(
      AppTypography.style(AppTextRole.body, fontSize: 24).letterSpacing,
      isNull,
    );
    expect(
      AppTypography.style(AppTextRole.screenTitle, fontSize: 14).letterSpacing,
      isNull,
    );
    expect(
      AppTypography.style(
        AppTextRole.screenTitle,
        fontSize: 24,
        letterSpacing: 0,
      ).letterSpacing,
      0,
    );
  });

  test('metrics default to tabular figures', () {
    expect(AppTypography.style(AppTextRole.metric).fontFeatures, const [
      FontFeature.tabularFigures(),
    ]);
    expect(AppTypography.style(AppTextRole.body).fontFeatures, isNull);
  });

  test(
    'semantic application preserves existing geometry and text features',
    () {
      const base = TextStyle(
        fontFamily: 'OldFamily',
        fontSize: 13.5,
        height: 1.45,
        letterSpacing: -.15,
        wordSpacing: .2,
        color: Colors.green,
        fontWeight: FontWeight.w900,
        fontStyle: FontStyle.italic,
        decoration: TextDecoration.underline,
        fontFeatures: [FontFeature.tabularFigures()],
      );
      final actual = AppTypography.style(AppTextRole.caption, base: base);
      expect(actual.fontWeight, FontWeight.w400);
      expect(actual.fontFamily, 'Inter');
      expect(actual.fontSize, base.fontSize);
      expect(actual.height, base.height);
      expect(actual.letterSpacing, base.letterSpacing);
      expect(actual.wordSpacing, base.wordSpacing);
      expect(actual.color, base.color);
      expect(actual.decoration, base.decoration);
      expect(actual.fontStyle, base.fontStyle);
      expect(actual.fontFeatures, base.fontFeatures);
    },
  );

  test('iOS override resolves styles to SF Pro faces', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(
      AppTypography.style(AppTextRole.body, fontSize: 14).fontFamily,
      'CupertinoSystemText',
    );
    expect(
      AppTypography.style(AppTextRole.display, fontSize: 28).fontFamily,
      'CupertinoSystemDisplay',
    );
    expect(AppTypography.style(AppTextRole.body).fontFamilyFallback, isEmpty);
  });
}
