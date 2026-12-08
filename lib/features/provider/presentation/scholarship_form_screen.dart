// lib/features/provider/presentation/scholarship_form_screen.dart
//
// Dual-mode form for creating a new scholarship or editing an existing one.
// Providers configure criteria, deadlines, quotas, and special eligibility tags.

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/theme/app_motion.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/workspace_theme.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/responsive_container.dart';
import '../../profile/models/residency.dart';
import '../../scholarships/models/scholarship.dart';
import '../../schools/models/school.dart';
import '../../schools/providers/school_provider.dart';
import '../providers/provider_scholarships_provider.dart';
import '../models/provider_verification.dart';
import '../providers/provider_verification_provider.dart';

class ScholarshipFormScreen extends ConsumerStatefulWidget {
  const ScholarshipFormScreen({
    super.key,
    this.scholarshipId,
    this.initialScholarship,
  });

  final String? scholarshipId;
  final Scholarship? initialScholarship;

  bool get isEditing => scholarshipId != null || initialScholarship != null;

  @override
  ConsumerState<ScholarshipFormScreen> createState() =>
      _ScholarshipFormScreenState();
}

class _ScholarshipFormScreenState extends ConsumerState<ScholarshipFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _providerController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _minGpaController;
  late final TextEditingController _slotsController;
  late final TextEditingController _incomeController;
  late final TextEditingController _coursesController;
  late final TextEditingController _locationController;
  late final TextEditingController _citiesController;
  late final TextEditingController _barangaysController;
  late final TextEditingController _urlController;

  DateTime? _deadline;
  late Set<int> _selectedYearLevels;
  late bool _forIndigenous;
  late bool _forPwd;
  late bool _isActive;

  bool _restrictSchools = false;
  final Set<String> _selectedSchoolIds = <String>{};
  final TextEditingController _schoolFilterController = TextEditingController();

  bool _isSaving = false;

  static const _verifyFirstNote =
      'It goes live once the Scholaris team approves your provider verification.';

  /// True only when the provider's verification is loaded and not approved.
  /// Unknown (loading, offline, tests) is not treated as unverified; the
  /// database guard (migration 0046) still applies.
  bool get _knownUnverified =>
      _isKnownUnverified(ref.watch(currentUserVerificationProvider));

  static bool _isKnownUnverified(AsyncValue<ProviderVerification?> v) {
    if (!v.hasValue || v.hasError) return false;
    return v.value?.status != 'approved';
  }

  @override
  void initState() {
    super.initState();
    final init = widget.initialScholarship;

    _titleController = TextEditingController(text: init?.title ?? '');
    _providerController = TextEditingController(text: init?.provider ?? '');
    _descriptionController = TextEditingController(
      text: init?.description ?? '',
    );
    _minGpaController = TextEditingController(
      text: init != null ? init.minGpa.toString() : '2.0',
    );
    _slotsController = TextEditingController(
      text: init?.slots != null ? init!.slots.toString() : '',
    );
    _incomeController = TextEditingController(
      text: init?.maxMonthlyIncome != null
          ? init!.maxMonthlyIncome!.toStringAsFixed(0)
          : '',
    );
    _coursesController = TextEditingController(
      text: init?.requiredCourses != null
          ? init!.requiredCourses!.join(', ')
          : '',
    );
    _locationController = TextEditingController(
      text: init?.locationRestriction ?? '',
    );
    _citiesController = TextEditingController(
      text: init?.requiredCities?.join(', ') ?? '',
    );
    _barangaysController = TextEditingController(
      text: init?.requiredBarangays?.join(', ') ?? '',
    );
    _urlController = TextEditingController(text: init?.applicationUrl ?? '');

    _deadline = init?.deadline ?? DateTime.now().add(const Duration(days: 60));
    // No selection means "Any year level" (stored as null), which includes
    // senior high Grades 11-12 as well as college years 1-5.
    _selectedYearLevels = {...?init?.requiredYearLevels};
    _forIndigenous = init?.forIndigenous ?? false;
    _forPwd = init?.forPwd ?? false;
    _isActive = init?.isActive ?? true;

    if (widget.isEditing) {
      final editId = widget.scholarshipId ?? widget.initialScholarship?.id;
      if (editId != null) {
        Future.microtask(() async {
          try {
            final data = await Supabase.instance.client
                .from('scholarships')
                .select('eligible_school_ids')
                .eq('id', editId)
                .maybeSingle();
            if (data != null && mounted) {
              final list = data['eligible_school_ids'] as List<dynamic>?;
              if (list != null && list.isNotEmpty) {
                setState(() {
                  _restrictSchools = true;
                  _selectedSchoolIds.addAll(list.map((e) => e.toString()));
                });
              }
            }
          } catch (_) {}
        });
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _providerController.dispose();
    _descriptionController.dispose();
    _minGpaController.dispose();
    _slotsController.dispose();
    _incomeController.dispose();
    _coursesController.dispose();
    _locationController.dispose();
    _citiesController.dispose();
    _barangaysController.dispose();
    _urlController.dispose();
    _schoolFilterController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final initial = _deadline != null && _deadline!.isAfter(now)
        ? _deadline!
        : now.add(const Duration(days: 30));

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 3)),
      helpText: 'Select Application Deadline',
    );

    if (picked != null) {
      setState(() => _deadline = picked);
    }
  }

  String _formatDate(DateTime dt) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    if (_deadline == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an application deadline.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final coursesRaw = _coursesController.text.trim();
      final List<String> courses = coursesRaw.isEmpty
          ? <String>[]
          : coursesRaw
                .split(',')
                .map((c) => c.trim())
                .where((c) => c.isNotEmpty)
                .toList();

      final minGpa = double.tryParse(_minGpaController.text.trim()) ?? 0.0;
      final slots = int.tryParse(_slotsController.text.trim());
      final income = double.tryParse(_incomeController.text.trim());

      final yearLevelsList = _selectedYearLevels.toList()..sort();

      // An unverified provider cannot put a listing live (migration 0046).
      // Save it hidden instead of failing, and say so.
      final init = widget.initialScholarship;
      final becomesLive = widget.isEditing
          ? (init != null && !init.isActive)
          : true;
      final goesHidden =
          _isKnownUnverified(ref.read(currentUserVerificationProvider)) &&
          _isActive &&
          becomesLive;

      final payload = <String, dynamic>{
        'title': _titleController.text.trim(),
        'provider': _providerController.text.trim().isEmpty
            ? null
            : _providerController.text.trim(),
        'description': _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        'min_gpa': minGpa,
        'deadline':
            '${_deadline!.year}-${_deadline!.month.toString().padLeft(2, '0')}-${_deadline!.day.toString().padLeft(2, '0')}',
        'slots': slots,
        'max_monthly_income': income,
        'required_year_levels': yearLevelsList.isEmpty
            ? null
            : yearLevelsList,
        'required_courses': courses,
        'location_restriction': _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        // Optional residency restrictions; null means any city / barangay.
        'required_cities': cleanPlaceList(_citiesController.text.split(',')),
        'required_barangays': cleanPlaceList(
          _barangaysController.text.split(','),
        ),
        'for_indigenous': _forIndigenous,
        'for_pwd': _forPwd,
        'application_url': _urlController.text.trim().isEmpty
            ? null
            : _urlController.text.trim(),
        'is_active': goesHidden ? false : _isActive,
        'eligible_school_ids': _restrictSchools && _selectedSchoolIds.isNotEmpty
            ? _selectedSchoolIds.toList()
            : null,
      };

      final notifier = ref.read(providerScholarshipsProvider.notifier);

      if (widget.isEditing) {
        final id = widget.scholarshipId ?? widget.initialScholarship!.id;
        await notifier.updateScholarship(id, payload);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              goesHidden
                  ? 'Saved as hidden. $_verifyFirstNote'
                  : 'Scholarship updated successfully.',
            ),
          ),
        );
      } else {
        await notifier.createScholarship(payload);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              goesHidden
                  ? 'Saved as hidden. $_verifyFirstNote'
                  : 'Scholarship created successfully.',
            ),
          ),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on PublishNeedsVerificationException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(PublishNeedsVerificationException.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save this scholarship. Check your connection and try again.')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: workspaceTheme(Theme.of(context)),
    child: Builder(builder: _buildWorkspace),
  );

  Widget _buildWorkspace(BuildContext context) {
    final titleText = widget.isEditing ? 'Edit Scholarship' : 'New Scholarship';

    return Scaffold(
      backgroundColor: context.adapt(Colors.white),
      appBar: AppBar(
        title: Text(
          titleText,
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 18,
            color: context.colors.brand,
            height: 1.2,
            letterSpacing: -0.15,
          ),
        ),
        backgroundColor: context.adapt(Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.colors.brand),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ResponsiveContainer(
        child: Form(
          key: _formKey,
          child: ListView(
            physics: const AppleBouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              // Basic Information Section
              _buildSectionHeader(
                title: 'Basic Information',
                subtitle: 'Core details visible to students in discovery',
              ),
              const SizedBox(height: 12),
              _buildTextField(
                controller: _titleController,
                label: 'Scholarship Title',
                hint: 'e.g. STEM Excellence Scholarship 2026',
                required: true,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Title is required';
                  }
                  if (val.trim().length < 3) {
                    return 'Title must be at least 3 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _providerController,
                label: 'Provider / Organization Name',
                hint: 'e.g. Ayala Foundation',
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _descriptionController,
                label: 'Description',
                hint: 'Overview of the grant, benefits, and sponsor objectives...',
                maxLines: 4,
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _urlController,
                label: 'Application Link (Optional)',
                hint: 'https://organization.org/apply',
                keyboardType: TextInputType.url,
              ),

              const SizedBox(height: 28),
              // Schedule & Quota
              _buildSectionHeader(
                title: 'Deadline & Quota',
                subtitle: 'Manage urgency and available capacity',
              ),
              const SizedBox(height: 12),
              _buildDateSelector(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildTextField(
                      controller: _slotsController,
                      label: 'Available Slots',
                      hint: 'e.g. 50 (blank = open)',
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildTextField(
                      controller: _minGpaController,
                      label: 'Minimum GPA',
                      hint: 'e.g. 2.0 or 3.0',
                      required: true,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Min GPA required';
                        }
                        final num = double.tryParse(val.trim());
                        if (num == null || num < 0 || num > 5.0) {
                          return 'Enter valid GPA (0.0 - 5.0)';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 28),
              // Eligibility & Matching Criteria
              _buildSectionHeader(
                title: 'Eligibility Criteria',
                subtitle: 'Rules evaluated by the Scholaris matching engine',
              ),
              const SizedBox(height: 12),
              _buildTextField(
                controller: _incomeController,
                label: 'Max Monthly Household Income (₱)',
                hint: 'e.g. 25000 (blank = any income)',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _locationController,
                label: 'Location / Region Restriction',
                hint: 'e.g. NCR, Region IV-A (blank = nationwide)',
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _citiesController,
                label: 'Eligible cities / municipalities (optional)',
                hint: 'e.g. Ormoc City (blank = any city)',
                helperText: 'Separate several places with commas',
                validator: (v) => _validatePlaceList(v, 'City / municipality'),
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _barangaysController,
                label: 'Eligible barangays (optional)',
                hint: 'e.g. Cogon, Linao (blank = any barangay)',
                validator: (v) => _validatePlaceList(v, 'Barangay'),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([
                  _citiesController,
                  _barangaysController,
                ]),
                builder: (context, _) {
                  final needsCity =
                      cleanPlaceList(_barangaysController.text.split(',')) !=
                          null &&
                      cleanPlaceList(_citiesController.text.split(',')) ==
                          null;
                  if (!needsCity) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Tip: also set a city/municipality so common barangay '
                      'names (like Poblacion) match only your area.',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Colors.black54),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              _buildTextField(
                controller: _coursesController,
                label: 'Eligible Courses (comma-separated)',
                hint: 'e.g. Computer Science, Information Technology, Engineering',
                helperText: 'Leave empty to allow all undergraduate courses',
              ),
              const SizedBox(height: 16),
              Text(
                'Eligible Year Levels',
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 13,
                  color: context.colors.brand,
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _selectedYearLevels.isEmpty
                    ? 'Any year level (Grades 11–12 and college). Select levels to restrict.'
                    : 'Only the selected year levels can apply. Clear all for any year level.',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.adapt(Colors.black54),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                // Senior high (Grade 11/12) first, then college years.
                children: [...kSeniorHighYearLevels, 1, 2, 3, 4, 5].map((lvl) {
                  final isSelected = _selectedYearLevels.contains(lvl);
                  final label = yearLevelLabel(lvl);
                  return FilterChip(
                    label: Text(label),
                    selected: isSelected,
                    selectedColor: context.adapt(kWorkspaceSelected),
                    checkmarkColor: context.adapt(Colors.white),
                    labelStyle: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: isSelected ? context.adapt(Colors.white) : context.adapt(kWorkspaceInk),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedYearLevels.add(lvl);
                        } else {
                          _selectedYearLevels.remove(lvl);
                        }
                      });
                    },
                  );
                }).toList(),
              ),

              const SizedBox(height: 20),
              // School / Institution Eligibility Section
              Text(
                'School / Institution Eligibility',
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 13,
                  color: context.colors.brand,
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Open to all schools'),
                    selected: !_restrictSchools,
                    selectedColor: context.adapt(kWorkspaceSelected),
                    checkmarkColor: context.adapt(Colors.white),
                    labelStyle: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: !_restrictSchools ? context.adapt(Colors.white) : context.adapt(kWorkspaceInk),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                    onSelected: (val) {
                      setState(() => _restrictSchools = false);
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Restricted to selected schools'),
                    selected: _restrictSchools,
                    selectedColor: context.adapt(kWorkspaceSelected),
                    checkmarkColor: context.adapt(Colors.white),
                    labelStyle: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: _restrictSchools ? context.adapt(Colors.white) : context.adapt(kWorkspaceInk),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                    onSelected: (val) {
                      setState(() => _restrictSchools = true);
                    },
                  ),
                ],
              ),
              if (_restrictSchools) ...[
                const SizedBox(height: 12),
                _buildSchoolMultiSelector(context),
              ],

              const SizedBox(height: 20),
              // Priority & Inclusivity Toggles
              Material(
                color: context.adapt(Colors.white),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: context.adapt(Colors.black12)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(
                        'Priority for Indigenous Students',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 14,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      subtitle: Text(
                        'Boosts matching score for indigenous applicants',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 12,
                          color: context.adapt(Colors.black54),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      value: _forIndigenous,
                      activeThumbColor: context.colors.brand,
                      onChanged: (val) => setState(() => _forIndigenous = val),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: Text(
                        'Priority for PWD Students',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 14,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      subtitle: Text(
                        'Boosts matching score for students with disabilities',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 12,
                          color: context.adapt(Colors.black54),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      value: _forPwd,
                      activeThumbColor: context.colors.brand,
                      onChanged: (val) => setState(() => _forPwd = val),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: Text(
                        'Active Listing',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 14,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      subtitle: Text(
                        _knownUnverified
                            ? 'Saved as hidden until the Scholaris team approves your provider verification'
                            : _isActive
                            ? 'Visible and open to student applications'
                            : 'Closed — hidden from active discovery',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 12,
                          color: context.adapt(Colors.black54),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      value: _isActive,
                      activeThumbColor: context.colors.brand,
                      onChanged: (val) => setState(() => _isActive = val),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),
              // Action Buttons
              PrimaryButton(
                label: widget.isEditing ? 'Update Listing' : 'Publish Listing',
                loading: _isSaving,
                onPressed: _isSaving ? null : _handleSave,
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: Text(
                    'Cancel',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 14,
                      color: context.adapt(Colors.black54),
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
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 16,
            color: context.colors.brand,
            height: 1.2,
            letterSpacing: -0.15,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 12,
            color: context.adapt(Colors.black54),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  /// Maximum number of places a comma-separated residency list may hold
  /// (mirrors the database CHECK so providers see a friendly message).
  static const int _maxPlaceEntries = 50;

  String? _validatePlaceList(String? raw, String field) {
    final parts = (raw ?? '').split(',');
    for (final part in parts) {
      final error = validatePlaceName(part, field: field);
      if (error != null) return error;
    }
    final cleaned = cleanPlaceList(parts);
    if (cleaned != null && cleaned.length > _maxPlaceEntries) {
      return 'List up to $_maxPlaceEntries entries (you entered ${cleaned.length}).';
    }
    return null;
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    String? helperText,
    bool required = false,
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      style: AppTypography.style(
        AppTextRole.input,
        fontSize: 14,
        color: context.adapt(Colors.black87),
        height: 1.4,
        letterSpacing: 0,
      ),
      decoration: InputDecoration(
        labelText: required ? '$label *' : label,
        labelStyle: AppTypography.style(
          AppTextRole.label,
          fontSize: 13,
          color: context.adapt(Colors.black54),
          height: 1.4,
          letterSpacing: 0,
        ),
        hintText: hint,
        hintStyle: AppTypography.style(
          AppTextRole.placeholder,
          fontSize: 13,
          color: context.adapt(Colors.black38),
          height: 1.4,
          letterSpacing: 0,
        ),
        helperText: helperText,
        helperStyle: AppTypography.style(
          AppTextRole.caption,
          fontSize: 11,
          color: context.adapt(Colors.black45),
          height: 1.4,
          letterSpacing: 0,
        ),
        filled: true,
        fillColor: context.adapt(Colors.white),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: context.adapt(Colors.black12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: context.adapt(Colors.black12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: context.colors.brand, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildDateSelector() {
    return InkWell(
      onTap: _pickDeadline,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: context.adapt(Colors.white),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.adapt(Colors.black12)),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_rounded, size: 20, color: context.colors.brand),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Application Deadline *',
                    style: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 11,
                      color: context.adapt(Colors.black54),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _deadline != null
                        ? _formatDate(_deadline!)
                        : 'Select deadline date',
                    style: AppTypography.style(
                      AppTextRole.input,
                      fontSize: 14,
                      color: _deadline != null
                          ? context.adapt(Colors.black87)
                          : context.adapt(Colors.black38),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_drop_down, color: context.adapt(Colors.black45)),
          ],
        ),
      ),
    );
  }

  Widget _buildSchoolMultiSelector(BuildContext context) {
    final schoolsAsync = ref.watch(schoolsProvider);
    final query = _schoolFilterController.text.trim().toLowerCase();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.adapt(Colors.black12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.school_outlined, size: 18, color: context.colors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Eligible Universities & Colleges',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 13,
                    color: context.adapt(Colors.black87),
                    height: 1.2,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add Unlisted'),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.brand,
                  textStyle: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 12,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _showAddSchoolDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Students enrolled in other institutions will be alerted before applying.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: context.adapt(Colors.black54),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),

          // Selected schools chips
          if (_selectedSchoolIds.isNotEmpty) ...[
            schoolsAsync.maybeWhen(
              data: (allSchools) {
                final schoolMap = {
                  for (final School s in allSchools) s.id: s.name,
                };
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _selectedSchoolIds.map((id) {
                    final name = schoolMap[id] ?? 'Selected Institution';
                    return Chip(
                      avatar: Icon(
                        Icons.school,
                        size: 14,
                        color: context.colors.brand,
                      ),
                      label: Text(
                        name,
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 12,
                          color: context.colors.brand,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      backgroundColor: context.adapt(kWorkspaceSubtle),
                      side: const BorderSide(color: kWorkspaceBorder),
                      deleteIcon: Icon(
                        Icons.close,
                        size: 14,
                        color: context.colors.brand,
                      ),
                      onDeleted: () {
                        setState(() {
                          _selectedSchoolIds.remove(id);
                        });
                      },
                    );
                  }).toList(),
                );
              },
              orElse: () => Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _selectedSchoolIds.map((id) {
                  return Chip(
                    label: Text(
                      'Institution ($id)',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 11,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                    onDeleted: () =>
                        setState(() => _selectedSchoolIds.remove(id)),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Search Field
          TextField(
            controller: _schoolFilterController,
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
              suffixIcon: _schoolFilterController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16),
                      onPressed: () {
                        _schoolFilterController.clear();
                        setState(() {});
                      },
                    )
                  : null,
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

          // Schools list
          schoolsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Failed to load school catalog: $err',
                style: AppTypography.style(
                  AppTextRole.body,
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
                return s.aliases.any((a) => a.toLowerCase().contains(query));
              }).toList();

              final hasExactMatch =
                  query.isNotEmpty &&
                  allSchools.any((s) => s.name.trim().toLowerCase() == query);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: filtered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: Text(
                                'No matching institutions found.',
                                style: AppTypography.style(
                                  AppTextRole.body,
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
                              final isSelected = _selectedSchoolIds.contains(
                                school.id,
                              );

                              return Material(
                                color: context.adapt(Colors.white),
                                child: CheckboxListTile(
                                  dense: true,
                                  controlAffinity:
                                      ListTileControlAffinity.trailing,
                                  activeColor: context.colors.brand,
                                  value: isSelected,
                                  secondary: Icon(
                                    Icons.account_balance_outlined,
                                    size: 18,
                                    color: isSelected
                                        ? context.colors.brand
                                        : context.adapt(Colors.black45),
                                  ),
                                  title: Text(
                                    school.name,
                                    style: AppTypography.style(
                                      AppTextRole.label,
                                      fontSize: 12,
                                      color: context.adapt(kWorkspaceInk),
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
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedSchoolIds.add(school.id);
                                      } else {
                                        _selectedSchoolIds.remove(school.id);
                                      }
                                    });
                                  },
                                ),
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
                        'Add "${_schoolFilterController.text.trim()}"',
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
                        initialName: _schoolFilterController.text.trim(),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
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
            'Add Higher Education Institution',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 16,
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
                    AppTextRole.body,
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
                    labelText: 'Institution Name *',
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
                        final newId = await ref
                            .read(schoolRepositoryProvider)
                            .addSchool(nameController.text.trim());
                        ref.invalidate(schoolsProvider);
                        if (mounted) {
                          setState(() {
                            _selectedSchoolIds.add(newId);
                            _schoolFilterController.clear();
                          });
                        }
                        if (dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop();
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added "${nameController.text.trim()}" to institution catalog.',
                              ),
                            ),
                          );
                        }
                      } catch (err) {
                        setDialogState(() => isSubmitting = false);
                        if (dialogCtx.mounted) {
                          ScaffoldMessenger.of(dialogCtx).showSnackBar(
                            SnackBar(
                              backgroundColor: adaptNow(Colors.red.shade700),
                              content: Text('Could not add this institution. Check your connection and try again.'),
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
                      'Add Institution',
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
}
