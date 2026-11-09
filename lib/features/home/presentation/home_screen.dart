// lib/features/home/presentation/home_screen.dart
//
// Student app shell with a floating glass dock and four retained destinations.
// A separate right-hand "+" opens the existing QR/document action sheet:
//   Home         â€” student overview, stats & recommendations
//   Discover     â€” personalized matches + full catalog
//   [+] Action   â€” opens Quick Actions bottom sheet (QR Scan + Document Upload)
//   Tracker      â€” the student's status-aware tracking surface
//   Profile      â€” profile summary & credentials
//
// NOTE: "LiquidGlass" in this Flutter codebase is a cross-platform custom BackdropFilter
// shader simulation, not Apple's proprietary native Liquid Glass OS compositor material.
//
// Retained offstage pages preserve state; StudentTabEntrance animates each visit.

import 'package:scholaris/shared/theme/app_typography.dart';

import 'dart:math' as math;

import 'widgets/student_selection_indicator.dart';
import 'widgets/liquid_glass_pill.dart';
import 'widgets/student_nav_icon.dart';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/features/applications/presentation/applications_screen.dart';
import 'package:scholaris/features/dashboard/presentation/student_dashboard_screen.dart';
import 'package:scholaris/features/scholarships/screens/discover_screen.dart';
import 'package:scholaris/features/profile/presentation/profile_tab_screen.dart';

import 'widgets/student_action_sheet.dart';
import '../../auth/presentation/session_entry_status.dart';
import 'widgets/student_app_tour.dart';
import '../../auth/controllers/auth_controller.dart';
import '../../profile/providers/profile_setup_provider.dart';
import '../../scholarships/providers/discovery_provider.dart';
import 'widgets/student_tab_entrance.dart';
import 'widgets/student_glass_refraction.dart';

/// The selected bottom-navigation tab. Exposed so in-page actions (e.g. the
/// Discover "See all" link) can navigate without touching routing architecture.
/// Defaults to the Discover tab.
class HomeTabIndexNotifier extends Notifier<int> {
  @override
  int build() {
    ref.watch(currentUserIdProvider);
    return 0;
  }

  void selectTab(int index) {
    if (state != index) {
      HapticFeedback.selectionClick();
      state = index;
    }
  }
}

final homeTabIndexProvider = NotifierProvider<HomeTabIndexNotifier, int>(
  HomeTabIndexNotifier.new,
);

/// Base font size for student navigation tab labels.
const double kStudentNavBaseFontSize = 10.5;
const Color kStudentNavSelectedGreen = Color(0xFF1F6338);

/// Selected dock tab ink; the lighter brand green on dark surfaces.
Color studentNavSelectedGreen(BuildContext context) =>
    context.colors.isDark ? context.colors.brand : kStudentNavSelectedGreen;

/// Size of the standalone Quick Action '+' button in accessible layout.
const double kStudentPlusButtonSize = 52.0;

/// Gap between the Quick Action '+' button and the pill dock in accessible layout.
const double kStudentPlusGap = 8.0;

/// Local visual tuning parameters for StudentBottomNav LiquidGlass material
/// Grounded in Apple HIG Materials & Depth & Apple Design Section 12 (WWDC craft standards):
/// Diffuse underlying text while allowing broad background color through.
/// A single diagonal rim and ambient shadow define the functional surface.
const double kStudentNavGlassTintOpacity = 0.44;
const double kStudentNavGlassBlur = 6.5;
// Larger surface reads as thicker material (Nov 9 liquid-glass refresh).
const double kStudentNavDockGlassBlur = 16;

/// Smoother dock collapse (Nov 9): an iOS-style deceleration so the capsule
/// glides into the compact pill instead of snapping, kept short enough not to
/// lag behind a quick flick. AnimatedContainer retargets from the current
/// width, so a reversed scroll stays continuous.
const Duration kStudentDockCollapseDuration = Duration(milliseconds: 340);
const Curve kStudentDockCollapseCurve = Cubic(.32, .72, 0, 1);
const double kStudentNavDockGlassTintOpacity = .92;
const List<BoxShadow> kStudentNavDockGlassShadow = [
  BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 8)),
];
const Border kStudentNavDockGlassBorder = Border.fromBorderSide(
  BorderSide.none,
);
const double kStudentNavGlassSaturation = 1;
const Color kStudentNavGlassLightEdge = Color(
  0xB3FFFFFF,
); // 70% white specular top highlight

const Border kStudentNavGlassBorder = Border.fromBorderSide(
  BorderSide.none, // The foreground painter owns the single specular rim.
);

// Match the separate quick action to the dock's ambient elevation.
const List<BoxShadow> kStudentNavGlassShadow = [
  BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 8)),
];

/// Directional specular rim painter for LiquidGlass navigation components.
/// Draws one diagonal specular stroke without a second inset outline.
class DirectionalGlassRimPainter extends CustomPainter {
  const DirectionalGlassRimPainter({
    required this.borderRadius,
    this.strokeWidth = 1.2,
    this.useCrispSingleRim = false,
  });

