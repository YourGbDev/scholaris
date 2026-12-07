# Scholaris development guide

Moved from the README on November 10, 2026 so the README can stay short and
product-first. Read [AGENTS.md](../AGENTS.md) before changing UI or producing an
IPA; it overrides anything here.

## Core transaction

1. An organization admin publishes a scholarship.
2. A student completes their profile and submits an application with the required documents.
3. A separate organization reviewer evaluates the application and endorses it for a decision.
4. The organization admin approves or rejects the endorsed application.
5. The student sees the final status, decision letter, and in-app notification.

Organization roles are enforced through trusted membership and backend authorization. Reviewers cannot make final decisions. Platform-admin awarding is a separate transition after approval.

## Platforms and current scope

| Surface | Intended use |
| --- | --- |
| Student app | iPhone/mobile; web previews for development and browser checks |
| Organization portal | Desktop web: scholarships, applicant review, capacity, activity, and reviewer assignments |
| Reviewer/staff portal | Desktop web: organization-scoped evaluation and endorsement |
| Individual-provider portal | Desktop web; inspect existing implementation before assuming feature parity with the organization portal |
| Platform/super-admin portal | Desktop web: platform administration |
| Landing page | Public-facing static website; local preview does not mean it is deployed |

## Database migrations

Migrations in `supabase/migrations/` are applied by hand in the Supabase
dashboard SQL editor, so the dashboard's migration history is empty. Check
what is live by querying for each migration's objects before applying
anything, never apply a migration twice blindly, and mind later migrations
that redefine the same function (re-apply the newer definition afterwards).
As of November 10, 2026, migrations through `0044` were confirmed live; `0045` (fictional demo scholarship names) was written that day, so check whether it has been run.

## Stack and source layout

- Flutter and Dart; the Dart constraint is `^3.13.1` in `pubspec.yaml`.
- Riverpod for state management and GoRouter for navigation.
- Supabase Auth, PostgreSQL/RLS, and private Storage for backend services.
- Freezed and JSON Serializable for generated models.
- Node.js for the local landing server and database test harnesses.

| Path | Contents |
| --- | --- |
| `lib/app/` | App configuration, routing, shared setup |
| `lib/features/` | Student, provider, application, profile, and administration features |
| `assets/` | App illustrations, mascots, fonts/animations as declared in `pubspec.yaml` |
| `landing/` | Static landing page, styles, scripts, images, and local server |
| `supabase/migrations/` | Versioned SQL changes; inspect remote execution evidence before applying |
| `supabase/tests/` | Database regression checks |
| `test/` | Flutter unit, widget, and workflow tests |
| `tools/` | Test and verification harnesses; inspect prerequisites and mutation scope first |
| `docs/` | Plans, task cards, coordination, and verification reports |

## Local development

Use a Flutter installation compatible with `pubspec.yaml`, a supported browser for web development, and Node.js for the landing server. Native iOS compilation requires macOS and Xcode; the existing GitHub Actions workflow provides the project's cloud build path.

1. Inspect the current branch and working tree. Preserve existing changes.
2. Obtain authorized local Supabase client configuration from the project owner. `lib/app/supabase_config.dart` is intentionally ignored by Git; it defines `SupabaseConfig.url`, `SupabaseConfig.anonKey`, and `SupabaseConfig.resetPasswordRedirect`. Do not paste credentials into chat or commit the file. A fresh clone/worktree may not build until this local file is provisioned.
3. Install dependencies and run the app:

```sh
flutter pub get
flutter run -d chrome --web-port 5000
```

Only regenerate models when the changed sources require it, and inspect the resulting generated-file diff:

```sh
dart run build_runner build --delete-conflicting-outputs
```

For a connected supported mobile device, inspect `flutter devices` and use `flutter run -d <device-id>` on a suitable host. A Windows machine does not build native iOS locally.

### Landing preview

In a separate terminal:

```sh
node "C:/Users/Windows 11/.codex/worktrees/auth-tour-polish/scholaris/landing/serve.mjs"
```

Open `http://localhost:8080`. Use the latest approved `codex/auth-tour-polish` checkout above; verify its branch/commit before starting. The obsolete `C:/scholaris/landing/serve.mjs` launcher was intentionally removed on November 5, 2026. The server serves static files and redirects configured application entry routes to the Flutter web server on port `5000`. `PORT`, `FLUTTER_PORT`, and `FLUTTER_HOST` can override the local server settings. This is a development server, not a hosting deployment configuration. Check existing listeners before starting or stopping a server used by another agent.

## Verification

Run checks appropriate to the change; these commands are examples, not claims that every suite has just passed:

```sh
flutter analyze lib/ test/features/
flutter test
node tools/check_typography.mjs
node --test tools/check_typography.test.mjs
flutter build web --release
```

