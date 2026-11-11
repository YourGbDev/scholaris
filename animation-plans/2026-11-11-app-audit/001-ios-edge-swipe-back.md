# 001 — iOS edge swipe-back (interactive pop gesture)

- Stamped at commit: `762f818` (branch `claude/workspace-redesign`)
- Severity: HIGH (missing native gesture on the most-used push screens)
- Category: Missed opportunity / Interruptibility (gesture-driven navigation)
- Status: TODO

## Problem

On iOS, swiping from the left edge does nothing on pushed screens such as
Scholarship detail. Users must reach the back arrow at the top left.

Root cause: every push transition is custom, and Flutter only attaches the
iOS back-swipe gesture detector inside `CupertinoPageTransitionsBuilder` /
`CupertinoPageRoute` / `CupertinoPage`. The app replaces all of them:

1. `lib/shared/theme/app_theme.dart` ~line 331 — the global theme maps
   `TargetPlatform.iOS: ScholarisPageTransitionsBuilder()`, so every
   `MaterialPageRoute` (19 usages) loses the gesture.
2. `lib/app/router.dart` ~line 581 — `_scholarisSlidePage` returns a go_router
   `CustomTransitionPage`, which never has the gesture. Used by `/saved`,
   `/scholarship/:id`, `/scan-qr`, `/application/:id`, `/submission-receipt`
   and others (grep `_scholarisSlidePage(`).
3. `lib/shared/theme/app_motion.dart` ~line 462 — `ScholarisPageRoute` extends
   bare `PageRoute` with its own `buildTransitions` (4 usages).

## Target behaviour

- iOS only: pushed screens use the native Cupertino push (parallax slide) and
  the left-edge swipe follows the finger, can be cancelled mid-swipe, and
  completes on release velocity. This is the platform's own animation and
  gesture; do not hand-roll a GestureDetector.
- Android, web, desktop: unchanged (keep the current 250ms slide + fade).
- Reduced motion on iOS: Cupertino route still works; the gesture stays
  available (it is user-driven, not decorative).
- `_fadeRisePage` (ceremony, login, intro, first-run) stays unchanged: those
  are not back-navigable stacks.

## Steps

1. `lib/shared/theme/app_theme.dart`, inside `pageTransitionsTheme`:
   change only the iOS entry to
   `TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),`
   (import `package:flutter/cupertino.dart` if not already). Leave the other
   platforms on `ScholarisPageTransitionsBuilder()`. Keep the map `const`.
2. `lib/app/router.dart`, `_scholarisSlidePage`: change its return type to
   `Page<void>` and at the top add:
   ```dart
   if (defaultTargetPlatform == TargetPlatform.iOS && !kIsWeb) {
     return CupertinoPage<void>(key: state.pageKey, child: child);
   }
   ```
   (import `package:flutter/foundation.dart` and `package:flutter/cupertino.dart`).
   Keep the existing `CustomTransitionPage` return below it unchanged.
3. `lib/shared/theme/app_motion.dart`, `ScholarisPageRoute`: on iOS it must
   carry the gesture. The smallest change is to make it delegate to the
   theme: change `extends PageRoute<T>` to `extends MaterialPageRoute<T>`,
   pass `builder` and `settings` to `super`, and delete its overrides of
   `barrierColor`, `barrierLabel`, `maintainState`, `buildPage` and
   `buildTransitions`. Keep `transitionDuration` /
   `reverseTransitionDuration` overrides ONLY for non-iOS (return
   `super.transitionDuration` on iOS so the native timing is used).
4. Check that no pushed screen blocks the gesture: grep `PopScope(` under
   `lib/features`; a `PopScope(canPop: false)` disables the swipe on that
   screen by design (dialogs, home root). `scholarship_detail_screen.dart`
   has none — keep it that way.

## Out of scope

- Do not change Android/web/desktop transitions, `_fadeRisePage`,
  `ws_review_page.dart`'s PageRouteBuilder, the student dock or tab switches.
- Do not add a full-screen (anywhere) swipe; edge swipe matches iOS.

## Verification

- `flutter analyze` clean; run existing route/navigation tests
  (`flutter test test/`), especially `student_home_fold_test.dart`.
- Physical iPhone (sideload build): open a scholarship from Home and from
  Discover, swipe from the left edge slowly → page follows finger, release
  halfway → snaps back; quick flick → pops. Repeat on Application detail,
  Saved, Submission receipt.
- Feel-check: the previous screen should parallax in behind; the dock must
  not flicker during the swipe.
- Android device/emulator: back transitions look exactly as before.
- Label iOS device verification pending if no device is available.
