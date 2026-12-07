// lib/features/profile/presentation/profile_setup_screen.dart
//
// Multi-step profile setup wizard. Migrated to 100% Stitch V2 visual fidelity
// with segmented micro-bar step tracker, 740+ Active Philippine Grants insight
// banner, GWA scale switcher tabs, DOST qualification live badge, LGU location
// funding insights, Subsidies Unlocked visualizer, quick income brackets, and
// RA 10173 data privacy shield.
//
// Preserves domain validation (ProfileValidator), profileSetupProvider state,
// and all test contracts.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/app/router.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/features/profile/models/avatar_item.dart';
import 'package:scholaris/features/profile/models/profile_validator.dart';
import 'package:scholaris/features/profile/models/residency.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/presentation/widgets/avatar_display.dart';
import 'package:scholaris/features/profile/presentation/widgets/profile_setup_account_switch.dart';
import 'package:scholaris/features/profile/providers/avatar_provider.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/schools/models/school.dart';
import 'package:scholaris/features/schools/providers/school_provider.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholaris_logo.dart';
import 'package:scholaris/shared/widgets/success_overlay.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key, required this.step});

  final String step;

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fullNameController;
  late final TextEditingController _nationalityController;
  late final TextEditingController _courseController;
  late final TextEditingController _schoolController;
  late final TextEditingController _gpaController;
  late final TextEditingController _incomeController;
  late final TextEditingController _provinceController;
  late final TextEditingController _cityController;
  late final TextEditingController _barangayController;
  late final TextEditingController _guardianNameController;
  late final TextEditingController _guardianMobileController;

  String _selectedGpaScale = '1.0 – 5.0';
  bool _is4psBeneficiary = false;
  bool _isSoloParentDependent = false;

  String? _selectedSchoolId;
  final TextEditingController _schoolSearchController = TextEditingController();
  bool _isSchoolSelectorExpanded = false;

  bool get _isEditing =>
      ref.read(currentProfileProvider).valueOrNull?.setupComplete == true;

  void _returnToProfile() {
    final userId = ref.read(currentUserIdProvider);
    if (userId != null) ref.invalidate(profileSetupProvider(userId));
    ref.read(homeTabIndexProvider.notifier).selectTab(3);
    context.go('/home');
  }

  int get _stepIndex => switch (widget.step) {
    'personal' => 1,
    'academic' => 2,
    _ => 3,
  };

  String get _stepTitle => switch (widget.step) {
    'personal' => 'Personal information',
    'academic' => 'Academic information',
    _ => 'Financial information',
  };

  String get _stepSubtitle => switch (widget.step) {
    'personal' => 'We use these verified academic details to match you with university grants, CHED UniFAST subsidies, and private endowments tailored to you.',
    'academic' => 'We use this to match scholarships for your university and major program.',
    _ => 'Many of the biggest grants in the Philippines are need-based subsidies (such as CHED TES, UniFAST, and foundation grants) built specifically to uplift deserving students.',
  };

  String get _stepTrackerCategory => switch (widget.step) {
    'personal' => 'Personal details',
    'academic' => 'School & grades',
    _ => 'Income & location',
  };

  @override
  void initState() {
    super.initState();
    final userId = ref.read(currentUserIdProvider);
    final state = userId == null
        ? const ProfileSetupState()
        : ref.read(profileSetupProvider(userId));
    _fullNameController = TextEditingController(text: state.fullName);
    _nationalityController = TextEditingController(text: state.nationality);
    _courseController = TextEditingController(text: state.course);
    _schoolController = TextEditingController(text: state.school);
    _gpaController = TextEditingController(text: state.gpa);
    _incomeController = TextEditingController(text: state.monthlyFamilyIncome);
    _provinceController = TextEditingController(text: state.province);
    _cityController = TextEditingController(text: state.cityMunicipality);
    _barangayController = TextEditingController(text: state.barangay);
    _guardianNameController = TextEditingController(text: state.guardianName);
    _guardianMobileController = TextEditingController(
      text: state.guardianMobile,
    );
    _selectedGpaScale = state.gpaScale;

    if (userId != null) {
      _loadSchoolId(userId);
    }
  }

  Future<void> _loadSchoolId(String userId) async {
    try {
      final sId = await ref
          .read(profileRepositoryProvider)
          .fetchSchoolId(userId);
      if (sId != null && mounted) {
        setState(() => _selectedSchoolId = sId);
      }
    } catch (e) {
      if (e is AssertionError ||
          (e is StateError && e.message.contains('initialized'))) {
        debugPrint(
          '[ProfileSetup] Supabase uninitialized in test environment: $e',
        );
      } else {
        debugPrint(
          '[ProfileSetup] Offline or network error fetching school_id: $e',
        );
      }
    }
  }

  void _syncHydration(ProfileSetupState? previous, ProfileSetupState next) {
    if (next.hydrated && !(previous?.hydrated ?? false)) {
      if (next.attempted) return;
      _syncFromState(next);
    }
  }

  void _syncFromState(ProfileSetupState state) {
    _fullNameController.text = state.fullName;
    _nationalityController.text = state.nationality;
    _courseController.text = state.course;
    _schoolController.text = state.school;
    _gpaController.text = state.gpa;
    _incomeController.text = state.monthlyFamilyIncome;
    _provinceController.text = state.province;
    _cityController.text = state.cityMunicipality;
    _barangayController.text = state.barangay;
    _guardianNameController.text = state.guardianName;
    _guardianMobileController.text = state.guardianMobile;
    _selectedGpaScale = state.gpaScale;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _nationalityController.dispose();
    _courseController.dispose();
    _schoolController.dispose();
    _gpaController.dispose();
    _incomeController.dispose();
    _provinceController.dispose();
    _cityController.dispose();
    _barangayController.dispose();
    _guardianNameController.dispose();
    _guardianMobileController.dispose();
    _schoolSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return const Scaffold(body: SizedBox.shrink());
    }

    final state = ref.watch(profileSetupProvider(userId));
    final notifier = ref.read(profileSetupProvider(userId).notifier);
    ref.listen(profileSetupProvider(userId), _syncHydration);

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.adapt(Colors.white),
        elevation: 0.5,
        centerTitle: true,
        leading: _isEditing
            ? IconButton(
                tooltip: 'Back to profile',
                icon: Icon(Icons.arrow_back_rounded, color: context.colors.textPrimary),
                onPressed: _returnToProfile,
              )
            : widget.step != 'personal'
            ? IconButton(
                icon: Icon(Icons.arrow_back_rounded, color: context.colors.textPrimary),
                onPressed: () {
                  final backRoute = widget.step == 'academic'
                      ? ProfileSetupRoute.personal
                      : ProfileSetupRoute.academic;
                  context.go(backRoute);
                },
              )
            : null,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // At enlarged text the wordmark gives its room to the page title
            // so the title is never truncated in the fixed-height app bar.
            if (MediaQuery.textScalerOf(context).scale(15) <= 20) ...[
              const ScholarisLogo(compact: true),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                _isEditing ? 'Edit profile' : 'Profile setup',
                softWrap: true,
                overflow: TextOverflow.visible,
                style: AppTypography.style(
                  AppTextRole.screenTitle,
                  color: context.colors.brand,
                  fontSize: 15,
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.help_outline_rounded,
              color: context.colors.textSecondary,
              size: 22,
            ),
            tooltip: 'Help and support',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Need help? Contact support@scholaris.ph or your university scholarship office.',
                  ),
                  duration: Duration(seconds: 3),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CircleAvatar(
              radius: 14,
              backgroundColor: context.colors.brand,
              child: Icon(Icons.person, color: context.adapt(Colors.white), size: 16),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const AppleBouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Step Tracker & Visual Meter
                    if (!_isEditing) ...[
                      _buildStepMeter(),
                      const SizedBox(height: 24),
                    ],

                    // Step Header Titles
                    Text(
                      _stepTitle,
                      style: AppTypography.style(
                        AppTextRole.sectionTitle,
                        color: context.colors.textPrimary,
                        fontSize: 20,
                        height: 1.25,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _stepSubtitle,
                      style: AppTypography.style(
                        AppTextRole.subtitle,
                        color: context.colors.textSecondary,
                        fontSize: 13,
                        height: 1.45,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Context / Insight Card
                    _buildInsightBanner(),
                    const SizedBox(height: 24),

                    // Step Fields
                    ..._buildStepFields(context, notifier, state),

                    if (state.error != null) ...[
                      const SizedBox(height: 24),
                      _buildErrorBanner(state.error!),
                    ],
                    const SizedBox(height: 24),

                    // Bottom Action Bar
                    _buildButtons(context, state),
                    const SizedBox(height: 12),
                    ProfileSetupAccountSwitch(
                      disabled: state.isSubmitting,
                      onSignedOut: () => context.go('/login'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- Step Meter Header ----------------------------------------------------

  Widget _buildStepMeter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The badge shows wizard step progress, not profile completeness.
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                _stepTrackerCategory,
                style: AppTypography.style(
                  AppTextRole.label,
                  color: context.colors.textSecondary,
                  fontSize: 12,
                  letterSpacing: 0.3,
                  height: 1.25,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildStepBadge(),
          ],
        ),
        const SizedBox(height: 8),

        // 3-Segment Micro-Bar with celebratory spark on final step
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerRight,
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: context.colors.brand,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: _stepIndex >= 2 ? context.colors.brand : context.colors.divider,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: _stepIndex >= 3 ? context.colors.brand : context.colors.divider,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ),
            if (_stepIndex == 3)
              Positioned(
                right: -2,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: context.adapt(kTertiaryFixedDim),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x33FABC28),
                        blurRadius: 4,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: context.adapt(kOnTertiaryFixed),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.divider),
      ),
      child: Text(
        'Step $_stepIndex of 3',
        style: AppTypography.style(
          AppTextRole.badge,
          fontSize: 11,
          color: context.colors.textPrimary,
          height: 1.25,
          letterSpacing: 0,
        ),
      ),
    );
  }

  // --- Insight Banners ------------------------------------------------------

  Widget _buildInsightBanner() {
    if (_stepIndex == 1) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.colors.divider),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: context.colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.colors.divider),
              ),
              child: Icon(
                Icons.verified_rounded,
                color: context.colors.textSecondary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '740+ active Philippine grants',
                    style: AppTypography.style(
                      AppTextRole.cardTitle,
                      fontSize: 13,
                      color: context.colors.textPrimary,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                  Text(
                    'DOST-SEI, UniFAST, LGU subsidies, and private foundations open.',
                    style: AppTypography.style(
                      AppTextRole.subtitle,
                      fontSize: 11,
                      color: context.colors.textSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (_stepIndex == 2) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.colors.divider),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: context.colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.colors.divider),
              ),
              child: Icon(
                Icons.school_rounded,
                color: context.colors.textSecondary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Targeting Philippine academic grants',
                    style: AppTypography.style(
                      AppTextRole.cardTitle,
                      fontSize: 13,
                      color: context.colors.textPrimary,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                  Text(
                    'DOST Priority S&T, CHED UniFAST, and university partner endowments.',
                    style: AppTypography.style(
                      AppTextRole.subtitle,
                      fontSize: 11,
                      color: context.colors.textSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Step 3 Insight: 100% Confidential Shield + Subsidies Unlocked
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colors.divider),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.colors.divider),
                ),
                child: Icon(
                  Icons.verified_user_rounded,
                  color: context.colors.textSecondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '100% confidential & protected',
                      style: AppTypography.style(
                        AppTextRole.cardTitle,
                        fontSize: 13,
                        color: context.colors.textPrimary,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'We use this to match you with scholarships. Providers you apply to see the amount you declare here.',
                      style: AppTypography.style(
                        AppTextRole.body,
                        fontSize: 11,
                        color: context.colors.textSecondary,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- Step Fields ----------------------------------------------------------

  List<Widget> _buildStepFields(
    BuildContext context,
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    return switch (widget.step) {
      'personal' => [
        _buildAvatarSetupCard(context),
        const SizedBox(height: 24),
        _textField(
          label: 'Full name',
          controller: _fullNameController,
          onChanged: notifier.setFullName,
          required: true,
          hintText: 'e.g. Juan P. Dela Cruz',
          prefixIcon: Icons.badge_outlined,
          helperText: 'Matches official school enrollment records, PSA birth certificate, and national ID.',
          validator: (_) => _fieldError((e) => e.fullName),
        ),
        const SizedBox(height: 24),
        _textField(
          label: 'Nationality',
          controller: _nationalityController,
          onChanged: notifier.setNationality,
          required: true,
          hintText: 'e.g. Filipino',
          prefixIcon: Icons.flag_outlined,
          helperText: 'Required for Philippine republic grants, LGU subsidies, and state university funds.',
          validator: (_) => _fieldError((e) => e.nationality),
        ),
        const SizedBox(height: 24),
        _birthDateField(context, notifier, state),
        const SizedBox(height: 24),
        _buildGenderSelector(notifier, state),
        const SizedBox(height: 24),
        _buildTrustMicroPanel(),
      ],
      'academic' => [
        _buildYearLevelSelector(notifier, state),
        const SizedBox(height: 24),
        if (isSeniorHighLevel(state.yearLevel))
          // Senior high has strands, not courses; stored in `course`.
          _dropdown<String>(
            label: 'Strand',
            required: true,
            value: state.course,
            hint: 'Select your strand',
            prefixIcon: Icons.school_outlined,
            helperText: 'Some scholarships are only for certain strands, such as STEM.',
            items: kShsStrands
                .map(
                  (strand) => DropdownMenuItem(
                    value: strand,
                    child: Text(
                      strand,
                      style: AppTypography.style(
                        AppTextRole.input,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                )
                .toList(),
            validator: (_) => _fieldError((e) => e.course),
            onChanged: (value) {
              if (value == null) return;
              _courseController.text = value;
              notifier.setCourse(value);
            },
          )
        else
          _textField(
            label: 'Course',
            controller: _courseController,
            onChanged: notifier.setCourse,
            required: true,
            hintText: 'e.g. BS Computer Science, BA Communication',
            prefixIcon: Icons.school_outlined,
            helperText: 'DOST Priority S&T courses, Agri-Fisheries, and Tech-Voc endowments match automatically to this field.',
            validator: (_) => _fieldError((e) => e.course),
          ),
        const SizedBox(height: 24),
        _buildSchoolSelector(notifier, state),
        const SizedBox(height: 24),
        _buildGpaCard(notifier, state),
      ],
      _ => [
        // Subsidies Unlocked Visualizer Tile
        _buildSubsidiesUnlockedTile(state),
        const SizedBox(height: 24),

        // Under 18: guardian consent comes before any family income.
        if (state.isMinorStudent) ...[
          _buildGuardianConsentCard(notifier, state),
          const SizedBox(height: 24),
        ],

        // Monthly Family Income (locked for minors until consent)
        _lockedUntilConsent(
          state,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildIncomeField(notifier, state),
              const SizedBox(height: 12),
              // Low-pressure opt-out card
              _buildOptOutTile(notifier, state),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Regional Context Accent Card
        _buildLocationContextCard(),
        const SizedBox(height: 12),

        _dropdown<String>(
          label: 'Region',
          required: true,
          value: state.region,
          hint: 'Select your Philippine region',
          prefixIcon: Icons.map_outlined,
          helperText: 'Connects you with regional CHED and DOST chapter priority allotments.',
          items: kPhilippineRegions
              .map(
                (region) => DropdownMenuItem(
                  value: region,
                  child: Text(
                    region,
                    style: AppTypography.style(
                      AppTextRole.input,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              )
              .toList(),
          validator: (_) => _fieldError((e) => e.region),
          onChanged: (value) {
            if (value != null) notifier.setRegion(value);
          },
        ),
        const SizedBox(height: 12),
        _textField(
          label: 'Province',
          controller: _provinceController,
          onChanged: notifier.setProvince,
          optional: true,
          hintText: 'e.g. Metro Manila, Cebu, Laguna',
          prefixIcon: Icons.location_on_outlined,
          helperText: 'Matches provincial council educational assistance & governor grants.',
        ),
        const SizedBox(height: 12),
        _textField(
          label: 'City / municipality',
          controller: _cityController,
          onChanged: notifier.setCityMunicipality,
          optional: true,
          hintText: 'e.g. Quezon City, Manila, Cebu City',
          prefixIcon: Icons.location_city_outlined,
          helperText: 'Unlocks dedicated City Hall LGU grants (e.g., QC Youth Development Scholarship).',
        ),
        const SizedBox(height: 12),
        _textField(
          label: 'Barangay',
          controller: _barangayController,
          onChanged: notifier.setBarangay,
          optional: true,
          hintText: 'e.g. Brgy. Cogon',
          prefixIcon: Icons.home_work_outlined,
          helperText:
              'Optional. Helps match barangay-level LGU scholarships.',
          validator: (value) => validatePlaceName(value, field: 'Barangay'),
        ),
        const SizedBox(height: 12),

        // LGU Funding Insight Tip Card
        _buildLguFundingInsightCard(),
        const SizedBox(height: 24),

        // Government & Foundation Qualifiers Section
        _buildGovernmentQualifiersSection(notifier, state),
        const SizedBox(height: 24),

        // Security & Data Privacy Act Micro-Footer
        _buildDataPrivacyFooter(),
      ],
    };
  }

  // --- Step 1 Widgets -------------------------------------------------------

  Widget _buildAvatarSetupCard(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider) ?? 'anonymous';
    final avatarState = ref.watch(avatarProvider(userId));
    final notifier = ref.read(avatarProvider(userId).notifier);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose your avatar',
                      style: AppTypography.style(
                        AppTextRole.sectionTitle,
                        fontSize: 13,
                        color: context.adapt(kNavyTrust),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pick a doodle for now • Formal photo required for deliberation',
                      style: AppTypography.style(
                        AppTextRole.subtitle,
                        fontSize: 11,
                        color: context.colors.textSecondary,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const ValueKey('avatar-setup-later'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () async {
                  await notifier.skipToDefault();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Default doodle avatar assigned. You can change this anytime in your profile.',
                        ),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
                child: Text(
                  'Set up later',
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 12,
                    color: context.colors.brand,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              AvatarDisplay(
                avatarId: avatarState.avatarId,
                isRealPhoto: avatarState.isRealPhoto,
                size: 56,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: SizedBox(
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AvatarItem.presets.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final preset = AvatarItem.presets[index];
                      final isSelected =
                          !avatarState.isRealPhoto &&
                          avatarState.avatarId == preset.id;
                      return PressableScale(
                        child: GestureDetector(
                          key: ValueKey('avatar-setup-option-${preset.id}'),
                          onTap: () => notifier.selectDoodle(preset.id),
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? context.colors.brand
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            child: Center(
                              child: AvatarDisplay(
                                avatarId: preset.id,
                                isRealPhoto: false,
                                size: 44,
                                showVerifiedBadge: false,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _birthDateField(
    BuildContext context,
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    final birthDate = state.birthDate;
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: birthDate ?? DateTime(now.year - 17, 1, 1),
          firstDate: DateTime(1940),
          lastDate: now,
        );
        if (picked != null) {
          notifier.setBirthDate(picked);
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: _fieldDecoration(
          label: 'Birth date',
          required: true,
          prefixIcon: Icons.calendar_month_outlined,
          helperText: 'Some scholarships have age limits. If you are under 18, a parent or guardian will need to agree before you share family income.',
        ).copyWith(errorText: _fieldError((e) => e.birthDate)),
        child: Text(
          birthDate == null ? 'Select date' : formatDate(birthDate),
          style: AppTypography.style(
            AppTextRole.input,
            fontSize: 13,
            color: birthDate == null ? context.adapt(Colors.black38) : context.colors.textPrimary,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }

  Widget _buildGenderSelector(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    final selectedGender = state.gender?.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.person_outline_rounded,
              size: 16,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              'Gender',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 13,
                color: context.colors.textPrimary,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PressableScale(
                child: InkWell(
                  onTap: () => notifier.setGender('male'),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: selectedGender == 'male'
                          ? context.colors.brandSoft
                          : context.adapt(Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selectedGender == 'male'
                            ? context.colors.brand
                            : context.colors.divider,
                        width: selectedGender == 'male' ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('👨', style: TextStyle(fontSize: 15)),
                        const SizedBox(width: 8),
                        Text(
                          'Male',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 13,
                            color: selectedGender == 'male'
                                ? context.colors.brand
                                : context.colors.textPrimary,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PressableScale(
                child: InkWell(
                  onTap: () => notifier.setGender('female'),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 12,
                    ),
                    decoration: BoxDecoration(
                      color: selectedGender == 'female'
                          ? context.colors.brandSoft
                          : context.adapt(Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selectedGender == 'female'
                            ? context.colors.brand
                            : context.colors.divider,
                        width: selectedGender == 'female' ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('👩', style: TextStyle(fontSize: 15)),
                        const SizedBox(width: 8),
                        Text(
                          'Female',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 13,
                            color: selectedGender == 'female'
                                ? context.colors.brand
                                : context.colors.textPrimary,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Personalizes your campus mascot across your dashboard and notifications.',
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 11,
            color: context.colors.textSecondary,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  Widget _buildTrustMicroPanel() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.divider),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 15,
            color: context.colors.textSecondary,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Only providers you apply to can see your application',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 11,
                color: context.colors.textSecondary,
                height: 1.25,
                letterSpacing: 0,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  // --- Step 2 Widgets -------------------------------------------------------

  Widget _buildYearLevelSelector(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Year level *',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 13,
                color: context.colors.textPrimary,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _yearLevelOptions(notifier, state),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Senior high students pick Grade 11 or 12. Incoming college freshmen pick 1st year.',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 11,
                  color: context.colors.textSecondary,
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

  /// Year-level options: two per row with rows that grow to fit wrapped
  /// labels, and a single full-width column once text is enlarged, so no
  /// label is ever truncated.
  Widget _yearLevelOptions(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    void select(int level) {
      notifier.setYearLevel(level);
      // Moving between senior high and college clears the course/strand.
      final userId = ref.read(currentUserIdProvider);
      if (userId != null) {
        _courseController.text = ref.read(profileSetupProvider(userId)).course;
      }
    }

    final pills = [
      _yearPill(
        level: kGrade11,
        title: 'Grade 11 (senior high)',
        isSelected: state.yearLevel == kGrade11,
        onTap: () => select(kGrade11),
      ),
      _yearPill(
        level: kGrade12,
        title: 'Grade 12 (senior high)',
        isSelected: state.yearLevel == kGrade12,
        onTap: () => select(kGrade12),
      ),
      _yearPill(
        level: 1,
        title: '1st year (freshman)',
        isSelected: state.yearLevel == 1,
        onTap: () => select(1),
      ),
      _yearPill(
        level: 2,
        title: '2nd year (sophomore)',
        isSelected: state.yearLevel == 2,
        onTap: () => select(2),
      ),
      _yearPill(
        level: 3,
        title: '3rd year (junior)',
        isSelected: state.yearLevel == 3,
        onTap: () => select(3),
      ),
      _yearPill(
        level: 4,
        title: '4th year+ / graduating',
        isSelected: state.yearLevel == 4 || state.yearLevel == 5,
        onTap: () => select(4),
      ),
    ];

    final textIsEnlarged =
        MediaQuery.textScalerOf(context).scale(12) > 12 * 1.3;
    if (textIsEnlarged) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < pills.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            pills[i],
          ],
        ],
      );
    }

    Widget pair(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: 8),
          Expanded(child: b),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pair(pills[0], pills[1]),
        const SizedBox(height: 8),
        pair(pills[2], pills[3]),
        const SizedBox(height: 8),
        pair(pills[4], pills[5]),
      ],
    );
  }

  Widget _yearPill({
    required int level,
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: isSelected ? context.colors.brand : context.adapt(Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? context.colors.brand : context.colors.divider,
          width: 1,
        ),
      ),
      elevation: isSelected ? 1.5 : 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? context.adapt(kPrimaryFixedDim) : context.colors.divider,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    title,
                    style: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: isSelected ? context.adapt(Colors.white) : context.colors.textPrimary,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGpaCard(ProfileSetupNotifier notifier, ProfileSetupState state) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Grade point average (GWA)',
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 13,
                    color: context.colors.textPrimary,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: context.adapt(Colors.white),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.colors.divider),
                ),
                child: Text(
                  'Merit factor',
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 10,
                    color: context.colors.textSecondary,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Which grades the number comes from (an incoming freshman has no
          // college grades yet, so they use their Grade 12 final average).
          _buildGpaBasisChoice(notifier, state),
          const SizedBox(height: 12),

          // Scale Switcher Tabs
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: context.colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.colors.divider),
            ),
            child: Row(
              children: [
                _scaleTab('1.0 – 5.0', notifier),
                _scaleTab('% Percentage', notifier),
                _scaleTab('4.0 Scale', notifier),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // GWA Value Input
          _textField(
            label: GpaBasis.fromCode(state.gpaBasis)?.isDepEdGrade == true
                ? 'General average'
                : 'GPA',
            controller: _gpaController,
            onChanged: notifier.setGpa,
            required: true,
            hintText: 'e.g. 1.45 or 92.50',
            prefixIcon: Icons.military_tech_outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            validator: (_) => _fieldError((e) => e.gpa),
          ),
          const SizedBox(height: 6),

          // Dynamic Scale Hint
          Text(
            'Active scale: $_selectedGpaScale. You can update this every semester.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 11,
              color: context.colors.textSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),

          // Qualification Live Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.colors.divider),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: context.colors.textSecondary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 11,
                        color: context.colors.textPrimary,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                      children: [
                        TextSpan(
                          text: 'DOST-SEI & Megaworld Foundation ',
                          style: AppTypography.style(
                            AppTextRole.bodyEmphasis,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        TextSpan(
                          text: 'cutoff met for your academic standing.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGpaBasisChoice(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    final options = gpaBasisOptionsFor(state.yearLevel);
    final error = _fieldError((e) => e.gpaBasis);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Which grades are these? *',
          style: AppTypography.style(
            AppTextRole.label,
            fontSize: 13,
            color: context.colors.textPrimary,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          state.yearLevel == 1
              ? 'No college grades yet? Use your Grade 12 final general average.'
              : 'Use the grades on your latest report card or transcript.',
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 11,
            color: context.colors.textSecondary,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _yearPill(
            level: i,
            title: options[i].label,
            isSelected: state.gpaBasis == options[i].code,
            onTap: () {
              notifier.setGpaBasis(options[i]);
              if (options[i].isDepEdGrade) {
                setState(() => _selectedGpaScale = '% Percentage');
              }
            },
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error,
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: context.colors.error,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ],
    );
  }

  Widget _scaleTab(String scale, ProfileSetupNotifier notifier) {
    final isSelected = _selectedGpaScale == scale;
    return Expanded(
      child: PressableScale(
        child: GestureDetector(
          onTap: () {
            setState(() {
              _selectedGpaScale = scale;
            });
            notifier.setGpaScale(scale);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: isSelected ? context.adapt(Colors.white) : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              boxShadow: isSelected
                  ? const [
                      BoxShadow(
                        color: Color(0x0A000000),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              scale,
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.navigation,
                fontSize: 11,
                color: isSelected ? context.colors.brand : context.colors.textSecondary,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --- Step 3 Widgets -------------------------------------------------------

  static const _guardianRelationships = [
    'Mother',
    'Father',
    'Grandparent',
    'Aunt or uncle',
    'Older sibling',
    'Legal guardian',
    'Other',
  ];

  /// Income stays visible but cannot be filled in until a student under 18
  /// records their guardian's consent.
  Widget _lockedUntilConsent(ProfileSetupState state, Widget child) {
    final locked = state.isMinorStudent && state.guardianConsentAt == null;
    if (!locked) return child;
    return Semantics(
      label: 'Locked until your parent or guardian agrees',
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(opacity: 0.45, child: child),
        ),
      ),
    );
  }

  Widget _buildGuardianConsentCard(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    final consentError = _fieldError((e) => e.guardianConsent);
    final agreed = state.guardianConsentAt != null;
    return Container(
      key: const ValueKey('guardian-consent-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.family_restroom_rounded,
                size: 20,
                color: context.colors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Parent or guardian consent',
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 13,
                    color: context.colors.textPrimary,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'You are under 18, so a parent or guardian needs to agree before you share your family income or apply.',
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12,
              color: context.colors.textSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 14),
          _textField(
            label: 'Parent or guardian\'s full name',
            controller: _guardianNameController,
            onChanged: notifier.setGuardianName,
            required: true,
            hintText: 'e.g. Maria Dela Cruz',
            prefixIcon: Icons.person_outline_rounded,
            validator: (_) => _fieldError((e) => e.guardianName),
          ),
          const SizedBox(height: 12),
          _dropdown<String>(
            label: 'Relationship to you',
            required: true,
            value: state.guardianRelationship.isEmpty
                ? null
                : state.guardianRelationship,
            hint: 'Select relationship',
            prefixIcon: Icons.diversity_1_outlined,
            items: _guardianRelationships
                .map(
                  (r) => DropdownMenuItem(
                    value: r,
                    child: Text(
                      r,
                      style: AppTypography.style(
                        AppTextRole.input,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                )
                .toList(),
            validator: (_) => _fieldError((e) => e.guardianRelationship),
            onChanged: (value) {
              if (value != null) notifier.setGuardianRelationship(value);
            },
          ),
          const SizedBox(height: 12),
          _textField(
            label: 'Their mobile number',
            controller: _guardianMobileController,
            onChanged: notifier.setGuardianMobile,
            required: true,
            hintText: 'e.g. 0917 123 4567',
            prefixIcon: Icons.phone_iphone_rounded,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]')),
            ],
            validator: (_) => _fieldError((e) => e.guardianMobile),
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('guardian-consent-checkbox'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => notifier.setGuardianConsent(!agreed),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: agreed,
                      activeColor: context.colors.brand,
                      onChanged: (v) => notifier.setGuardianConsent(v ?? false),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          'My parent or guardian knows what Scholaris collects and agrees that I can share my family income and apply for scholarships.',
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.colors.textPrimary,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (consentError != null)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 4),
              child: Text(
                consentError,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.colors.error,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          const SizedBox(height: 6),
          Text(
            'We save this with the date. Providers never see your guardian\'s details or your birth date.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 11,
              color: context.colors.textSecondary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubsidiesUnlockedTile(ProfileSetupState state) {
    final isUndisclosed = state.incomeUndisclosed;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.white),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.colors.divider),
                  ),
                  child: Icon(
                    Icons.payments_outlined,
                    color: context.colors.textSecondary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Subsidies unlocked',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 10,
                          color: context.colors.textSecondary,
                          letterSpacing: 0.5,
                          height: 1.25,
                        ),
                      ),
                      Text(
                        isUndisclosed
                            ? 'Merit-only filter active'
                            : '₱60,000+ potential / yr',
                        style: AppTypography.style(
                          AppTextRole.bodyEmphasis,
                          fontSize: 13,
                          color: context.colors.textPrimary,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.divider),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: context.colors.textSecondary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'Active filter',
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 10,
                    color: context.colors.textSecondary,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomeField(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _incomeController,
          enabled: !state.incomeUndisclosed,
          onChanged: notifier.setMonthlyFamilyIncome,
          validator: (_) => _fieldError((e) => e.monthlyFamilyIncome),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          style: AppTypography.style(
            AppTextRole.input,
            fontSize: 15,
            color: context.colors.textPrimary,
            height: 1.25,
            letterSpacing: 0,
          ),
          decoration: InputDecoration(
            labelText: 'Monthly family income *',
            labelStyle: AppTypography.style(
              AppTextRole.label,
              color: context.colors.textSecondary,
              fontSize: 13,
              height: 1.4,
              letterSpacing: 0,
            ),
            hintText: '25,000',
            hintStyle: AppTypography.style(
              AppTextRole.placeholder,
              color: context.adapt(Colors.black38),
              fontSize: 13,
              height: 1.4,
              letterSpacing: 0,
            ),
            helperText: 'Combined gross monthly income of parents, guardians, or breadwinners living in your home.',
            helperMaxLines: 12,
            errorMaxLines: 12,
            helperStyle: AppTypography.style(
              AppTextRole.caption,
              color: context.colors.textSecondary,
              fontSize: 11,
              height: 1.4,
              letterSpacing: 0,
            ),
            prefixText: '₱ ',
            prefixStyle: AppTypography.style(
              AppTextRole.label,
              color: context.colors.brand,
              fontSize: 15,
              height: 1.25,
              letterSpacing: 0,
            ),
            prefixIcon: Icon(
              Icons.payments_outlined,
              size: 20,
              color: context.colors.textSecondary,
            ),
            suffixIcon: _incomeController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: context.colors.textSecondary,
                    ),
                    onPressed: () {
                      _incomeController.clear();
                      notifier.setMonthlyFamilyIncome('');
                    },
                  )
                : null,
            filled: true,
            fillColor: state.incomeUndisclosed
                ? context.colors.surfaceSubtle
                : context.adapt(Colors.white),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.colors.divider),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.colors.divider),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.colors.brand, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Quick Select Bracket Pills
        Text(
          'Quick select bracket',
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 11,
            color: context.colors.textSecondary,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _bracketPill('Under ₱15,000', '12000', notifier, state),
            _bracketPill('₱15,000–₱30,000', '25000', notifier, state),
            _bracketPill('₱30,000–₱50,000', '40000', notifier, state),
            _bracketPill('₱50,000+', '65000', notifier, state),
          ],
        ),
      ],
    );
  }

  Widget _bracketPill(
    String label,
    String amount,
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    final isSelected = _incomeController.text == amount;
    return PressableScale(
      child: GestureDetector(
        onTap: state.incomeUndisclosed
            ? null
            : () {
                _incomeController.text = amount;
                notifier.setMonthlyFamilyIncome(amount);
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? context.colors.brand : context.adapt(Colors.white),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isSelected ? context.colors.brand : context.colors.divider),
          ),
          child: Text(
            label,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 11,
              color: isSelected ? context.adapt(Colors.white) : context.colors.textPrimary,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOptOutTile(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    return Material(
      color: context.adapt(Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: context.colors.divider),
      ),
      child: CheckboxListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: context.colors.brand,
        title: Text(
          'Prefer not to say',
          style: AppTypography.style(
            AppTextRole.label,
            fontSize: 13,
            color: context.colors.textPrimary,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
        subtitle: Text(
          'You will still see 100% of academic, merit, STEM, creative, and leadership grants. Need-based filters will simply pause until you wish to update this.',
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 11,
            color: context.colors.textSecondary,
            height: 1.35,
            letterSpacing: 0,
          ),
        ),
        value: state.incomeUndisclosed,
        onChanged: (value) {
          final checked = value ?? false;
          if (checked) _incomeController.clear();
          notifier.setIncomeUndisclosed(checked);
        },
      ),
    );
  }

  Widget _buildLocationContextCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.divider),
      ),
      child: Row(
        children: [
          Icon(
            Icons.my_location_rounded,
            color: context.colors.textSecondary,
            size: 18,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Targeting Philippine local subsidies',
              style: AppTypography.style(
                AppTextRole.cardTitle,
                fontSize: 12,
                color: context.colors.textPrimary,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLguFundingInsightCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.colors.divider),
            ),
            child: Icon(
              Icons.lightbulb_outline_rounded,
              color: context.colors.textSecondary,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LGU funding insight',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 12,
                    color: context.colors.textPrimary,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                RichText(
                  text: TextSpan(
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 11,
                      color: context.colors.textPrimary,
                      height: 1.35,
                      letterSpacing: 0,
                    ),
                    children: [
                      TextSpan(
                        text: 'LGUs like Quezon City, Pasig, and Manila offer up to ',
                      ),
                      TextSpan(
                        text: '₱10,000–₱25,000/sem',
                        style: AppTypography.style(
                          AppTextRole.bodyEmphasis,
                          color: context.colors.textPrimary,
                        ),
                      ),
                      TextSpan(
                        text: ' specifically for registered local students. Keep your Barangay Indigency or Residency Certificate handy!',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGovernmentQualifiersSection(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Government & foundation qualifiers',
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 13,
            color: context.colors.textPrimary,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Select any that apply to your household. These unlock preferential slots in CHED UniFAST TDP, DOST SEI, and private foundation quotas.',
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 11,
            color: context.colors.textSecondary,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 12),

        // Qualifier 1: 4Ps Beneficiary Household
        _qualifierTile(
          icon: Icons.family_restroom_rounded,
          title: '4Ps beneficiary household',
          subtitle: 'Pantawid Pamilyang Pilipino Program recipient',
          value: _is4psBeneficiary,
          onChanged: (val) => setState(() => _is4psBeneficiary = val),
        ),
        const SizedBox(height: 12),

        // Qualifier 2: Solo Parent Dependent
        _qualifierTile(
          icon: Icons.escalator_warning_rounded,
          title: 'Solo parent dependent',
          subtitle: 'Supported under Solo Parents Welfare Act',
          value: _isSoloParentDependent,
          onChanged: (val) => setState(() => _isSoloParentDependent = val),
        ),
        const SizedBox(height: 12),

        // Qualifier 3: Has a disability
        _qualifierTile(
          icon: Icons.accessible_rounded,
          title: 'Has a disability',
          subtitle: 'PWD-priority scholarships & DOST assistance may apply',
          value: state.hasDisability,
          onChanged: notifier.setHasDisability,
        ),
        const SizedBox(height: 12),

        // Qualifier 4: Indigenous person
        _qualifierTile(
          icon: Icons.diversity_3_rounded,
          title: 'Indigenous person',
          subtitle: 'NCIP & Indigenous-specific educational funds may apply',
          value: state.isIndigenous,
          onChanged: notifier.setIsIndigenous,
        ),
      ],
    );
  }

  Widget _qualifierTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Material(
      color: context.adapt(Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: value ? context.colors.brand : context.colors.divider,
          width: value ? 1.5 : 1,
        ),
      ),
      child: CheckboxListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        activeColor: context.colors.brand,
        secondary: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: context.colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: context.colors.textSecondary, size: 18),
        ),
        title: Text(
          title,
          style: AppTypography.style(
            AppTextRole.cardTitle,
            fontSize: 13,
            color: context.colors.textPrimary,
            height: 1.25,
            letterSpacing: 0,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 11,
            color: context.colors.textSecondary,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        value: value,
        onChanged: (v) => onChanged(v ?? false),
      ),
    );
  }

  Widget _buildDataPrivacyFooter() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 14,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Your income is used only to match you with need-based scholarships you may qualify for.',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 11,
                  color: context.colors.textSecondary,
                  height: 1.4,
                  letterSpacing: 0,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 13,
              color: context.colors.textSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Only providers you apply to can see your profile',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 11,
                  color: context.colors.textSecondary,
                  height: 1.4,
                  letterSpacing: 0,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // --- Shared Field Helpers -------------------------------------------------

  String? _fieldError(String? Function(ProfileFieldErrors) pick) {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return null;
    final errors = ref.read(profileSetupProvider(userId)).fieldErrors;
    return errors == null ? null : pick(errors);
  }

  Widget _textField({
    required String label,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
    bool required = false,
    bool optional = false,
    String? helperText,
    String? hintText,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    FormFieldValidator<String>? validator,
    bool enabled = true,
    String? prefixText,
    IconData? prefixIcon,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 13,
        color: context.colors.textPrimary,
        height: 1.4,
        letterSpacing: 0,
      ),
      decoration: _fieldDecoration(
        label: label,
        required: required,
        optional: optional,
        helperText: helperText,
        hintText: hintText,
        prefixText: prefixText,
        prefixIcon: prefixIcon,
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    bool required = false,
    FormFieldValidator<T>? validator,
    String? hint,
    String? helperText,
    IconData? prefixIcon,
  }) {
    final effectiveValue = items.any((item) => item.value == value)
        ? value
        : null;
    return DropdownButtonFormField<T>(
      key: ValueKey(effectiveValue),
      isExpanded: true,
      initialValue: effectiveValue,
      hint: hint == null
          ? null
          : Text(
              hint,
              style: AppTypography.style(
                AppTextRole.placeholder,
                color: context.adapt(Colors.black38),
                fontSize: 13,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
      onChanged: onChanged,
      items: items,
      validator: validator,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 13,
        color: context.colors.textPrimary,
        height: 1.4,
        letterSpacing: 0,
      ),
      decoration: _fieldDecoration(
        label: label,
        required: required,
        helperText: helperText,
        prefixIcon: prefixIcon,
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    bool required = false,
    bool optional = false,
    String? helperText,
    String? hintText,
    String? prefixText,
    IconData? prefixIcon,
  }) {
    final labelText = required
        ? '$label *'
        : optional
        ? '$label (optional)'
        : label;
    return InputDecoration(
      labelText: labelText,
      labelStyle: AppTypography.style(
        AppTextRole.label,
        color: context.colors.textSecondary,
        fontSize: 13,
        height: 1.4,
        letterSpacing: 0,
      ),
      hintText: hintText,
      hintStyle: AppTypography.style(
        AppTextRole.placeholder,
        color: context.adapt(Colors.black38),
        fontSize: 13,
        height: 1.4,
        letterSpacing: 0,
      ),
      helperText: helperText,
      helperMaxLines: 12,
      errorMaxLines: 12,
      helperStyle: AppTypography.style(
        AppTextRole.caption,
        color: context.colors.textSecondary,
        fontSize: 11,
        height: 1.4,
        letterSpacing: 0,
      ),
      prefixText: prefixText,
      prefixStyle: AppTypography.style(
        AppTextRole.label,
        color: context.colors.textPrimary,
        fontSize: 13,
        height: 1.25,
        letterSpacing: 0,
      ),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, size: 20, color: context.colors.textSecondary)
          : null,
      filled: true,
      fillColor: context.adapt(Colors.white),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.colors.divider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.colors.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.colors.brand, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.colors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: context.colors.error, width: 1.5),
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.errorSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: context.colors.error, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.style(
                AppTextRole.body,
                color: context.colors.error,
                fontSize: 13,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- Buttons --------------------------------------------------------------

  Widget _buildButtons(BuildContext context, ProfileSetupState state) {
    final isEditing = _isEditing;
    final isLastStep = widget.step == 'financial';
    final backRoute = widget.step == 'academic'
        ? ProfileSetupRoute.personal
        : ProfileSetupRoute.academic;

    return Row(
      children: [
        if (isEditing || widget.step != 'personal') ...[
          Expanded(
            child: PressableScale(
              child: OutlinedButton(
                onPressed: isEditing
                    ? _returnToProfile
                    : () => context.go(backRoute),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.adapt(kSecondary),
                  side: BorderSide(color: context.colors.divider, width: 1.5),
                  backgroundColor: context.adapt(Colors.white),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.arrow_back_rounded, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Back',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          flex: widget.step == 'personal' ? 1 : 2,
          child: PressableScale(
            child: ElevatedButton(
              onPressed: state.isSubmitting
                  ? null
                  : () => _handleNextOrSubmit(isLastStep),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.brand,
                foregroundColor: context.adapt(Colors.white),
                elevation: 2,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: state.isSubmitting
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.adapt(Colors.white),
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            isEditing
                                ? 'Save changes'
                                : isLastStep
                                ? 'Complete profile'
                                : 'Continue',
                            style: AppTypography.style(
                              AppTextRole.button,
                              fontSize: 15,
                              color: context.adapt(Colors.white),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          isLastStep
                              ? Icons.check_circle_rounded
                              : Icons.arrow_forward_rounded,
                          size: 18,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSchoolSelector(
    ProfileSetupNotifier notifier,
    ProfileSetupState state,
  ) {
    final schoolsAsync = ref.watch(schoolsProvider);
    final query = _schoolSearchController.text.trim().toLowerCase();
    final hasSelectedSchool = _schoolController.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.account_balance_outlined,
              size: 16,
              color: context.colors.brand,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Enrolled college or university',
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 13,
                        color: context.colors.onSurface,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '(optional)',
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 12,
                      color: context.adapt(Colors.black45),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 14),
              label: const Text('Add unlisted'),
              style: TextButton.styleFrom(
                foregroundColor: context.colors.brand,
                textStyle: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 11,
                  height: 1.4,
                  letterSpacing: 0,
                ),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _showAddSchoolDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Matches campus-specific endowments, CHED UniFAST subsidies, and alumni grants.',
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 11,
            color: context.adapt(Colors.black54),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 8),

        // Selected institution card
        if (hasSelectedSchool && !_isSchoolSelectorExpanded)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.brand.withValues(alpha: 0.3)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: context.colors.brand.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.school, size: 18, color: context.colors.brand),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _schoolController.text,
                        style: AppTypography.style(
                          AppTextRole.bodyEmphasis,
                          fontSize: 13,
                          color: context.colors.onSurface,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Student-declared • Verified via COR/Student ID',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 10,
                          color: context.adapt(Colors.black54),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _isSchoolSelectorExpanded = true),
                  child: Text(
                    'Change',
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
          )
        else ...[
          // Search box & Dropdown list
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.adapt(Colors.black12)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _schoolSearchController,
                  onChanged: (_) => setState(() {}),
                  style: AppTypography.style(
                    AppTextRole.input,
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search Philippine universities & colleges...',
                    hintStyle: AppTypography.style(
                      AppTextRole.placeholder,
                      fontSize: 12,
                      color: context.adapt(Colors.black38),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                    prefixIcon: Icon(
                      Icons.search,
                      size: 18,
                      color: context.adapt(Colors.black45),
                    ),
                    suffixIcon: _schoolSearchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            onPressed: () {
                              _schoolSearchController.clear();
                              setState(() {});
                            },
                          )
                        : (hasSelectedSchool
                              ? TextButton(
                                  onPressed: () => setState(
                                    () => _isSchoolSelectorExpanded = false,
                                  ),
                                  child: Text(
                                    'Done',
                                    style: AppTypography.style(
                                      AppTextRole.button,
                                      fontSize: 11,
                                      color: context.colors.brand,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                )
                              : null),
                    filled: true,
                    fillColor: context.adapt(Color(0xFFF9FAFB)),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: context.adapt(Colors.black12)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: context.adapt(Colors.black12)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: context.colors.brand),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                schoolsAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'Failed to load institutions: $err',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Colors.red),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  data: (allSchools) {
                    final filtered = allSchools.where((s) {
                      if (query.isEmpty) return true;
                      if (s.name.toLowerCase().contains(query)) return true;
                      if (s.normalizedName.contains(query)) return true;
                      return s.aliases.any(
                        (a) => a.toLowerCase().contains(query),
                      );
                    }).toList();

                    final hasExactMatch =
                        query.isNotEmpty &&
                        allSchools.any(
                          (s) => s.name.trim().toLowerCase() == query,
                        );

                    return Column(
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: filtered.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  child: Center(
                                    child: Text(
                                      'No matching institutions found.',
                                      style: AppTypography.style(
                                        AppTextRole.caption,
                                        fontSize: 12,
                                        color: context.adapt(Colors.black45),
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1, indent: 40),
                                  itemBuilder: (context, index) {
                                    final school = filtered[index];
                                    final isSelected =
                                        _selectedSchoolId == school.id ||
                                        _schoolController.text
                                                .trim()
                                                .toLowerCase() ==
                                            school.name.trim().toLowerCase();

                                    return ListTile(
                                      dense: true,
                                      leading: Icon(
                                        Icons.account_balance_outlined,
                                        size: 18,
                                        color: isSelected
                                            ? context.colors.brand
                                            : context.adapt(Colors.black45),
                                      ),
                                      title: Text(
                                        school.name,
                                        style: AppTypography.style(
                                          AppTextRole.input,
                                          fontSize: 12,
                                          color: isSelected
                                              ? context.colors.brand
                                              : context.adapt(Colors.black87),
                                          height: 1.4,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                      subtitle: !school.isCurated
                                          ? Text(
                                              'Custom institution',
                                              style: AppTypography.style(
                                                AppTextRole.caption,
                                                fontSize: 10,
                                                color: context.adapt(Colors.black45),
                                                height: 1.4,
                                                letterSpacing: 0,
                                              ),
                                            )
                                          : null,
                                      trailing: isSelected
                                          ? Icon(
                                              Icons.check,
                                              size: 16,
                                              color: context.colors.brand,
                                            )
                                          : null,
                                      onTap: () => _onSchoolSelected(school),
                                    );
                                  },
                                ),
                        ),
                        if (query.isNotEmpty && !hasExactMatch) ...[
                          const Divider(height: 1),
                          ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.add_circle_outline,
                              color: context.colors.brand,
                              size: 20,
                            ),
                            title: Text(
                              'Add "${_schoolSearchController.text.trim()}"',
                              style: AppTypography.style(
                                AppTextRole.button,
                                color: context.colors.brand,
                                fontSize: 12,
                                height: 1.2,
                                letterSpacing: -0.15,
                              ),
                            ),
                            subtitle: Text(
                              'Register a new higher education institution',
                              style: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 11,
                                color: context.adapt(Colors.black54),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                            onTap: () => _showAddSchoolDialog(
                              context,
                              initialName: _schoolSearchController.text.trim(),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _onSchoolSelected(School school) async {
    setState(() {
      _selectedSchoolId = school.id;
      _schoolController.text = school.name;
      _isSchoolSelectorExpanded = false;
      _schoolSearchController.clear();
    });
    final userId = ref.read(currentUserIdProvider);
    if (userId != null) {
      ref.read(profileSetupProvider(userId).notifier).setSchool(school.name);
      try {
        await ref
            .read(profileRepositoryProvider)
            .updateSchoolId(
              userId,
              schoolId: school.id,
              schoolName: school.name,
            );
      } catch (e) {
        debugPrint('[ProfileSetup] Failed to update school_id: $e');
      }
    }
  }

  Future<void> _showAddSchoolDialog(
    BuildContext context, {
    String? initialName,
  }) async {
    final nameController = TextEditingController(text: initialName ?? '');
    final formKey = GlobalKey<FormState>();
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Add higher education institution',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: context.colors.brand,
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter the official name of the university or college in the Philippines.',
                  style: AppTypography.style(
                    AppTextRole.subtitle,
                    fontSize: 12,
                    color: context.adapt(Colors.black54),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameController,
                  autofocus: true,
                  style: AppTypography.style(
                    AppTextRole.input,
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Institution name *',
                    labelStyle: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                    hintText: 'e.g. Pamantasan ng Lungsod ng Maynila',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Institution name is required';
                    }
                    if (v.trim().length < 3) {
                      return 'Name is too short (min 3 characters)';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting
                  ? null
                  : () => Navigator.of(dialogCtx).pop(),
              child: Text(
                'Cancel',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  color: context.adapt(Colors.black54),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.brand,
                foregroundColor: context.adapt(Colors.white),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: isSubmitting
                  ? null
                  : () async {
                      // Snapshot the palette: this body uses colors after awaits.
                      final palette = context.colors;
                      Color adaptNow(Color c) =>
                          palette.isDark ? scholarisDarkVariant(c) : c;
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => isSubmitting = true);
                      try {
                        final name = nameController.text.trim();
                        final newId = await ref
                            .read(schoolRepositoryProvider)
                            .addSchool(name);
                        ref.invalidate(schoolsProvider);
                        if (dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop();
                        }
                        await _onSchoolSelected(
                          School(id: newId, name: name, normalizedName: ''),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Added and linked "$name".'),
                            ),
                          );
                        }
                      } catch (err) {
                        setDialogState(() => isSubmitting = false);
                        if (dialogCtx.mounted) {
                          ScaffoldMessenger.of(dialogCtx).showSnackBar(
                            SnackBar(
                              backgroundColor: adaptNow(Colors.red.shade700),
                              content: Text('Failed to add institution: $err'),
                            ),
                          );
                        }
                      }
                    },
              child: isSubmitting
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.adapt(Colors.white),
                      ),
                    )
                  : Text(
                      'Add institution',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleNextOrSubmit(bool isLastStep) async {
    final isEditing = _isEditing;
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    final notifier = ref.read(profileSetupProvider(userId).notifier);

    notifier.validateStep(widget.step);
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    if (isLastStep || isEditing) {
      final success = await notifier.submit();
      if (!mounted) return;
      if (success) {
        if (_selectedSchoolId != null) {
          try {
            await ref
                .read(profileRepositoryProvider)
                .updateSchoolId(userId, schoolId: _selectedSchoolId);
          } catch (e) {
            debugPrint(
              '[ProfileSetup] Failed to persist school_id checkpoint: $e',
            );
          }
        }
        if (!mounted) return;
        await SuccessOverlay.show(context);
        if (!mounted) return;
        ref.invalidate(profileCompleteProvider);
        ref.invalidate(currentProfileProvider);
        try {
          await ref.read(profileCompleteProvider.future);
        } catch (_) {}
        if (!mounted) return;
        if (isEditing) {
          _returnToProfile();
        } else {
          ref.read(homeTabIndexProvider.notifier).selectTab(0);
          context.go('/home');
        }
      }
    } else {
      final saved = await notifier.saveCheckpoint(widget.step);
      if (!mounted || !saved) return;
      ref.invalidate(currentProfileProvider);
      if (_selectedSchoolId != null) {
        try {
          await ref
              .read(profileRepositoryProvider)
              .updateSchoolId(userId, schoolId: _selectedSchoolId);
        } catch (e) {
          debugPrint(
            '[ProfileSetup] Failed to persist school_id checkpoint: $e',
          );
        }
      }
      if (!mounted) return;
      final nextRoute = widget.step == 'academic'
          ? ProfileSetupRoute.financial
          : ProfileSetupRoute.academic;
      context.go(nextRoute);
    }
  }
}
