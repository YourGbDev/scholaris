// lib/features/scholarships/presentation/scholarship_qr_scanner_screen.dart
//
// Scholarship QR Scanner screen powered by mobile_scanner.
// Decodes payloads matching `scholaris://scholarships/{scholarship_id}` and
// routes directly to the deep-linked `/scholarship/:id` screen.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../shared/theme/app_motion.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/coming_soon_dialog.dart';

/// Whether QR scanning is available to students. On since November 10, once
/// the iOS camera permission message was added (without it iOS closes the
/// app when the camera opens). `--dart-define=SCHOLARIS_QR_SCAN=false` turns
/// it off again, and every entry point then shows a coming-soon notice.
const kQrScanLive = bool.fromEnvironment(
  'SCHOLARIS_QR_SCAN',
  defaultValue: true,
);

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// The scholarship id in a scanned or pasted code, or null when the text is
/// not a Scholaris scholarship code. Accepts `scholaris://scholarships/{id}`
/// (what provider QR codes contain), `scholaris://scholarship/{id}`, a web
/// link containing `/scholarship/{id}`, or a bare id typed by hand.
String? scholarshipIdFromCode(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  String? id;
  final uri = Uri.tryParse(trimmed);
  if (uri != null && uri.scheme == 'scholaris') {
    if (uri.host == 'scholarships' || uri.host == 'scholarship') {
      final segments = uri.pathSegments.where((s) => s.isNotEmpty);
      if (segments.isNotEmpty) id = segments.first;
    }
  } else if (trimmed.contains('/scholarship/')) {
    id = trimmed.split('/scholarship/').last.split(RegExp(r'[/?#]')).first;
  } else if (!trimmed.contains(RegExp(r'[\s/:]'))) {
    id = trimmed;
  }
  // Scholarship ids are UUIDs (public.scholarships.id); anything else, like a
  // menu or Wi-Fi QR code, is not ours.
  if (id == null || !_uuid.hasMatch(id)) return null;
  return id.toLowerCase();
}

class ScholarshipQrScannerScreen extends StatefulWidget {
  const ScholarshipQrScannerScreen({super.key});

  /// Opens the scanner from every entry point (quick actions, chat). With
  /// [kQrScanLive] off, shows a coming-soon notice instead.
  static Future<void> show(BuildContext context) {
    if (!kQrScanLive) {
      return showComingSoonDialog(
        context,
        icon: Icons.qr_code_scanner_rounded,
        title: 'QR scanning is on the way',
        message:
            'Soon you can scan a scholarship’s QR code, like one on a poster or flyer, to open it right away.',
      );
    }
    return Navigator.of(context).push(
      ScholarisPageRoute(builder: (_) => const ScholarshipQrScannerScreen()),
    );
  }

  @override
  State<ScholarshipQrScannerScreen> createState() =>
      _ScholarshipQrScannerScreenState();
}

