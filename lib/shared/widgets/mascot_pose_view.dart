// lib/shared/widgets/mascot_pose_view.dart
//
// Centralized mascot pose widget that automatically adapts to the student's
// stored gender field, reserving space while the profile loads.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';

/// Available mascot emotional poses.
enum MascotPose { celebrating, consoling, searching, confused }

/// Helper function to resolve the asset path for a given pose and gender string.
/// Uses female mascot when gender is female; defaults to male mascot for male/unset profiles.
String getMascotAssetPath(MascotPose pose, {String? gender}) {
  final isFemale = gender?.trim().toLowerCase() == 'female';
  final genderStr = isFemale ? 'female' : 'male';
  return 'assets/mascots/mascot_${genderStr}_${pose.name}.png';
}

/// Names follow the same gender fallback as mascot assets.
String getMascotName({String? gender}) =>
    gender?.trim().toLowerCase() == 'female' ? 'Ari' : 'Ariel';

/// Canonical portraits anchor Home, entry, and the guided introduction.
String getMascotGreetingAssetPath({String? gender}) =>
    gender?.trim().toLowerCase() == 'female'
    ? 'assets/mascots/greetings/ari.png'
    : 'assets/mascots/greetings/ariel.png';

/// Campus setting for the Home welcome card; identity follows the same gender rule.
String getMascotCampusAssetPath({String? gender}) =>
    gender?.trim().toLowerCase() == 'female'
    ? 'assets/images/student_hero_graduate_campus_female.png'
    : 'assets/images/student_hero_graduate_campus.png';

/// A responsive widget displaying the appropriate mascot pose graphic.
class MascotPoseView extends StatelessWidget {
  const MascotPoseView({
    super.key,
    required this.pose,
    this.gender,
    this.height = 120,
    this.width,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
  });

  final MascotPose pose;

  /// Optional gender override. If omitted, reads from [currentProfileProvider].
  final String? gender;

  final double? height;
  final double? width;
  final BoxFit fit;
  final Alignment alignment;

  Widget _buildImage(String? effectiveGender) {
    final assetPath = getMascotAssetPath(pose, gender: effectiveGender);

    return Image.asset(
      assetPath,
      height: height,
      width: width,
      fit: fit,
      alignment: alignment,
      errorBuilder: (context, error, stackTrace) {
        debugPrint('[MASCOT ASSET ERROR] Failed to load $assetPath: $error');
        return SizedBox(
          height: height,
          width: width ?? height,
          child: Center(
            child: Icon(
              switch (pose) {
                MascotPose.celebrating => Icons.celebration_rounded,
                MascotPose.consoling => Icons.sentiment_dissatisfied_rounded,
                MascotPose.searching => Icons.search_rounded,
                MascotPose.confused => Icons.help_outline_rounded,
              },
              size: (height ?? 48) * 0.5,
              color: context.adapt(Color(0xFF0F4D2E)),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (gender != null) {
      return _buildImage(gender);
    }

    try {
      ProviderScope.containerOf(context, listen: false);
      return Consumer(
        builder: (context, ref, _) {
          final profile = ref.watch(currentProfileProvider).valueOrNull;
          if (profile == null) {
            return SizedBox(height: height, width: width ?? height);
          }
          return _buildImage(profile.gender);
        },
      );
    } catch (_) {
      return SizedBox(height: height, width: width ?? height);
    }
  }
}
