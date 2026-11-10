// lib/shared/widgets/mascot_face_avatar.dart
//
// Round mascot portrait for chat replies (student Chat and provider
// Intelligence). Owner requests, November 11, 2026: keep the original
// framing (the mascot's head and shoulders, not a face close-up), make it
// bigger, and put it on white instead of a green tint. The portrait art is
// not recolored.

import 'package:flutter/material.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

class MascotFaceAvatar extends StatelessWidget {
  const MascotFaceAvatar({super.key, required this.asset, this.size = 48});

  /// A greeting portrait (assets/mascots/greetings/ari.png or ariel.png).
  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.adapt(Colors.white),
      border: Border.all(color: context.colors.cardBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: Image.asset(
      asset,
      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.75),
      excludeFromSemantics: true,
    ),
  );
}
