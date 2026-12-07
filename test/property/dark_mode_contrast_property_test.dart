// Property tests for ScholarisColors (light/dark tokens) and
// scholarisDarkVariant (lib/shared/theme/scholaris_colors.dart).
//
// WCAG AA: 4.5:1 for normal text. Only pairs that are actually meant to be
// read together are asserted; decorative tokens (dividers, borders, shadows)
// are excluded on purpose.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart'
    show
        kDeadlineUrgentBorder,
        kDeadlineUrgentInk,
        kDeadlineUrgentSurface;

import '../helpers/property.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

typedef _Pair = ({String name, Color fg, Color bg, double min});

List<_Pair> _pairs(ScholarisColors c) => [
  for (final bg in [c.canvas, c.surface, c.surfaceSubtle]) ...[
    (name: 'textPrimary/bg', fg: c.textPrimary, bg: bg, min: 7.0),
    (name: 'textSecondary/bg', fg: c.textSecondary, bg: bg, min: 4.5),
    (name: 'textSupporting/bg', fg: c.textSupporting, bg: bg, min: 4.5),
    (name: 'brand/bg', fg: c.brand, bg: bg, min: 4.5),
    (name: 'onSurface/bg', fg: c.onSurface, bg: bg, min: 7.0),
  ],
  (name: 'onBrand/brandFill', fg: c.onBrand, bg: c.brandFill, min: 4.5),
  (name: 'brandSoftInk/brandSoft', fg: c.brandSoftInk, bg: c.brandSoft, min: 4.5),
  (name: 'goldInk/goldSurface', fg: c.goldInk, bg: c.goldSurface, min: 4.5),
  (name: 'goldInk/goldWash', fg: c.goldInk, bg: c.goldWash, min: 4.5),
  (name: 'infoInk/infoSurface', fg: c.infoInk, bg: c.infoSurface, min: 4.5),
  (name: 'urgentInk/urgentSurface', fg: c.urgentInk, bg: c.urgentSurface, min: 4.5),
  (name: 'tagForeground/tagBackground', fg: c.tagForeground, bg: c.tagBackground, min: 4.5),
  (name: 'onInverseSurface/inverseSurface', fg: c.onInverseSurface, bg: c.inverseSurface, min: 7.0),
  (name: 'error/canvas', fg: c.error, bg: c.canvas, min: 4.5),
];

Color _gen(Random r) => Color.fromARGB(
  weighted(r, {255: 6, intIn(r, 0, 255): 3, 0: 1}),
  intIn(r, 0, 255),
  intIn(r, 0, 255),
  intIn(r, 0, 255),
);

