# Handoff: continue Scholaris (updated Nov 9, 2026, late)

Read this whole file first, then `AGENTS.md` (binding project rules). This file also carries the owner context that lived in Claude's local memory, so it works from any account or tool.

## Owner context
- Scholaris (Flutter) started as a graded AppDev project (top grade across all sections) and is now the owner's capstone. The goal is a Play Store and App Store release; an eGov hackathon is planned for 2027.
- The current phase is **UI polish only**. Agree direction before changing code: present findings, confirm with quick choices (AskUserQuestion with small ASCII previews works well), then implement.
- **Placeholder figures are intentional** in the portals AND the student app (for example "₱480M+ Active Grants", "740+ grants", the "90%+" badge, "Trending grants", sample tags and requirements, the settings phone number). Restyle them; don't delete them or add "Sample" badges. They must be replaced or removed before a public release, and the "RA 10173 Compliant" badge must never ship unverified.
- Before release: Data Privacy Act/NPC duties (grades, income, IDs), consent for minors, store privacy labels, Apple's in-app account deletion requirement, and real scholarship data.
- The owner watches usage: run subagents on **Sonnet 5.5**, prefer zoomed crops over full screenshots, filter command output, and start a fresh session per big task.
- Any IPA is built by "Archi" (Gemini on Orca) following AGENTS.md's CAPTCHA rules, after dark mode is done.

## Status (repo `C:\scholaris`, branch `claude/workspace-redesign`, last commit `3128648`)
**Everything below is done, verified and COMMITTED** (`d4b4fd7` workspace, `dde5ed4` student; the formatting-only changes were kept). The full suite was green (1,472 tests); the analyzer and typography gates were clean.

1. **Workspace polish** (provider, org and admin): layout and number-format fixes; Home lists capped with "View all"; a metric strip that never breaks numbers or words; readable audit labels; trend charts (`lib/features/provider/presentation/workspace/ws_trend_chart.dart`) on admin Analytics, org Reports and the Home sparkline; `wsFirstName`; an admin preview that fakes every screen (`lib/dev/admin_preview/admin_preview_data.dart`).
2. **Student Home pass:** kept 3 tiles, a slim shared `ScholarshipCard`, one meaning per color, sentence case, the mascot waves once.
3. **All-screens student polish** (batches 1 and 2): auth and recovery, profile setup, profile, settings, the safety report, Discover, detail, Saved, the QR scanner, the Tracker and receipt, Chat, the tour, the dock and notifications. Fixed real bugs: the Chat intro "4 of 3" overshoot, the tour naming the wrong companion, and fake actions (now hidden). The full change list is in the "Student Home visual polish (discuss first)" session transcript.
   - A subagent ran `dart format` over three provider files (formatting only). **Ask the owner: keep or revert.**

## Next steps, in order
1. ~~Commit~~ done. Stage only task files in future commits; the tree has many unrelated untracked docs, builds and archives.
2. ~~"Up to date" tile fix~~ **done (uncommitted)**: the tile counts every open scholarship closing within 14 days, matches included (`DashboardInfo.closingSoonCount`); the list below still leaves out matches; the header is "Closing soon" with no number; a scholarship stays listed all of its deadline day (`isDeadlinePassed`); pull-to-refresh re-reads the clock (`dashboardReferenceNowProvider` is invalidated).
3. **Dark mode** **done (uncommitted)**. Step (a): Owner choices (Nov 9): a `ScholarisColors` ThemeExtension read as `context.colors.<token>`; the near-black palette; pilot on student Home + Settings; keep the earlier `dart format` changes. Built: `lib/shared/theme/scholaris_colors.dart`, `appearance_provider.dart` (System / Light / Dark, saved in shared_preferences, gated by `--dart-define=SCHOLARIS_DARK_MODE=true`), `scholarisDarkTheme()`, the Settings "Appearance" section, migrated Home, the scholarship card, header shortcuts, the dock and the glass pill; the AGENTS.md "Dark mode" rule; `test/dark_mode_foundation_test.dart`. Student preview: `?appearance=dark`. **Steps (b) and (c) done too (uncommitted), Nov 9 late.** A codemod converted ~3,200 color references in 129 files: shared tokens to `context.colors`, everything else to `context.adapt(...)` (an algorithmic dark variant that leaves light mode untouched). Sonnet subagents fixed helpers without a context. Follow-ups fixed: `workspaceTheme`, `wsPanel`, `WsText` default colors, input decorations, status chips, toasts and skeletons in `app_motion.dart`, colors read after `await` (palette snapshots), and a hint string that one rewrite corrupted. Dark mode is now on by default (`SCHOLARIS_DARK_MODE=false` is the kill switch), with Appearance controls in student Settings and in organization, individual and admin settings. The CAPTCHA dialog is pinned light. Captures: `test/dark_mode_capture_test.dart`. Every string literal was checked against the pre-codemod backup and is unchanged. **Still to do:** a real-device check in both modes at the next IPA. A few painters stay light by design (the swipe-cue hand, the avatar faces, the spotlight scrim).
4. A real-device check (SF Pro, touch) at the next IPA.

## How to verify (Windows, Git Bash)
- Previews: `.claude/launch.json` has `provider-preview` (port 5301) and `admin-preview` (port 5302). Rebuild with `flutter build web -t lib/dev/<provider|admin>_preview/main.dart --no-tree-shake-icons -o <folder from launch.json>`. Provider preview options: `?type=individual`, `?tab=N`, `?data=worst|empty|one|huge`, `?textScale=2`. The student preview is `lib/dev/student_regression_preview/main.dart`.
- Gates: `node tools/check_typography.mjs`, `node --test tools/check_typography.test.mjs`, `flutter analyze lib`, and `flutter test` (about 6 minutes; run it in the background).

## Prompt for the new account
> Read `docs/handoff/2026-11-09-claude-handoff.md` and `AGENTS.md`, then continue from "Next steps" step 2 (the tile fix), then dark mode. Ask me before committing.
