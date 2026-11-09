import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The Scholaris brand mark: a graduation cap with a gold tassel
/// (owner-approved November 9). The cap takes [color]; the tassel stays gold.
///
/// Source and variants live in `assets/brand/` (see its README).
class ScholarisMark extends StatelessWidget {
  const ScholarisMark({super.key, required this.color, this.size = 24});

  final Color color;
  final double size;

  static const String asset = 'assets/brand/scholaris-mark.svg';

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    asset,
    width: size,
    height: size,
    theme: SvgTheme(currentColor: color),
    semanticsLabel: 'Scholaris',
  );
}