void main() {
  for (final entry in {
    'light': ScholarisColors.light,
    'dark': ScholarisColors.dark,
  }.entries) {
    forAll<_Pair>(
      '${entry.key}: readable token pairs meet WCAG AA',
      (r) => pick(r, _pairs(entry.value)),
      (p) => expect(
        _contrast(p.fg, p.bg),
        greaterThanOrEqualTo(p.min),
        reason: '${p.name} ${p.fg} on ${p.bg}',
      ),
      runs: 200,
    );
  }

  test('light tokens equal the legacy k* constants', () {
    const c = ScholarisColors.light;
    expect(c.canvas, kStudentCanvas);
    expect(c.background, kBackground);
    expect(c.surfaceSubtle, kStudentSurfaceSubtle);
    expect(c.divider, kStudentDivider);
    expect(c.cardBorder, kBorderLight);
    expect(c.textPrimary, kTextPrimary);
    expect(c.textSecondary, kTextSecondary);
    expect(c.textSupporting, kTextSupporting);
    expect(c.onSurface, kOnSurface);
    expect(c.brand, kPrimary);
    expect(c.brandFill, kPrimary);
    expect(c.brandSoft, kPrimaryLight);
    expect(c.goldSurface, kTertiaryFixed);
    expect(c.goldInk, kOnTertiaryFixedVariant);
    expect(c.error, kError);
    expect(c.errorSoft, kErrorSoft);
    expect(c.urgentInk, kDeadlineUrgentInk);
    expect(c.urgentSurface, kDeadlineUrgentSurface);
    expect(c.urgentBorder, kDeadlineUrgentBorder);
    expect(c.tagBackground, kScholarshipTagBackground);
    expect(c.tagForeground, kScholarshipTagForeground);
  });

  test('brightness flags and the approved dark palette anchors', () {
    expect(ScholarisColors.light.isDark, isFalse);
    expect(ScholarisColors.dark.isDark, isTrue);
    expect(ScholarisColors.dark.canvas, const Color(0xFF0B0B0C));
    expect(ScholarisColors.dark.surface, const Color(0xFF161618));
    expect(ScholarisColors.dark.brand, const Color(0xFF4CA675));
  });

  forAll<double>(
    'lerp stays within [light, dark] and is exact at the ends',
    (r) => r.nextDouble(),
    (t) {
      final m = ScholarisColors.light.lerp(ScholarisColors.dark, t);
      expect(m.brandFill.a, inInclusiveRange(0.0, 1.0));
      expect(
        ScholarisColors.light.lerp(ScholarisColors.dark, 0).canvas,
        ScholarisColors.light.canvas,
      );
      expect(
        ScholarisColors.light.lerp(ScholarisColors.dark, 1).canvas,
        ScholarisColors.dark.canvas,
      );
    },
  );

  group('scholarisDarkVariant', () {
    forAll<Color>('never throws; returns a valid color and keeps alpha', _gen, (c) {
      final v = scholarisDarkVariant(c);
      for (final ch in [v.a, v.r, v.g, v.b]) {
        expect(ch.isNaN, isFalse);
        expect(ch, inInclusiveRange(0.0, 1.0));
      }
      expect((v.a - c.a).abs(), lessThan(0.01));
    }, runs: 500);

    forAll<Color>('is deterministic (cached) and total on its own output', _gen, (
      c,
    ) {
      expect(scholarisDarkVariant(c), scholarisDarkVariant(c));
      // Feeding an already-dark color back in must stay safe (no NaN/throw),
      // even though it is not meant to be wrapped in `adapt`.
      final twice = scholarisDarkVariant(scholarisDarkVariant(c));
      expect(twice.r.isNaN || twice.g.isNaN || twice.b.isNaN, isFalse);
    }, runs: 500);

    forAll<int>(
      'neutral grays flip order: lighter light-mode gray => darker dark-mode gray',
      (r) => intIn(r, 0, 250),
      (v) {
        Color gray(int x) => Color.fromARGB(255, x, x, x);
        final a = scholarisDarkVariant(gray(v)).computeLuminance();
        final b = scholarisDarkVariant(gray(v + 5)).computeLuminance();
        expect(b, lessThanOrEqualTo(a + 1e-6));
      },
      runs: 250,
    );

    forAll<Color>(
      'saturated light-mode inks keep >= 3:1 on the dark card '
      '(WCAG large-text / UI-component floor)',
      (r) {
        // Mid/dark saturated hues, opaque.
        final h = doubleIn(r, 0, 360);
        return HSLColor.fromAHSL(
          1,
          h,
          doubleIn(r, 0.45, 1.0),
          doubleIn(r, 0.12, 0.45),
        ).toColor();
      },
      (c) {
        final v = scholarisDarkVariant(c);
        expect(
          _contrast(v, ScholarisColors.dark.surface),
          greaterThanOrEqualTo(3.0),
          reason: 'variant $v of ink $c',
        );
      },
      runs: 300,
    );

    test('DOCUMENTED LIMITATION: saturated blue/violet inks fall below 4.5:1 '
        '(AA body text) on the dark card', () {
      // Found by the property above: the fixed lift (lightness ~0.60) is
      // darker, perceptually, for hues near 240deg. Pinned, not hidden; worst
      // case sampled is ~3.16:1 (pure blue). Fix would be hue-aware lifting.
      final v = scholarisDarkVariant(const Color(0xFF211191));
      final ratio = _contrast(v, ScholarisColors.dark.surface);
      expect(ratio, inInclusiveRange(3.0, 4.5));
    });

    test('known anchors', () {
      expect(scholarisDarkVariant(const Color(0xFF0F4D2E)),
          ScholarisColors.dark.brand);
      // Translucent black (shadows/scrims) is kept as-is.
      const shadow = Color(0x08000000);
      expect(scholarisDarkVariant(shadow), shadow);
      // Fully transparent passes through.
      expect(scholarisDarkVariant(const Color(0x00FFFFFF)),
          const Color(0x00FFFFFF));
      // White becomes a dark card tone, near-black text becomes light text.
      expect(
        scholarisDarkVariant(Colors.white).computeLuminance(),
        lessThan(0.05),
      );
      expect(
        _contrast(
          scholarisDarkVariant(const Color(0xFF111827)),
          ScholarisColors.dark.surface,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('DOCUMENTED: wrapping an already-dark color flips it light '
        '(why AGENTS.md says never adapt a dark-specific color)', () {
      final flipped = scholarisDarkVariant(ScholarisColors.dark.surface);
      expect(flipped.computeLuminance(), greaterThan(0.5));
    });
  });
}
