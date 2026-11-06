# Provider & admin portal design audit

Date: November 6, 2026 · Asia/Manila
Scope: organization provider, individual provider, and platform-admin desktop portals (1280×800).
Method: live captures of the fictional-data preview entry points (`lib/dev/provider_preview`, `lib/dev/admin_preview`, built from the current working tree on `codex/typography-refinement`), plus a read-only code review against the Emil Kowalski design-engineering skills (`emil-design-eng`, `apple-design`) and AGENTS.md.
Status: audit only. No source changed.

## Summary

The foundations are good: shared card tokens, a neutral workspace theme, semantic typography roles, careful reduced-motion handling, and a well-built shell transition. The portals feel uneven because individual screens drifted away from those foundations. There are four page-header styles, four filter-control styles, five reds, many hard-coded colors and font sizes, and a few screens that still use the old pastel Material look. Fixing the **shared pieces** (page header, filter bar, metric tile, table row, dialog) will lift every screen at once. That beats polishing screens one by one.

## P0: wrong content or rule violations (fix first)

| Where | Problem | Fix |
| --- | --- | --- |
| `lib/admin/screens/admin_backup_screen.dart:337, 349, 398` (and the project ref near 288) | Shows `pg_restore` commands, a local Windows path, and a hard-coded "161 profiles / 167 auth users" evidence line in the product UI | Neutral copy plus a link to the runbook. Move commands and paths into docs |
| `admin_home_screen.dart:208-291` | "Live safety report dialog" in the top bar opens hard-coded demo data | Remove, or route it to the Reports & safety tab |
| `widgets/applicant_review_drawer.dart` (86 color literals; pastel chips at 908-927) and `admin_backup_screen.dart:509, 618-851` | The old seeded Material pastel palette that AGENTS.md forbids | Switch to `kWorkspaceInk`/`kWorkspaceMuted`/`kWorkspaceSubtle` and the `kOrgBadge*` status tokens |
| `applicant_review_drawer.dart:~2499` | `FittedBox` shrinks the decision button label at narrow widths and large text, which breaks the "never shrink text" rule | `Flexible` + `Text(maxLines: 2)`, or stack the buttons below a breakpoint |
| `admin_users_tab.dart:3043-3207` | Deactivate/Delete close the dialog before the request, have no error handling and no busy state, and show a successful deactivation as a red error | Keep the dialog open while busy, catch errors inline, use neutral success feedback (copy `admin_providers_tab.dart:422-540`) |
| `audit_trail_screen.dart:830` | Rows shrink on press but do nothing | Remove `PressableScale`, or open details on tap |

## Visual hierarchy, spacing and typography (from the live captures)

| Before | After | Why |
| --- | --- | --- |
| Four page-header styles: Analytics has an eyebrow plus a green title; Applications has a black title with no subtitle; Individual has an eyebrow plus "Hi, Elena"; Admin has a "SUPER ADMIN" chip plus a title. Admin users/scholarships/backup use their own 24/20/22 sizes | One shared `WorkspacePageHeader(title, subtitle, actions)`: `screenTitle` 700, muted `subtitle` 400, actions right-aligned on the same baseline. No eyebrows, no colored titles | One consistent anchor per page is the biggest single win for perceived quality |
| "Applications" and "Decisioning" are separate nav items that open the same list under different titles ("Incoming Applications" / "Grant Intake & Decisioning") | One "Applications" destination. Decisioning becomes its "Under review" filter | Two doors to one room makes users wonder what's different |
| "Average decision time: **Not available**" rendered in `metric` 700 at number size | Missing values in muted `body` 400 ("—" plus a caption explaining why) | Bold type should signal important data, not missing data |
| Admin overview hides "Platform statistics" in a collapsed disclosure | A compact metric strip shown by default under the attention cards | The most glanceable information shouldn't need a click |
| Four filter controls: white pills, charcoal pills, `ChoiceChip`, `FilterChip`. Several are `GestureDetector`s, which a keyboard can't focus | One `WorkspaceFilterBar` on `ChoiceChip` with charcoal selection, inheriting `workspaceTheme` | Consistency, plus keyboard and screen-reader support |
| Analytics uses Material outlined dropdowns with floating labels; other tabs use pill filters | The same filter bar, with dropdown-chips for "All time" / "All programs" | Material's floating labels read as form fields, not filters |
| Selectable KPI cards only change a 0.75px border to charcoal | A 1.5px charcoal border or a charcoal top bar | The current selection state is nearly invisible |
| Sentence case vs Title Case mixed ("No Applications in this View") | Sentence case everywhere | Calmer, more modern, and matches the rest of the app |
| "1 received · 0 decided · 1 active programs" | Proper plurals ("1 active program") | A small detail that compounds |
| Many odd font sizes (11.5, 13.5, 10–11 px advisory text); about 90 `fontSize:` literals each in analytics, disbursements and settings | A small type scale per role (e.g. 12 / 13 / 14 / 16 / 20 / 28), with each role carrying its default size | Fewer sizes gives a crisper, more deliberate rhythm |
| Spacing values chosen per screen | One 4-pt spacing scale (4/8/12/16/24/32/48), with fixed page padding and section gaps | Even spacing is most of what reads as "crisp" |

