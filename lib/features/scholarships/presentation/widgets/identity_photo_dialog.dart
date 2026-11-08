// lib/features/scholarships/presentation/widgets/identity_photo_dialog.dart
//
// Modal dialog displayed when a student begins the scholarship application flow
// while still having a default/placeholder avatar. Explains provider identity
// verification requirements and allows uploading from camera or gallery.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../profile/providers/avatar_provider.dart';

class IdentityPhotoRequiredDialog extends ConsumerWidget {
  const IdentityPhotoRequiredDialog({
    super.key,
    required this.userId,
    this.scholarshipTitle,
  });

  final String userId;
  final String? scholarshipTitle;

  static Future<bool> show(
    BuildContext context, {
    required String userId,
    String? scholarshipTitle,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => IdentityPhotoRequiredDialog(
        userId: userId,
        scholarshipTitle: scholarshipTitle,
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(avatarProvider(userId).notifier);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: context.adapt(Colors.white),
      contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Icon emblem
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: context.adapt(kSurfaceContainer),
                  shape: BoxShape.circle,
                  border: Border.all(color: context.adapt(Color(0xFFC3D2FF)), width: 2),
                ),
                child: Center(
                  child: Icon(
                    Icons.add_a_photo_rounded,
                    size: 30,
                    color: context.adapt(kNavyTrust),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title
              Text(
                'Identity Photo Required',
                textAlign: TextAlign.center,
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 17,
                  color: context.adapt(Color(0xFF161C27)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 6),

              // Subtitle
              Text(
                'Official Student Verification',
                style: AppTypography.style(
                  AppTextRole.subtitle,
                  fontSize: 12,
                  color: context.colors.brand,
                  letterSpacing: 0.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),

              // Explanation box
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.adapt(Color(0xFFF8F9FA)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.adapt(Color(0xFFE2E8E5))),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.verified_user_rounded,
                          size: 16,
                          color: context.adapt(Color(0xFF145131)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Scholarship providers require an authentic, real photograph of you for identity verification before evaluating your application.',
                            style: AppTypography.style(
                              AppTextRole.body,
                              fontSize: 12,
                              height: 1.45,
                              color: context.adapt(Color(0xFF404942)),
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Applications submitted with cartoon or placeholder avatars cannot be deliberated by scholarship committees.',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 11,
                        color: context.adapt(Color(0xFFBA1A1A)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Action Buttons
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const ValueKey('photo-upload-camera'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.brand,
                    foregroundColor: context.adapt(Colors.white),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.camera_alt_rounded, size: 18),
                  label: Text(
                    'Take Photo with Camera',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 13,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  onPressed: () {
                    notifier.uploadRealPhoto(
                      path: 'camera_verified_$userId.jpg',
                    );
                    Navigator.of(context).pop(true);
                  },
                ),
              ),
              const SizedBox(height: 8),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const ValueKey('photo-upload-gallery'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: BorderSide(color: context.colors.brand),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: Icon(
                    Icons.photo_library_rounded,
                    size: 18,
                    color: context.colors.brand,
                  ),
                  label: Text(
                    'Upload from Gallery',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 13,
                      color: context.colors.brand,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  onPressed: () {
                    notifier.uploadRealPhoto(
                      path: 'gallery_verified_$userId.jpg',
                    );
                    Navigator.of(context).pop(true);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              key: const ValueKey('photo-upload-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  color: context.adapt(Color(0xFF707971)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('photo-upload-later'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                'Proceed with Warning',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 12,
                  color: context.colors.brand,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
