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
**Everything below is done and verified but NOT committed.** The full suite was green (1,472 tests); the analyzer and typography gates were clean.

1. **Workspace polish** (provider, org and admin): layout and number-format fixes; Home lists capped with "View all"; a metric strip that never breaks numbers or words; readable audit labels; trend charts (`lib/features/provider/presentation/workspace/ws_trend_chart.dart`) on admin Analytics, org Reports and the Home sparkline; `wsFirstName`; an admin preview that fakes every screen (`lib/dev/admin_preview/admin_preview_data.dart`).
2. **Student Home pass:** kept 3 tiles, a slim shared `ScholarshipCard`, one meaning per color, sentence case, the mascot waves once.
3. **All-screens student polish** (batches 1 and 2): auth and recovery, profile setup, profile, settings, the safety report, Discover, detail, Saved, the QR scanner, the Tracker and receipt, Chat, the tour, the dock and notifications. Fixed real bugs: the Chat intro "4 of 3" overshoot, the tour naming the wrong companion, and fake actions (now hidden). The full change list is in the "Student Home visual polish (discuss first)" session transcript.
   - A subagent ran `dart format` over three provider files (formatting only). **Ask the owner: keep or revert.**

## Next steps, in order
1. **Commit** with the owner's OK, in three clean commits (workspace polish / student Home pass / all-screens student polish). Stage only those files; the tree has many unrelated untracked docs, builds and archives. End messages with the attribution line the harness provides.
2. **"Up to date" tile fix:** the agreed logic counts every open scholarship closing within 14 days, matches included, and the section header becomes "Closing soon" with no number. It also stops dropping a scholarship at midnight on its deadline day. It waits on commit 1. There's a plan in a side session's `closing-soon-tile.md`. Separately: the dashboard sets "now" once and pull-to-refresh doesn't reset it.
3. **Dark mode** (agreed next, in a fresh session). There are about 3,500 hard-coded colors and no theme support yet. Plan: (a) a foundation of semantic tokens with light and dark values plus a System / Light / Dark setting, with an AGENTS.md rule update approved by the owner (it currently requires white canvases), shown on one or two screens first; (b) workspaces next, since they share one `WsColors` kit; (c) the student app screen by screen. The landing page and the CAPTCHA page stay light.
4. A real-device check (SF Pro, touch) at the next IPA.

## How to verify (Windows, Git Bash)
- Previews: `.claude/launch.json` has `provider-preview` (port 5301) and `admin-preview` (port 5302). Rebuild with `flutter build web -t lib/dev/<provider|admin>_preview/main.dart --no-tree-shake-icons -o <folder from launch.json>`. Provider preview options: `?type=individual`, `?tab=N`, `?data=worst|empty|one|huge`, `?textScale=2`. The student preview is `lib/dev/student_regression_preview/main.dart`.
- Gates: `node tools/check_typography.mjs`, `node --test tools/check_typography.test.mjs`, `flutter analyze lib`, and `flutter test` (about 6 minutes; run it in the background).

## Prompt for the new account
> Read `docs/handoff/2026-11-09-claude-handoff.md` and `AGENTS.md`, then continue from "Next steps" step 1. Ask me before committing, and ask whether to keep the formatting-only changes in the three provider files.