  final double borderRadius;
  final double strokeWidth;
  // Retained for existing local preview callers; every variant now uses one rim.
  final bool useCrispSingleRim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final halfStroke = strokeWidth / 2;
    final rect = Rect.fromLTWH(
      halfStroke,
      halfStroke,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(math.max(0.0, borderRadius - halfStroke)),
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xF2FFFFFF),
          Color(0x0F000000),
          Color(0x0F000000),
          Color(0xF2FFFFFF),
        ],
        stops: [0.0, 0.35, 0.65, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant DirectionalGlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _StudentNavTabItemData {
  const _StudentNavTabItemData({
    required this.keyName,
    required this.glyph,
    required this.label,
  });

  final String keyName;
  final StudentNavGlyph glyph;
  final String label;
}

const List<_StudentNavTabItemData> _kStudentNavTabs = [
  _StudentNavTabItemData(
    keyName: 'student-nav-home',
    glyph: StudentNavGlyph.home,
    label: 'Home',
  ),
  _StudentNavTabItemData(
    keyName: 'student-nav-discover',
    glyph: StudentNavGlyph.discover,
    label: 'Discover',
  ),
  _StudentNavTabItemData(
    keyName: 'student-nav-tracker',
    glyph: StudentNavGlyph.tracker,
    label: 'Tracker',
  ),
  _StudentNavTabItemData(
    keyName: 'student-nav-profile',
    glyph: StudentNavGlyph.profile,
    label: 'Profile',
  ),
];

/// Determines whether the navigation dock should adopt an adaptive accessible
/// arrangement (e.g. 2-row reflowed layout) to comfortably accommodate scaled text.
/// Respects nonlinear TextScaler by scaling kStudentNavBaseFontSize directly.
bool isStudentNavAccessible(
  TextScaler textScaler, {
  double screenWidth = 440.0,
}) {
  final scaled = textScaler.scale(kStudentNavBaseFontSize);
  return scaled > 13.5 || (screenWidth < 360.0 && scaled > 11.5);
}

/// Computes the adaptive dock height based on text scaling and screen width.
/// Respects nonlinear TextScaler using scale(kStudentNavBaseFontSize), not scale(1.0).
/// Standard 1-row dock: 62.0.
/// Accessible mode: total component height including the standalone '+' button (52.0),
/// vertical gap (8.0), and full-width 2x2 pill dock height.
double computeStudentDockHeight(
  dynamic scalerOrScale, {
  double screenWidth = 440.0,
}) {
  final TextScaler textScaler;
  if (scalerOrScale is TextScaler) {
    textScaler = scalerOrScale;
  } else if (scalerOrScale is num) {
    textScaler = TextScaler.linear(scalerOrScale.toDouble());
  } else {
    textScaler = TextScaler.noScaling;
  }

  if (!isStudentNavAccessible(textScaler, screenWidth: screenWidth)) {
    // Compact like a native tab bar (Nov 9): 58pt tall.
    return 58.0;
  }

  final scaledFontSize = textScaler.scale(kStudentNavBaseFontSize);
  final singleRowHeight = (20.0 + (scaledFontSize * 1.15) + 12.0).clamp(
    44.0,
    76.0,
  );
  final pillHeight = (singleRowHeight * 2 + 16.0).clamp(104.0, 168.0);
  return kStudentPlusButtonSize + kStudentPlusGap + pillHeight;
}

/// Distance from the screen bottom to the floating dock.
/// User-approved November 9: on devices with a home indicator the dock sits
/// lower, partly inside the safe area (clear of the indicator itself), to give
/// content more room. Devices without a bottom inset keep a 10px margin.
double studentDockBottomInset(double safeBottom) =>
    safeBottom > 0 ? math.max(10.0, safeBottom - 14.0) : 10.0;

/// Computes the required bottom scroll clearance for child screens so their
/// bottommost content is never occluded by the floating dock:
/// safe bottom + floating margin + actual adaptive dock height + clearance margin.
/// Respects nonlinear TextScaler using scale(baseFont), not scale(1.0).
double computeStudentContentClearance(BuildContext context) {
  final bottomPad = studentDockBottomInset(
    MediaQuery.paddingOf(context).bottom,
  );
  final textScaler = MediaQuery.textScalerOf(context);
  final screenWidth = MediaQuery.sizeOf(context).width;
  final dockHeight = computeStudentDockHeight(
    textScaler,
    screenWidth: screenWidth,
  );
  return bottomPad + dockHeight + 16.0;
}

/// Narrowly scoped controller managing scroll-collapsible dock state,
/// directional scroll hysteresis, user drag intent lifecycle, and keyboard focus lock.
/// Shared between production [HomeScreen] and standalone dev preview fixtures.
class StudentScrollDockController extends ChangeNotifier {
  StudentScrollDockController({
    this.collapseThreshold = kCollapseThreshold,
    this.expandThreshold = kExpandThreshold,
    this.topThreshold = kTopThreshold,
  });

  static const double kCollapseThreshold = 24.0;
  static const double kExpandThreshold = 16.0;
  static const double kTopThreshold = 12.0;

  final double collapseThreshold;
  final double expandThreshold;
  final double topThreshold;

  bool _isCollapsed = false;
  bool _isUserScrolling = false;
  bool _hasUserIntent = false;
  double _pendingDelta = 0.0;
  bool _isNavFocused = false;
  bool _isSheetOpen = false;
  double _cumulativeScrollDelta = 0.0;

  bool get isCollapsed => _isCollapsed;
  bool get isUserScrolling => _isUserScrolling;
  bool get hasUserIntent => _hasUserIntent;
  double get pendingDelta => _pendingDelta;
  bool get isNavFocused => _isNavFocused;
  bool get isSheetOpen => _isSheetOpen;
  bool get isLockedExpanded => _isNavFocused || _isSheetOpen;
  bool get effectiveCollapsed => _isCollapsed && !isLockedExpanded;
  double get cumulativeScrollDelta => _cumulativeScrollDelta;

  void expand() {
    if (_isCollapsed || _cumulativeScrollDelta != 0.0 || _pendingDelta != 0.0) {
      _isCollapsed = false;
      _cumulativeScrollDelta = 0.0;
      _pendingDelta = 0.0;
      notifyListeners();
    }
  }

  void collapse() {
    if (isLockedExpanded) return;
    if (!_isCollapsed ||
        _cumulativeScrollDelta != 0.0 ||
        _pendingDelta != 0.0) {
      _isCollapsed = true;
      _cumulativeScrollDelta = 0.0;
      _pendingDelta = 0.0;
      notifyListeners();
    }
  }

  void setCollapsedManually(bool collapsed) {
    if (collapsed) {
      collapse();
    } else {
      expand();
    }
  }

  void onTabChanged() {
    _isCollapsed = false;
    _cumulativeScrollDelta = 0.0;
    _pendingDelta = 0.0;
    _isUserScrolling = false;
    _hasUserIntent = false;
    notifyListeners();
  }

  void setNavFocused(bool focused) {
    if (_isNavFocused != focused) {
      _isNavFocused = focused;
      if (_isNavFocused && _isCollapsed) {
        _isCollapsed = false;
        _cumulativeScrollDelta = 0.0;
        _pendingDelta = 0.0;
      }
      notifyListeners();
    }
  }

  void setSheetOpen(bool open) {
    if (_isSheetOpen != open) {
      _isSheetOpen = open;
      if (_isSheetOpen && _isCollapsed) {
        _isCollapsed = false;
        _cumulativeScrollDelta = 0.0;
        _pendingDelta = 0.0;
      }
      notifyListeners();
    }
  }

  void _applyDelta(double delta, {double? currentPixels}) {
    if (delta == 0.0) return;

    // When user scrolls DOWN (delta > 0):
    if (delta > 0) {
      if (_cumulativeScrollDelta < 0) {
        _cumulativeScrollDelta = 0.0;
      }
      _cumulativeScrollDelta += delta;
      if (_cumulativeScrollDelta >= collapseThreshold) {
        if (currentPixels == null || currentPixels > topThreshold) {
          collapse();
        }
      }
    }
    // When user scrolls UP (delta < 0): Signed negative accumulator
    else if (delta < 0) {
      if (_cumulativeScrollDelta > 0) {
        _cumulativeScrollDelta = 0.0;
      }
      _cumulativeScrollDelta += delta; // Accumulate negative delta
      if (_cumulativeScrollDelta <= -expandThreshold) {
        expand();
      }
    }
  }

  bool handleScrollNotification(ScrollNotification notification) {
    // Only primary vertical scrolling on active tab influences dock
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.depth != 0) return false;

    final currentPixels = notification.metrics.pixels;

    // 1. User-scroll intent lifecycle & out-of-order delta rescue:
    // ScrollStartNotification:
    // - If dragDetails != null, set _isUserScrolling = true; _hasUserIntent = true;
    // - If dragDetails == null, reset _hasUserIntent = false; _pendingDelta = 0.0;
    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _isUserScrolling = true;
        _hasUserIntent = true;
      } else if (!_hasUserIntent) {
        _isUserScrolling = false;
        _pendingDelta = 0.0;
      }
    }
    // UserScrollNotification:
    // - If direction != ScrollDirection.idle:
    //   - Set _isUserScrolling = true; _hasUserIntent = true;
    //   - Direction alone does not expand: deltas must cross the threshold.
    //   - If _pendingDelta != 0.0: apply _pendingDelta and reset _pendingDelta = 0.0.
    // - If direction == ScrollDirection.idle:
    //   - Set _isUserScrolling = false; _hasUserIntent = false; _pendingDelta = 0.0;
    else if (notification is UserScrollNotification) {
      if (notification.direction != ScrollDirection.idle) {
        _isUserScrolling = true;
        _hasUserIntent = true;
        if (_pendingDelta != 0.0) {
          _applyDelta(_pendingDelta, currentPixels: currentPixels);
          _pendingDelta = 0.0;
        }
      } else {
        _isUserScrolling = false;
        _hasUserIntent = false;
        _pendingDelta = 0.0;
      }
    }
    // ScrollEndNotification:
    // - Set _isUserScrolling = false; _hasUserIntent = false; _pendingDelta = 0.0;
    // - Do NOT wipe _cumulativeScrollDelta so multiple small wheel notches (e.g. 3x 10px) accumulate across pulses.
    else if (notification is ScrollEndNotification) {
      _isUserScrolling = false;
      _hasUserIntent = false;
      _pendingDelta = 0.0;
    }

    // Return to top immediately restores full dock if collapsed
    if (_isCollapsed && currentPixels <= topThreshold) {
      expand();
      return false;
    }

    // ScrollUpdateNotification:
    // - If _isUserScrolling || _hasUserIntent || notification.dragDetails != null:
    //   - Apply delta directly (_applyDelta(delta)).
    // - Else:
    //   - Buffer _pendingDelta += delta;. If UserScrollNotification follows, it is rescued;
    //     if ScrollEndNotification follows with no user intent (programmatic jumpTo/animateTo), _pendingDelta is dropped.
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta;
      if (delta != null && delta != 0.0) {
        final hasIntent =
            _isUserScrolling ||
            _hasUserIntent ||
            notification.dragDetails != null;
        if (hasIntent) {
          _applyDelta(delta, currentPixels: currentPixels);
        } else {
          _pendingDelta += delta;
        }
      }
    }

    return false;
  }
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _homeGuideTargets = List.generate(4, (_) => GlobalKey());
  final _profileGuideTargets = List.generate(3, (_) => GlobalKey());
  final _dashboardScroll = ScrollController();
  final _profileScroll = ScrollController();
  final _discoverScroll = ScrollController();
  final _discoverDetails = GlobalKey();
  final _discoverCard = GlobalKey();
  final _tourScrollActivity = ValueNotifier<ScrollNotification?>(null);
  final _discoverEnd = GlobalKey();
  late final List<Widget> _tabs;

  late final StudentScrollDockController _controller;
  int _lastTabIndex = 0;
  int _tabVisit = 0;
  bool _quickActionsOpen = false;
  bool _tourActive = false;
  final _tourTargets = List.generate(5, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    _tabs = [
      StudentDashboardScreen(
        savedGuideKey: _homeGuideTargets[0],
        progressGuideKey: _homeGuideTargets[1],
        scrollController: _dashboardScroll,
        recommendationsGuideKey: _homeGuideTargets[2],
        detailsGuideKey: _homeGuideTargets[3],
      ),
      DiscoverScreen(
        scrollController: _discoverScroll,
        detailsGuideKey: _discoverDetails,
        cardGuideKey: _discoverCard,
        endGuideKey: _discoverEnd,
      ),
      const ApplicationsScreen(embedded: true),
      ProfileTabScreen(
        guideTargets: _profileGuideTargets,
        scrollController: _profileScroll,
      ),
    ];
    _controller = StudentScrollDockController();
    _controller.addListener(_onDockStateChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onDockStateChanged);
    _controller.dispose();
    _dashboardScroll.dispose();
    _profileScroll.dispose();
    _discoverScroll.dispose();
    _tourScrollActivity.dispose();
    super.dispose();
  }

  void _onDockStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserIdProvider);
    final profile = ref.watch(currentProfileProvider);
    if (user != null &&
        (profile.hasError ||
            (profile.hasValue && profile.valueOrNull?.id != user))) {
      return const SessionEntryStatus();
    }
    final tabIndex = ref.watch(homeTabIndexProvider);
    if (tabIndex != _lastTabIndex) {
      _lastTabIndex = tabIndex;
      _controller.onTabChanged();
    }

    // Hide navigation dock when software keyboard appears to avoid occluding input
    final isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (isKeyboardOpen && _controller.isCollapsed) {
      _controller.expand();
    }
    final contentClearance = computeStudentContentClearance(context);

    // Android back: from Discover, Tracker or Profile, return to Home first;
    // only Home exits the app. (Sheets and pushed screens are their own
    // routes, so back closes those before reaching here.)
    return PopScope(
      canPop: tabIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ref.read(homeTabIndexProvider.notifier).selectTab(0);
        _controller.expand();
      },
      child: Scaffold(
        backgroundColor: context.colors.canvas,
        extendBody: true,
        body: Stack(
          children: [
            Positioned.fill(
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: MediaQuery.of(context).padding
                      .copyWith(bottom: contentClearance),
                ),
                child: TooltipVisibility(
                  visible: !_tourActive,
                  child: ExcludeFocus(
                    excluding: _tourActive,
                    child: ExcludeSemantics(
                      excluding: _tourActive,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          for (int i = 0; i < _tabs.length; i++)
                            Offstage(
                              offstage: tabIndex != i,
                              child: TickerMode(
                                enabled: tabIndex == i,
                                child: NotificationListener<ScrollNotification>(
                                  key: ValueKey('student-tab-scroll-$i'),
                                  onNotification: (n) {
                                    if (tabIndex != i) return false;
                                    if (_tourActive &&
                                        n.depth == 0 &&
                                        n.metrics.axis == Axis.vertical) {
                                      _tourScrollActivity.value = n;
                                    }
                                    return _controller.handleScrollNotification(
                                      n,
                                    );
                                  },
                                  child: StudentTabEntrance(
                                    active: tabIndex == i,
                                    visit: _tabVisit,
                                    firstArrivalDuration: const Duration(
                                      milliseconds: 1250,
                                    ),
                                    child: _tabs[i],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!isKeyboardOpen)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ExcludeFocus(
                  excluding: _tourActive,
                  child: ExcludeSemantics(
                    excluding: _tourActive,
                    child: StudentBottomNav(
                      tourTargets: _tourTargets,
                      isQuickActionOpen: _quickActionsOpen,
                      tabIndex: tabIndex,
                      onSelectTab: (index) {
                        setState(() => _tabVisit++);
                        ref
                            .read(homeTabIndexProvider.notifier)
                            .selectTab(index);
                        _controller.expand();
                      },
                      onQuickAction: () async {
                        _controller.expand();
                        _controller.setSheetOpen(true);
                        setState(() => _quickActionsOpen = true);
                        try {
                          await showStudentActionSheet(
                            context,
                            bottomOffset: contentClearance,
                          );
                        } finally {
                          if (mounted) {
                            setState(() => _quickActionsOpen = false);
                            _controller.setSheetOpen(false);
                          }
                        }
                      },
                      isCollapsed: _controller.effectiveCollapsed,
                      onExpand: _controller.expand,
                      onNavFocusChange: _controller.setNavFocused,
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: StudentTourLayer(
                userId: ref.watch(currentUserIdProvider),
                targets: _tourTargets,
                homeTargets: _homeGuideTargets,
                discoverScroll: _discoverScroll,
                discoverDetails: _discoverDetails,
                discoverCard: _discoverCard,
                scrollActivity: _tourScrollActivity,
                discoverEnd: _discoverEnd,
                profileReady:
                    ref.watch(currentProfileProvider).valueOrNull != null,
                profileTargets: _profileGuideTargets,
                homeScroll: _dashboardScroll,
                profileScroll: _profileScroll,
                studentName:
                    ref.watch(currentProfileProvider).valueOrNull?.fullName ??
                    'Student',
                gender: ref.watch(currentProfileProvider).valueOrNull?.gender,
                exampleScholarship:
                    ref
                        .watch(filteredMatchesProvider)
                        .valueOrNull
                        ?.firstOrNull ??
                    ref.watch(filteredBrowseProvider).valueOrNull?.firstOrNull,
                bottomClearance: contentClearance,
                onSelectTab: (index) =>
                    ref.read(homeTabIndexProvider.notifier).selectTab(index),
                onActiveChanged: (active) {
                  setState(() => _tourActive = active);
                  if (_dashboardScroll.hasClients) _dashboardScroll.jumpTo(0);
                  _controller.setSheetOpen(active);
                  _controller.expand();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating student bottom navigation dock.
/// Encapsulates the 4-tab pill dock and separate '+' quick action button.
class StudentBottomNav extends StatelessWidget {
  const StudentBottomNav({
    super.key,
    required this.tabIndex,
    required this.onSelectTab,
    required this.onQuickAction,
    this.isCollapsed = false,
    this.onExpand,
    this.onNavFocusChange,
    this.enableRefraction = false,
    this.dockBlur,
    this.dockTintOpacity,
    this.useCrispSingleRim = false,
    this.isQuickActionOpen = false,
    this.tourTargets,
  });

  final bool isQuickActionOpen;
  final List<GlobalKey>? tourTargets;
  final bool enableRefraction;
  final int tabIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onQuickAction;
  final bool isCollapsed;
  final VoidCallback? onExpand;
  final ValueChanged<bool>? onNavFocusChange;
  final double? dockBlur;
  final double? dockTintOpacity;
  final bool useCrispSingleRim;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _buildDock(
      context,
      math.min(MediaQuery.sizeOf(context).width, constraints.maxWidth),
    ),
  );

  Widget _buildDock(BuildContext context, double screenWidth) {
    // The dock row keeps its original margins, so the collapsed pill lands in
    // the same spot as before. Only the expanded capsule is narrower (Nov 9),
    // centred inside that row, so the five items sit closer together.
    final horizontalPad = screenWidth < 360 ? 8.0 : 16.0;
    final compactPad = screenWidth < 360
        ? 8.0
        : (screenWidth < 390 ? 16.0 : 24.0);
    // Elegant floating island elevation above the safe area / home indicator
    final bottomPad = studentDockBottomInset(
      MediaQuery.paddingOf(context).bottom,
    );

    final textScaler = MediaQuery.textScalerOf(context);
    final isAccessible = isStudentNavAccessible(
      textScaler,
      screenWidth: screenWidth,
    );
    final dockHeight = computeStudentDockHeight(
      textScaler,
      screenWidth: screenWidth,
    );

    // Transparency is treated separately from reduced motion:
    // Solid opaque fallback is strictly used when high contrast is active.
    // Under reduced motion, glass is preserved with animations disabled.
    final isHighContrast = MediaQuery.highContrastOf(context);

    // Disable collapse if accessible large text layout is active or
    // if screen-reader accessible navigation is requested.
    final isAccessibilityActive =
        isAccessible || MediaQuery.accessibleNavigationOf(context);
    final effectiveCollapsed = isCollapsed && !isAccessibilityActive;

    final availableRowWidth = math.min(
      screenWidth - (horizontalPad * 2),
      440.0 - (horizontalPad * 2),
    );
    // One connected capsule: four tabs plus the Add action (Nov 9).
    final expandedPillWidth = math.max(
      0.0,
      math.min(
        availableRowWidth,
        math.min(screenWidth - compactPad * 2, 400.0 - compactPad * 2),
      ),
    );
    final Duration animDuration = isReducedMotion(context)
        ? Duration.zero
        : kStudentDockCollapseDuration;

    final Widget navDockContent;
    if (!isAccessible) {
      final activeTab =
          _kStudentNavTabs[tabIndex.clamp(0, _kStudentNavTabs.length - 1)];

      navDockContent = LayoutBuilder(
        builder: (context, constraints) {
          // Derive every position from the material's presented width. Reversing
          // the outer animation therefore reverses the icon without a crossfade.
          final progress = expandedPillWidth <= 56
              ? 0.0
              : ((expandedPillWidth - constraints.maxWidth) /
                        (expandedPillWidth - 56))
                    .clamp(0.0, 1.0);
          if (progress >= .9999) {
            return _StudentNavCompactControl(
              key: const ValueKey('student-nav-compact-control'),
              tabIndex: tabIndex,
              label: activeTab.label,
              glyph: activeTab.glyph,
              onExpand: onExpand ?? () {},
              itemHeight: 56,
              onFocusChange: onNavFocusChange,
            );
          }
          final cellWidth = expandedPillWidth / 5;
          final labels = ['Home', 'Discover', 'Tracker', 'Profile'];
          final keys = ['home', 'discover', 'tracker', 'profile'];
          // Other items fade over the first 60% with an ease, not a hard cut.
          final fading =
              1 - Curves.easeOut.transform((progress / .6).clamp(0.0, 1.0));
          return Stack(
            key: const ValueKey('student-nav-expanded-row'),
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                width: cellWidth * 4,
                height: constraints.maxHeight,
                child: Opacity(
                  opacity: fading,
                  child: StudentSelectionIndicator(
                    index: tabIndex,
                    duration: isReducedMotion(context)
                        ? Duration.zero
                        : kStudentSelectionDuration,
                  ),
                ),
              ),
              for (var i = 0; i < 4; i++)
                Positioned(
                  left: i == tabIndex
                      ? i * cellWidth * (1 - progress) +
                            (28 - cellWidth / 2) * progress
                      : i * cellWidth,
                  top: 0,
                  width: cellWidth,
                  height: constraints.maxHeight,
                  child: IgnorePointer(
                    ignoring: effectiveCollapsed,
                    child: ExcludeSemantics(
                      excluding: effectiveCollapsed,
                      child: Opacity(
                        opacity: i == tabIndex ? 1 : fading,
                        child: KeyedSubtree(
                          key: i == 0
                              ? const ValueKey('student-nav-dashboard')
                              : null,
                          child: _StudentNavItem(
                            key: ValueKey('student-nav-${keys[i]}'),
                            targetKey: tourTargets?[i],
                            glyph: _kStudentNavTabs[i].glyph,
                            label: labels[i],
                            selected: tabIndex == i,
                            onTap: () => onSelectTab(i),
                            itemHeight: constraints.maxHeight,
                            collapseProgress: i == tabIndex ? progress : 0,
                            onFocusChange: onNavFocusChange,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 4 * cellWidth,
                top: 0,
                width: cellWidth,
                height: constraints.maxHeight,
                child: IgnorePointer(
                  ignoring: effectiveCollapsed,
                  child: ExcludeSemantics(
                    excluding: effectiveCollapsed,
                    child: Opacity(
                      opacity: fading,
                      child: _StudentNavItem(
                        key: const ValueKey('student-nav-quick-action'),
                        targetKey: tourTargets?[4],
                        glyph: StudentNavGlyph.add,
                        label: 'Add',
                        selected: false,
                        iconTurns: isQuickActionOpen ? .125 : 0,
                        semanticLabel: isQuickActionOpen
                            ? 'Close quick actions'
                            : 'Quick actions',
                        semanticHint: 'Opens QR scan and document upload',
                        onTap: onQuickAction,
                        itemHeight: constraints.maxHeight,
                        onFocusChange: onNavFocusChange,
                      ),
                    ),
                  ),
                ),
              ),
              if (effectiveCollapsed && progress > 0)
                Positioned.fill(
                  child: Semantics(
                    button: true,
                    label: '${activeTab.label} Tab. Tap to expand navigation',
                    onTap: onExpand,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onExpand,
                    ),
                  ),
                ),
            ],
          );
        },
      );
    } else {
      // Adaptive 2-row accessible layout for large text / narrow widths
      final pillHeight = dockHeight - kStudentPlusButtonSize - kStudentPlusGap;
      final cellHeight = (pillHeight - 16.0) / 2;
      navDockContent = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: KeyedSubtree(
                      key: const ValueKey('student-nav-dashboard'),
                      child: _StudentNavItem(
                        key: const ValueKey('student-nav-home'),
                        targetKey: tourTargets?[0],
                        glyph: StudentNavGlyph.home,
                        label: 'Home',
                        selected: tabIndex == 0,
                        onTap: () => onSelectTab(0),
                        itemHeight: cellHeight,
                        isAccessible: true,
                        onFocusChange: onNavFocusChange,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: _StudentNavItem(
                      key: const ValueKey('student-nav-discover'),
                      targetKey: tourTargets?[1],
                      glyph: StudentNavGlyph.discover,
                      label: 'Discover',
                      selected: tabIndex == 1,
                      onTap: () => onSelectTab(1),
                      itemHeight: cellHeight,
                      isAccessible: true,
                      onFocusChange: onNavFocusChange,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _StudentNavItem(
                      key: const ValueKey('student-nav-tracker'),
                      targetKey: tourTargets?[2],
                      glyph: StudentNavGlyph.tracker,
                      label: 'Tracker',
                      selected: tabIndex == 2,
                      onTap: () => onSelectTab(2),
                      itemHeight: cellHeight,
                      isAccessible: true,
                      onFocusChange: onNavFocusChange,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _StudentNavItem(
                      key: const ValueKey('student-nav-profile'),
                      targetKey: tourTargets?[3],
                      glyph: StudentNavGlyph.profile,
                      label: 'Profile',
                      selected: tabIndex == 3,
                      onTap: () => onSelectTab(3),
                      itemHeight: cellHeight,
                      isAccessible: true,
                      onFocusChange: onNavFocusChange,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final double pillBorderRadius = isAccessible ? 28.0 : dockHeight / 2;

    Widget navDock = Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: isHighContrast || isAccessible
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    borderRadius: BorderRadius.circular(pillBorderRadius),
                    border: Border.all(
                      color: isHighContrast
                          ? context.colors.onSurface
                          : context.adapt(Color(0x30747775)),
                      width: isHighContrast ? 1.5 : .7,
                    ),
                  ),
                )
              : LiquidGlassPill(
                  coreBlur: dockBlur ?? kStudentNavDockGlassBlur,
                  tintOpacity:
                      dockTintOpacity ?? kStudentNavDockGlassTintOpacity,
                  child: const SizedBox.expand(),
                ),
        ),
        navDockContent,
      ],
    );

    if (enableRefraction) {
      navDock = StudentGlassRefraction(
        enabled: true,
        radius: pillBorderRadius,
        child: navDock,
      );
    }
    final Widget dockBody;
    if (!isAccessible) {
      // Standard 1-row layout (Nov 9): one connected glass capsule holding the
      // four tabs and the Add action. When scrolling down it collapses into
      // the active tab's compact pill anchored at the left.
      dockBody = LayoutBuilder(
        builder: (context, constraints) {
          final maxPillWidth = math.max(
            0.0,
            math.min(constraints.maxWidth, expandedPillWidth),
          );
          final pillWidth = effectiveCollapsed ? 56.0 : maxPillWidth;
          // Centred when expanded; slides back to the row's left edge (the
          // original collapsed position) as it shrinks.
          final leftInset = effectiveCollapsed
              ? 0.0
              : math.max(0.0, (constraints.maxWidth - maxPillWidth) / 2);
          return SizedBox(
            height: dockHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: animDuration,
                curve: kStudentDockCollapseCurve,
                margin: EdgeInsets.only(left: leftInset),
                width: pillWidth,
                height: effectiveCollapsed ? 56 : dockHeight,
                child: navDock,
              ),
            ),
          );
        },
      );
    } else {
      // Accessible 2x2 layout: '+' button above, aligned right; full-width pill dock below
      dockBody = SizedBox(
        height: dockHeight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: _StudentQuickActionButton(
                isOpen: isQuickActionOpen,
                targetKey: tourTargets?[4],
                onTap: onQuickAction,
                size: kStudentPlusButtonSize,
                isHighContrast: true,
                onFocusChange: onNavFocusChange,
              ),
            ),
            const SizedBox(height: kStudentPlusGap),
            Expanded(child: navDock),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, bottomPad),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: availableRowWidth),
          child: dockBody,
        ),
      ),
    );
  }
}

/// Compact floating control for the active tab when the dock collapses on scroll-down.
/// Anchored at the left, displaying active icon only in Scholaris green on mint circle capsule.
/// Retains full Semantics accessibility announcement and >=44pt touch target.
/// Tapping restores the full 4-tab dock.
class _StudentNavCompactControl extends StatefulWidget {
  const _StudentNavCompactControl({
    super.key,
    required this.tabIndex,
    required this.label,
    required this.glyph,
    required this.onExpand,
    required this.itemHeight,
    this.onFocusChange,
  });

  final int tabIndex;
  final String label;
  final StudentNavGlyph glyph;
  final VoidCallback onExpand;
  final double itemHeight;
  final ValueChanged<bool>? onFocusChange;

  @override
  State<_StudentNavCompactControl> createState() =>
      _StudentNavCompactControlState();
}

class _StudentNavCompactControlState extends State<_StudentNavCompactControl> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowFocusHighlight: (focused) => setState(() => _isFocused = focused),
      onFocusChange: (focused) {
        setState(() => _isFocused = focused);
        widget.onFocusChange?.call(focused);
        if (focused) {
          widget.onExpand();
        }
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ButtonActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onExpand(),
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => widget.onExpand(),
        ),
      },
      mouseCursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        label:
            '${widget.label} Tab. Navigation collapsed, tap to expand navigation',
        hint: 'Restores all navigation tabs',
        onTap: widget.onExpand,
        child: SizedBox(
          width: 56.0,
          height: widget.itemHeight,
          child: DecoratedBox(
            decoration: _isFocused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: context.colors.brand, width: 2.0),
                  )
                : const BoxDecoration(),
            child: ExcludeSemantics(
              child: PressableScale(
                scale: isReducedMotion(context) ? 1.0 : 0.94,
                onTap: widget.onExpand,
                child: Center(
                  child: StudentNavIcon(
                    widget.glyph,
                    color: studentNavSelectedGreen(context),
                    strokeWidth: 1.9,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudentNavItem extends StatefulWidget {
  const _StudentNavItem({
    super.key,
    required this.glyph,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.itemHeight,
    this.isAccessible = false,
    this.collapseProgress = 0,
    this.targetKey,
    this.onFocusChange,
    this.iconTurns = 0,
    this.semanticLabel,
    this.semanticHint,
  });

  final GlobalKey? targetKey;
  final StudentNavGlyph glyph;
  final String label;
  final double iconTurns;
  final String? semanticLabel;
  final String? semanticHint;
  final bool selected;
  final VoidCallback onTap;
  final double itemHeight;
  final bool isAccessible;
  final double collapseProgress;
  final ValueChanged<bool>? onFocusChange;

  @override
  State<_StudentNavItem> createState() => _StudentNavItemState();
}

class _StudentNavItemState extends State<_StudentNavItem>
    with SingleTickerProviderStateMixin {
  bool _isFocused = false;
  late final AnimationController _selection = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );

  @override
  void didUpdateWidget(_StudentNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected && !isReducedMotion(context)) {
      _selection.forward(from: 0);
    } else if (!widget.selected || isReducedMotion(context)) {
      _selection.stop();
      _selection.value = 1;
    }
  }

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(
      // High-contrast ink on glass; the selected tab turns brand green.
      end: widget.selected
          ? studentNavSelectedGreen(context)
          : context.colors.textPrimary,
    ),
    duration: isReducedMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    builder: (context, ink, _) => _buildItem(context, ink!),
  );

  Widget _buildItem(BuildContext context, Color ink) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isNarrow = screenWidth < 360;
    final isVeryNarrow = screenWidth < 340;
    final labelMetrics = TextPainter(
      text: TextSpan(
        text: widget.label,
        style: AppTypography.style(
          widget.selected ? AppTextRole.tabBar : AppTextRole.navigation,
          fontSize: kStudentNavBaseFontSize,
          letterSpacing: -.1,
          height: 1.25,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final centerOffset =
        (labelMetrics.height + (widget.isAccessible ? 1 : 2)) / 2;
    labelMetrics.dispose();

    return FocusableActionDetector(
      onShowFocusHighlight: (focused) => setState(() => _isFocused = focused),
      onFocusChange: (focused) {
        setState(() => _isFocused = focused);
        widget.onFocusChange?.call(focused);
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ButtonActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
      },
      mouseCursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.semanticLabel ?? '${widget.label} Tab',
        hint: widget.semanticHint ?? 'Switches to ${widget.label}',
        onTap: widget.onTap,
        child: SizedBox(
          key: widget.targetKey,
          height: widget.itemHeight,
          child: DecoratedBox(
            decoration: _isFocused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: context.colors.brand, width: 2.0),
                  )
                : const BoxDecoration(),
            child: ExcludeSemantics(
              child: PressableScale(
                scale: isReducedMotion(context) ? 1.0 : 0.94,
                onTap: widget.onTap,
                child: Center(
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isVeryNarrow ? 4.0 : (isNarrow ? 6.0 : 8.0),
                      vertical: widget.isAccessible ? 1.0 : 4.0,
                    ),
                    decoration: BoxDecoration(
                      color: widget.selected && widget.isAccessible
                          ? context.adapt(Color(0x1C555555))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: AnimatedBuilder(
                      animation: _selection,
                      builder: (context, child) => Transform.scale(
                        scale:
                            isReducedMotion(context) ||
                                !widget.selected ||
                                widget.isAccessible
                            ? 1
                            : 1 + .03 * math.sin(math.pi * _selection.value),
                        child: child,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Transform.translate(
                            offset: Offset(
                              0,
                              centerOffset *
                                  (widget.collapseProgress * 2).clamp(0, 1),
                            ),
                            child: AnimatedRotation(
                              turns: widget.iconTurns,
                              duration: isReducedMotion(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
                              curve: Curves.easeOut,
                              // Clean outline; the selected tab turns green
                              // on the gray pill.
                              child: StudentNavIcon(
                                widget.glyph,
                                color: ink,
                                size: widget.isAccessible ? 20.0 : 22.0,
                                strokeWidth: widget.selected ? 1.9 : 1.7,
                              ),
                            ),
                          ),
                          SizedBox(height: widget.isAccessible ? 1.0 : 2.0),
                          Opacity(
                            opacity: (1 - widget.collapseProgress * 2).clamp(
                              0.0,
                              1.0,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1.0,
                              ),
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.visible,
                                softWrap: false,
                                style: AppTypography.style(
                                  widget.selected
                                      ? AppTextRole.tabBar
                                      : AppTextRole.navigation,
                                  fontSize: kStudentNavBaseFontSize,
                                  letterSpacing: -.1,
                                  color: ink,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StudentQuickActionButton extends StatefulWidget {
  const _StudentQuickActionButton({
    required this.onTap,
    required this.size,
    required this.isHighContrast,
    this.isOpen = false,
    this.targetKey,
    this.onFocusChange,
  });

  final VoidCallback onTap;
  final double size;
  final bool isOpen;
  final GlobalKey? targetKey;
  final bool isHighContrast;
  final ValueChanged<bool>? onFocusChange;

  @override
  State<_StudentQuickActionButton> createState() =>
      _StudentQuickActionButtonState();
}

class _StudentQuickActionButtonState extends State<_StudentQuickActionButton> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    Widget content = Center(
      child: AnimatedRotation(
        turns: widget.isOpen ? .125 : 0,
        duration: isReducedMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: StudentNavIcon(
          StudentNavGlyph.add,
          color: context.colors.onSurface,
          size: 22,
        ),
      ),
    );

    Widget buttonSurface = widget.isHighContrast
        ? Container(
            key: const ValueKey('student-nav-quick-action'),
            decoration: BoxDecoration(
              color: context.colors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: context.colors.onSurface, width: 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 16,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: content,
          )
        : LiquidGlassPill(
            key: const ValueKey('student-nav-quick-action'),
            tintOpacity: kStudentNavDockGlassTintOpacity,
            child: content,
          );

    return FocusableActionDetector(
      onShowFocusHighlight: (focused) => setState(() => _isFocused = focused),
      onFocusChange: (focused) {
        setState(() => _isFocused = focused);
        widget.onFocusChange?.call(focused);
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ButtonActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
      },
      mouseCursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        label: widget.isOpen ? 'Close quick actions' : 'Quick actions',
        hint: 'Opens QR scan and document upload',
        onTap: widget.onTap,
        child: SizedBox(
          key: widget.targetKey,
          width: widget.size,
          height: widget.size,
          child: DecoratedBox(
            decoration: _isFocused
                ? BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: context.colors.brand, width: 2.5),
                  )
                : const BoxDecoration(),
            child: ExcludeSemantics(
              child: PressableScale(
                scale: isReducedMotion(context) ? 1.0 : 0.92,
                onTap: widget.onTap,
                child: Center(
                  child: AnimatedContainer(
                    duration: isReducedMotion(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    width: widget.size,
                    height: widget.size,
                    child: buttonSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
