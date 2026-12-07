// Student-controlled switch for Suggested Scholars. OFF by default; only
// available to students 18+ with a saved birth date (RA 10173 guard that the
// database also enforces).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../../models/portfolio_validator.dart';
import '../../models/student_profile.dart';
import '../../providers/profile_setup_provider.dart';
import '../../repositories/profile_repository.dart';

const _validator = PortfolioValidator();

class SponsorOptInCard extends ConsumerStatefulWidget {
  const SponsorOptInCard({super.key, required this.profile, this.now});

  final StudentProfile profile;

  /// Test hook for the age check.
  final DateTime? now;

  @override
  ConsumerState<SponsorOptInCard> createState() => _SponsorOptInCardState();
}

class _SponsorOptInCardState extends ConsumerState<SponsorOptInCard> {
  bool _busy = false;
  String? _error;

  Future<void> _set(bool value) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).setDiscoverableBySponsors(value);
      ref.invalidate(currentProfileProvider);
    } on SponsorDiscoverabilityException catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not update this setting. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  TextStyle _note(Color color) => AppTypography.style(
    AppTextRole.body,
    fontSize: 12.5,
    color: color,
    height: 1.4,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = widget.profile.discoverableBySponsors;
    final eligible = _validator.canOptInToSponsors(
      widget.profile.birthDate,
      now: widget.now,
    );
    // A student who is already on can always turn it off.
    final enabled = !_busy && (eligible || value);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Allow verified sponsors to discover my profile and invite me to apply',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 14.5,
                    color: colors.onSurface,
                    height: 1.35,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Switch.adaptive(value: value, onChanged: enabled ? _set : null),
            ],
          ),
          const SizedBox(height: 6),
          if (!eligible)
            Text(
              'Sponsor discovery is only available to students 18 and older '
              'with a birth date saved on their profile.',
              style: _note(colors.textSupporting),
            )
          else
            Text(
              value
                  ? 'You are discoverable. You can switch this off at any time.'
                  : 'Off by default. You choose, and you can change it at any time.',
              style: _note(colors.textSupporting),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: _note(colors.error)),
            ),
        ],
      ),
    );
  }
}