## Motion (emil-design-eng)

| Before | After | Why |
| --- | --- | --- |
| Analytics KPI cards replay a 0.4s spring stagger on every tab visit (`StaggeredListItem` has no seen-once guard) | No stagger on operational tabs, or reuse `OrgMetricCount`'s `PageStorage` once-guard | Screens used dozens of times a day shouldn't perform |
| `OrgMetricCount` count-up is 450ms | 250ms with `Cubic(0.23, 1, 0.32, 1)` | Keep UI motion under 300ms |
| Exits use `kEaseIn` (easeInCubic) in `TabContentCrossFade` and page routes | Exits use ease-out, shorter (about 150ms). Add a `kEaseOutStrong = Cubic(0.23,1,0.32,1)` token | ease-in feels sluggish at the moment the user is watching |
| Review drawer opens with a 350ms bouncy spring (ζ 0.8), which can show a gap at the right edge | Critically damped (ζ 1.0) at about 0.3s, or a 280ms strong ease-out; keep the 250ms exit | Drawers should land, not wobble |
| `PressableScale(0.97)` on 1,100px-wide cards and on Material buttons that already have ripples | Desktop: hover/pressed overlay on cards and Material buttons; keep the scale only for small custom controls | A 0.97 scale moves a wide card's edges by about 16px |
| No hover states anywhere in admin (`MouseRegion`/`onHover` used zero times) | `InkWell` rows with `hoverColor: kWorkspaceSubtle` and a click cursor | Desktop users expect hover feedback on interactive rows |
| Two sidebars with different selection timing (250ms ease-in-out vs 160ms) and a hard-coded hover color | One `WorkspaceNavItem`: 150ms ease-out, token hover, no scale | The same control should feel the same in every portal |
| `InkWell` over a white `Container` (`applications_oversight_screen.dart:964`) | Wrap in `Material(color: white, shape:…, clipBehavior: antiAlias)` | The ripple is currently painted underneath the white fill |

## P1/P2 structure and code health

- **Shared components to extract:** `WorkspacePageHeader`, `WorkspaceFilterBar`, `WorkspaceMetricTile(selectable:)`, `WorkspaceTableRow` (hover, cursor, tabular figures), `WorkspaceDialog` (one radius, Enter to confirm, busy button, destructive variant), `WorkspaceNavItem`, and `StatusTone` (bg/fg/dot). Org, individual and admin all reuse them.
- **Tokens:** one button radius, one hairline color (`kAdminHairline` → `kBorderLight`), one error red (there are five today), one dialog radius.
- **Placeholders kept by owner decision (Nov 6):** the analytics placeholder tiles (retention, first-gen, Laude tiers, "100% Active"), the admin "Showing 1 to N of N" footer, the "Database Connected" indicator, the users "bento" copy, and the fallback labels stay in place as stand-ins until real data exists. Polish their styling, but keep their content.
- **Destructive actions:** the provider Reject confirmation uses the green primary button. Use the error tone, and make the helper copy match the note requirement.
- **Tab state:** admin rebuilds every tab on navigation, so filters and scroll are lost. Use an `IndexedStack` or `PageStorageKey`s.
- **Giant files:** 2,500–3,400 lines each (disbursements, analytics, admin users, admin scholarships, review drawer, org settings). Split them into header, filters, table, row and dialogs as each screen is polished.

