import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// Glyphs for the floating student tab bar.
enum StudentNavGlyph { home, discover, tracker, profile, add }

/// Tab-bar icon from the Hugeicons free stroke-rounded set (MIT, bundled with
/// the `hugeicons` package as SVG data; nothing is downloaded at runtime).
///
/// User-approved November 9: clean rounded outlines; the selected tab keeps
/// the outline in brand green on the gray selection pill.
class StudentNavIcon extends StatelessWidget {
  const StudentNavIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = 22,
    this.strokeWidth = 1.7,
  });

  final StudentNavGlyph glyph;
  final Color color;
  final double size;
  final double strokeWidth;

  /// Home 01's rounded outline plus the smile curve from Home 12 (both
  /// Hugeicons, MIT), set a little lower to sit inside the taller body.
  static final List<List<dynamic>> _smileHome = [
    ...HugeIcons.strokeRoundedHome01,
    [
      'path',
      {
        'key': 'smile',
        'd':
            'M15 16.5C14.2005 17.1224 13.1502 17.5 12 17.5C10.8498 17.5 9.79952 17.1224 9 16.5',
        'stroke': 'currentColor',
        'strokeWidth': '1.5',
        'strokeLinecap': 'round',
        'strokeLinejoin': 'round',
      },
    ],
  ];

  static List<List<dynamic>> _data(StudentNavGlyph glyph) => switch (glyph) {
    StudentNavGlyph.home => _smileHome,
    StudentNavGlyph.discover => HugeIcons.strokeRoundedDiscoverCircle,
    StudentNavGlyph.tracker => HugeIcons.strokeRoundedTask01,
    StudentNavGlyph.profile => HugeIcons.strokeRoundedUser,
    StudentNavGlyph.add => HugeIcons.strokeRoundedAdd01,
  };

  /// Add 01 is just two short strokes, so at the shared stroke width it reads
  /// lighter than the busier tab glyphs. Give it extra weight to match.
  static const double addStrokeBoost = .6;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: HugeIcon(
      icon: _data(glyph),
      color: color,
      size: size,
      strokeWidth: glyph == StudentNavGlyph.add
          ? strokeWidth + addStrokeBoost
          : strokeWidth,
    ),
  );
}