UI work also requires actual-browser checks at `360×800` and `440×956` for students and `1280×800` for desktop portals. Test loading, empty, error, keyboard, and reduced-motion behavior. Headless widget tests, API scripts, browser previews, and physical iPhone testing are separate evidence categories. Dark mode: `test/dark_mode_capture_test.dart` with `--dart-define=DARK_CAPTURE_DIR=<folder>` writes light/dark PNGs.

Database harnesses may require local dependencies and a disposable PostgreSQL instance. Genuine concurrency testing uses independent database connections; one PGlite instance is not multi-session evidence. Inspect each harness before running it: do not assume a test is local or read-only. Mutating remote tests require authorization and recorded disposable fixtures.

## Data and security rules

- Decisions persist evaluation/history, authenticated actor, timestamps, and final student notifications. Failed or zero-row operations must not display success. All messages stay inside the application; no browser alerts.
- Approved and awarded applications each occupy one slot. Endorsement and rejection occupy none; awarding an approved application does not consume an additional slot. Students can withdraw pending applications, not approved/awarded ones.
- School-restricted submissions require a matching declared `school_id`. Ambiguous/unmatched legacy school text is preserved without assuming a campus. Declaration is not enrollment verification.
- Private documents and applicant records stay scoped to authorized users and organizations. Never weaken RLS or use port/email/name heuristics as authorization.
- Inspect default grants as well as policies. Use NULL-safe authorization and server-bound actor identity; RPC-only writes must not be bypassable through direct table operations.
- Providers an applicant applies to see the applicant's self-declared family income (reviewers verify it). Never write copy that claims providers only see an income tier.
- Students under 18 must record guardian consent before sharing family income or saving proof of income (migrations `0042`, `0044`).
- Never publish passwords, service-role keys, tokens, applicant records, or private configuration. No shared demo passwords are documented here.

## Collaboration and skills

Read [CLAUDE.md](../CLAUDE.md) (formerly GEMINI.md) for project operating rules. It documents the current ownership split: Codex leads UI/browser verification and approved Supabase execution; Architect coordinates specialist backend work and testing.

Skills are selected by task, not all loaded together. Read the actual `SKILL.md`, preserve user-approved scope/design, and report missing skills honestly. Superpowers supplies process skills; Ponytail encourages focused changes; Apple/Emil, Taste, and Impeccable cover relevant design tasks. Caveman remains optional and off by default. Skills do not grant release, remote database, delegation, or configuration permissions.

Installation and discovery depend on the AI environment and current worktree. Editing these documents does not install skills or enable startup hooks. See [OpenAI's skill documentation](https://developers.openai.com/codex/skills) for Codex's skill mechanism. Other agents must use their own supported discovery mechanism.

Plans and task cards are under `docs/plans/` and `docs/tasks/`; reports are under `docs/reports/`. Worktrees do not share uncommitted files. Do not copy a stale guide over an active worktree's local notes. Coordinate adoption of updated instructions with Architect.

## iOS builds and release boundaries

[The iOS workflow](../.github/workflows/build_ios.yml) builds an unsigned app bundle, packages a sideloadable `Scholaris.ipa`, and uploads the `Scholaris-iOS-App` artifact. Signing/installation is a separate step, currently performed with Sideloadly.

The workflow runs on manual dispatch and on pushes to `main` and `master`; an authorized push can therefore trigger a build automatically (macOS runner minutes count heavily against a private repository's free allowance). Confirm scope before pushing. A successful artifact does not prove installation or on-device behavior. Student-facing Flutter changes need a new IPA; static landing-page changes alone do not.

All contributors and build agents, including Archi, must follow [AGENTS.md](../AGENTS.md). App text uses system **SF Pro** on native iOS and bundled **Inter** elsewhere, and **every IPA must enable CAPTCHA**. Manual iOS workflow runs must explicitly use `captcha_enabled=true`; verify the compiled settings and report device CAPTCHA/login testing honestly. Never disable CAPTCHA to work around a login problem.

Remote migrations, fixture cleanup, pushes, deployment, and builds must follow the user's current authorization. Keep downloaded IPA/ZIP files, private configuration, and scratch evidence out of focused commits. See the [three-role transaction-cycle report](reports/2026-10-19_three_role_transaction_cycle.md) and the latest specialist evidence for verified scope and remaining gaps.

## Backend deployment notes (October 20, 2026)

Migration `0026` was applied through the authenticated Supabase dashboard on **20 October 2026**, using source commit `aa97ecb41ade7610575db04f9e22204223fded72`. Read-only schema, backfill, privilege, and preservation checks passed. This is not a production-readiness claim.
