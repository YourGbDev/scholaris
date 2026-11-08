// lib/features/provider/presentation/widgets/scholarship_qr_dialog.dart
//
// Provider modal dialog generating and displaying a shareable QR code for a published
// scholarship using the canonical `scholaris://scholarships/{id}` URI scheme.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../shared/theme/app_motion.dart';
import '../../../scholarships/models/scholarship.dart';

Future<void> showScholarshipQrDialog(
  BuildContext context,
  Scholarship scholarship,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ScholarshipQrDialog(scholarship: scholarship),
  );
}

class _ScholarshipQrDialog extends StatefulWidget {
  const _ScholarshipQrDialog({required this.scholarship});

  final Scholarship scholarship;

  @override
  State<_ScholarshipQrDialog> createState() => _ScholarshipQrDialogState();
}

class _ScholarshipQrDialogState extends State<_ScholarshipQrDialog> {
  bool _copied = false;

  String get _qrPayload => 'scholaris://scholarships/${widget.scholarship.id}';

  void _copyToClipboard() {
    Clipboard.setData(ClipboardData(text: _qrPayload));
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scholarship;

    return Dialog(
      backgroundColor: context.adapt(Colors.white),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scholarship QR Code',
                          style: AppTypography.style(
                            AppTextRole.cardTitle,
                            fontSize: 18,
                            color: context.adapt(Color(0xFF161C27)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.style(
                            AppTextRole.subtitle,
                            fontSize: 12.5,
                            color: context.adapt(Color(0xFF707971)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // QR Code Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.adapt(Color(0xFFF9F9FF)),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: context.adapt(Color(0xFFE2E8F3))),
                ),
                child: QrImageView(
                  data: _qrPayload,
                  version: QrVersions.auto,
                  size: 200,
                  eyeStyle: QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: context.adapt(Color(0xFF0F4D2E)),
                  ),
                  dataModuleStyle: QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: context.adapt(Color(0xFF00351C)),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // URI Payload badge & Copy Button
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: context.adapt(Color(0xFFF6F6F6)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _qrPayload,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: context.adapt(Color(0xFF404942)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    PressableScale(
                      child: InkWell(
                        onTap: _copyToClipboard,
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: 36,
                            minWidth: 44,
                          ),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _copied
                                    ? Icons.check_rounded
                                    : Icons.copy_rounded,
                                size: 14,
                                color: _copied
                                    ? context.adapt(Color(0xFF0F4D2E))
                                    : context.adapt(Color(0xFF0058BC)),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _copied ? 'Copied' : 'Copy',
                                style: AppTypography.style(
                                  AppTextRole.button,
                                  fontSize: 11.5,
                                  color: _copied
                                      ? context.adapt(Color(0xFF0F4D2E))
                                      : context.adapt(Color(0xFF0058BC)),
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Text(
                'Students can scan this code with the Scholaris student app to open criteria and apply directly.',
                textAlign: TextAlign.center,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.adapt(Color(0xFF707971)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 16),

              // Done CTA Button
              SizedBox(
                width: double.infinity,
                child: PressableScale(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.adapt(Color(0xFF0F4D2E)),
                      foregroundColor: context.adapt(Colors.white),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      'Done',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 14,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