class _ScholarshipQrScannerScreenState
    extends State<ScholarshipQrScannerScreen> {
  late final MobileScannerController _controller;
  bool _hasScanned = false;
  String? _errorMessage;
  final TextEditingController _manualInputController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _manualInputController.dispose();
    super.dispose();
  }

  void _handlePayload(String rawPayload) {
    if (_hasScanned) return;

    final scholarshipId = scholarshipIdFromCode(rawPayload);

    if (scholarshipId != null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _hasScanned = true;
        _errorMessage = null;
      });

      // Take the router before closing the scanner: this screen's context is
      // gone once it is popped.
      if (mounted) {
        final router = GoRouter.of(context);
        Navigator.of(context).pop();
        router.push('/scholarship/$scholarshipId');
      }
    } else {
      HapticFeedback.vibrate();
      // Handle invalid/unrecognized payload with clear inline error state
      setState(() {
        _errorMessage =
                "This QR isn't a Scholaris scholarship. Try another code.";
      });
    }
  }

  void _resetScan() {
    HapticFeedback.lightImpact();
    setState(() {
      _hasScanned = false;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.adapt(Colors.black),
      body: SafeArea(
        child: Stack(
          children: [
            // 1. MobileScanner Camera View
            MobileScanner(
              controller: _controller,
              onDetect: (capture) {
                if (_hasScanned || _errorMessage != null) return;
                for (final barcode in capture.barcodes) {
                  final raw = barcode.rawValue;
                  if (raw != null && raw.isNotEmpty) {
                    _handlePayload(raw);
                    break;
                  }
                }
              },
              errorBuilder: (context, error) => _buildCameraFallback(
                denied:
                    error.errorCode == MobileScannerErrorCode.permissionDenied,
              ),
            ),

            // 2. Viewfinder Overlay, hidden when the camera can't start so it
            // doesn't cover the explanation.
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: _controller,
              builder: (context, state, child) =>
                  state.error == null ? child! : const SizedBox.shrink(),
              child: _buildViewfinderOverlay(),
            ),

            // 3. Top Navigation Bar (Apple HIG translucent LiquidGlass style)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: LiquidGlass(
                blur: 16,
                borderRadius: 20,
                tintColor: context.adapt(Colors.black),
                tintOpacity: 0.50,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    PressableScale(
                      child: IconButton(
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: context.adapt(Colors.white),
                        ),
                        tooltip: 'Back',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Scan scholarship QR',
                        style: AppTypography.style(
                          AppTextRole.screenTitle,
                          fontSize: 16.5,
                          color: context.adapt(Colors.white),
                          height: 1.25,
                          letterSpacing: -0.15,
                        ),
                      ),
                    ),
                    PressableScale(
                      child: IconButton(
                        icon: ValueListenableBuilder<MobileScannerState>(
                          valueListenable: _controller,
                          builder: (context, state, _) {
                            final isOn = state.torchState == TorchState.on;
                            return Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isOn
                                    ? context.adapt(Colors.white).withValues(alpha: 0.28)
                                    : Colors.transparent,
                              ),
                              child: Icon(
                                isOn
                                    ? Icons.flash_on_rounded
                                    : Icons.flash_off_rounded,
                                color: context.adapt(Colors.white),
                              ),
                            );
                          },
                        ),
                        tooltip: 'Toggle flashlight',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _controller.toggleTorch();
                        },
                      ),
                    ),
                    PressableScale(
                      child: IconButton(
                        icon: Icon(
                          Icons.flip_camera_ios_rounded,
                          color: context.adapt(Colors.white),
                        ),
                        tooltip: 'Switch camera',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _controller.switchCamera();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Bottom Controls & Inline Error Banner (LiquidGlass)
            Positioned(
              bottom: 16,
              left: 16,
              right: 16,
              child: LiquidGlass(
                blur: 16,
                borderRadius: 22,
                tintColor: context.adapt(Colors.black),
                tintOpacity: 0.55,
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_errorMessage != null) ...[
                      // Inline Error Banner
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.colors.error.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.adapt(Colors.white24)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: context.adapt(Colors.white),
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Invalid code',
                                    style: AppTypography.style(
                                      AppTextRole.sectionTitle,
                                      fontSize: 13,
                                      color: context.adapt(Colors.white),
                                      height: 1.25,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _errorMessage!,
                              style: AppTypography.style(
                                AppTextRole.body,
                                fontSize: 12,
                                color: context.adapt(Colors.white),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 10),
                            PressableScale(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: context.adapt(Colors.white),
                                  foregroundColor: context.colors.error,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  minimumSize: const Size(44, 44),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: _resetScan,
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 16,
                                ),
                                label: const Text('Scan again'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      Text(
                        'Align the scholarship QR code within the frame',
                        textAlign: TextAlign.center,
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 13,
                          color: context.adapt(Colors.white).withValues(alpha: 0.85),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Manual Code Input Trigger (Accessibility & Testing)
                    PressableScale(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: context.adapt(Colors.white),
                          backgroundColor: context.adapt(Colors.white).withValues(alpha: 0.14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          _showManualInputDialog();
                        },
                        icon: const Icon(Icons.keyboard_alt_outlined, size: 16),
                        label: Text(
                          'Enter code or link',
                          style: AppTypography.style(
                            AppTextRole.button,
                            fontSize: 12,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewfinderOverlay() {
    return Center(
      child: Container(
        width: 240,
        height: 240,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: _errorMessage != null ? context.colors.error : context.adapt(Color(0xFFB3F1C6)),
            width: 2.5,
          ),
          boxShadow: [
            BoxShadow(
              color: (_errorMessage != null ? kError : const Color(0xFF0F4D2E))
                  .withValues(alpha: 0.35),
              blurRadius: 20,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Stack(
          children: [
            // Corner Reticles
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: context.adapt(Colors.white), width: 3),
                    left: BorderSide(color: context.adapt(Colors.white), width: 3),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: context.adapt(Colors.white), width: 3),
                    right: BorderSide(color: context.adapt(Colors.white), width: 3),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 12,
              left: 12,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: context.adapt(Colors.white), width: 3),
                    left: BorderSide(color: context.adapt(Colors.white), width: 3),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 12,
              right: 12,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: context.adapt(Colors.white), width: 3),
                    right: BorderSide(color: context.adapt(Colors.white), width: 3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// iOS opens Scholaris' own page in Settings from this link; Android has
  /// no equivalent link, so the button is iOS only.
  bool get _canOpenSettings =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _openSettings() async {
    HapticFeedback.lightImpact();
    await launchUrl(Uri.parse('app-settings:'));
  }

  Widget _buildCameraFallback({required bool denied}) {
    // Leave room for the top bar and the bottom "Enter code or link" panel.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 96, 24, 180),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_outlined,
              size: 48,
              color: context.adapt(Colors.white54),
            ),
            const SizedBox(height: 12),
            Text(
              denied ? 'Camera access is off' : 'Camera unavailable',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 17,
                color: context.adapt(Colors.white),
                height: 1.25,
                letterSpacing: -0.15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              denied
                  ? 'Allow camera access for Scholaris in Settings to scan QR codes. You can still enter a scholarship code or link below.'
                  : 'The camera couldn\'t start. You can still enter a scholarship code or link below.',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13,
                color: context.adapt(Colors.white70),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            if (denied && _canOpenSettings) ...[
              const SizedBox(height: 16),
              PressableScale(
                child: ElevatedButton.icon(
                  key: const ValueKey('qr-open-settings'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.adapt(Color(0xFF0F4D2E)),
                    foregroundColor: context.adapt(Colors.white),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _openSettings,
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: Text(
                    'Open Settings',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 13,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showManualInputDialog() {
    _manualInputController.clear();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: context.adapt(Colors.white),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Enter code or link',
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 17,
            height: 1.25,
            letterSpacing: -0.15,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Paste a scholarship code or link.',
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13,
                color: context.adapt(Color(0xFF404942)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _manualInputController,
              decoration: InputDecoration(
                hintText: 'Scholarship code or link',
                hintStyle: AppTypography.style(
                  AppTextRole.placeholder,
                  fontSize: 12.5,
                  color: context.adapt(Colors.black38),
                  height: 1.4,
                  letterSpacing: 0,
                ),
                filled: true,
                fillColor: context.adapt(Color(0xFFF4F3F8)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.adapt(Color(0xFF0F4D2E)),
              foregroundColor: context.adapt(Colors.white),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              final text = _manualInputController.text.trim();
              Navigator.of(dialogCtx).pop();
              if (text.isNotEmpty) {
                _handlePayload(text);
              }
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }
}