## Keep (don't regress)

- `OrgWorkspaceTransition`: 180ms in / 120ms out, a tiny slide, the outgoing view inert, and reduced-motion aware.
- `OrgMetricCount`: plays once, tabular figures, skips zero and reduced motion, and screen readers get only the final value.
- Review-drawer decisions can't double-submit, and the confirm dialog states the budget impact.
- The incoming-applications table switches to rows under enlarged text, and has search and real empty/skeleton states.
- The admin providers tab (master/detail, confirm step, live-region errors) is the model pattern for other tabs.

## Proposed order of work

1. **P0 fixes:** internal backup details (owner to confirm), demo dialog, pastel drawer, shrinking button label, broken user dialogs.
2. **Foundations:** a spacing scale, role default sizes, motion token fixes, and the shared components listed above.
3. **Apply them screen by screen:** org portal → individual portal → admin. Capture matched before/after screenshots at 1280×800 and with enlarged text.
4. **Font migration:** a separate, approved step (see open decision).

## Figma Make prototype comparison (Nov 6)

Source: `Scholarship Team Workspace.make` (React + Tailwind, 10 screens, commit `46ee6ec`). It uses the **same Geist font** as the current app, so its crisper feel comes from weights, layout and restraint, not from the font.

| Current portal | Prototype | Adopt? |
| --- | --- | --- |
| Titles and metrics at 700 | Titles 22–26px **600** with −0.02em tracking; metrics 22px 600 tabular; labels 500; body 400 at 13px; no 700 anywhere | Yes. This is the main source of the "crisp" look, and it requires changing the AGENTS.md role-weight rule |
| Separate cards for each metric, or metrics hidden in a disclosure | One bordered metric strip with vertical dividers, each with a label, a value and one supporting line | Yes |
| A single "1 application awaiting review" card | A "Needs attention" list: one row per issue, a short explanation, and its own action button (Decide / Assign reviewers / Review list) | Yes, using only events the backend actually records |
| Lists built from stacked cards | One container with hairline row dividers, initials avatars, and right-aligned muted due dates | Yes |
| A plain nav list | Org switcher, ⌘K search, count badges, and an "Active programs" list with colored dots and counts | Counts and program list: yes. ⌘K search and org switcher: later |
| Motion: stagger and count-ups | Almost none: `transition-colors` only | Yes. Matches the emil-design-eng guidance for daily-use tools |
| ₱ amounts, Philippine names | $ amounts, US names, "Spring/Fall" cycles | No. Keep ₱, PH context and semester terms |
| Real recorded features only | Shows funding committed/available, finance handoff, automatic reminders, "faster than fall" trends | Only where the feature exists, or as clearly marked placeholders |

## Open decision: fonts

Owner is choosing between:

- **SF Pro (iOS) + Inter (Android and web).** Crisp. SF Pro is the iOS system font, so nothing is bundled. Inter is OFL-licensed and has strong numerals for tables.
- **SF Pro Rounded + Open Runde.** Friendlier and softer. Open Runde is a rounded Inter, designed to match SF Pro Rounded.

Recommendation: **SF Pro + Inter**, because the goal is a crisp look and the portals are data-heavy. Either way, this replaces the November 4 universal-Geist rule in AGENTS.md and its guard tools (`tools/check_typography.mjs`), so it needs an explicit owner sign-off first.
