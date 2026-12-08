# Scholaris mandatory project rules

These rules apply to every contributor and agent, including Codex and Archi. Read them before changing UI or producing an IPA.

## Typography: SF Pro (iOS) + Inter with semantic roles

- `lib/shared/theme/app_typography.dart` is the single authority for font families and role weights. Use `AppTypography.style(AppTextRole.<role>, ...)`; do not define font families or weights independently in components or restore legacy font helpers.
- User-approved November 6, 2026 (supersedes the November 4 universal-Geist rule): native iOS uses the system **SF Pro** faces (`CupertinoSystemText` below 20pt, `CupertinoSystemDisplay` at 20pt+); Android, web (including iOS Safari) and desktop use locally bundled **Inter** (`Inter`). `AppTypography.resolveFontFamily` is the only place this switch lives. Do not restore Geist, rounded faces, or runtime font downloads.
- Exact default weights (user-approved November 9, supersedes the November 6 semibold cap): **700** `display`, `screenTitle`, `cardTitle` (scholarship names must lead their card); **600** `sectionTitle`, `metric`, `tabBar` (student floating tab-bar labels on glass); **500** `button`, `bodyEmphasis`, `label`, `navigation`, `badge`; **400** `subtitle`, `body`, `caption`, `input`, `placeholder`. Body and supporting text stay regular; no default weight above 700. Large titles and metrics (20pt+) get about -0.02em tracking and metrics get tabular figures by default, unless the caller sets them.
- Apply these roles to every student, provider and admin surface, onboarding/tours, chat, dialogs, sheets, forms, validation messages, navigation, receipts, and previews. Use `applyScholarisTypography` when a standalone preview needs its own base theme.
- Choose roles by actual purpose, not by old weights, text size, or whether a string happens to contain digits. Shared helpers with mixed purposes accept an explicit semantic role. Supporting text stays quieter than headings; important amounts and metrics use `metric`.
- Preserve existing font sizes, heights, tracking, colors, spacing, component dimensions and geometry. Correct only verified rendering issues, documenting the problem and correction. Do not shrink text, replace text with images, clamp system text scaling, or redesign screens to conceal overflow.
- Preserve Flutter text scaling and system Bold Text. System-requested bolding and essential missing-glyph/emoji fallback are accessibility exceptions; other semantic exceptions require documented justification. Platform-owned keyboards/system UI are outside the app-owned typography requirement.
- Bundle the genuine Inter font assets (`assets/fonts/inter`, OFL) with their license; do not download fonts at runtime. Register 400/500/600/700. SF Pro is never bundled; iOS supplies it.
- Before handoff, run `node tools/check_typography.mjs`, `node --test tools/check_typography.test.mjs`, the semantic typography tests, and relevant UI tests. Compare matched before/after captures, including narrow layouts and enlarged text. Native iOS and Android rendering need genuine platform captures; a simulated target-platform override or video alone does not prove the actual font family. Label unavailable platform checks pending.

## Consistent content-card surfaces

- Full-size content cards use the shared scholarship-card treatment: `kRadiusCard` (26 px), `kCardBorderCrisp` (0.75 px neutral-gray border, strengthened November 3 for visibility on white), and `kCardElevationCrisp` (soft ambient shadow). Reuse `kSoftCardDecoration` rather than introducing another neutral card style.
- Keep outer Material/InkWell/clip corners aligned with the card decoration. Preserve meaningful status borders and colors. Buttons, fields, pills, icon containers and nested rows keep their purpose-specific shapes; they are not full-size cards.
- Use the shared card tokens in role-specific themes as well. Verify narrow layouts and enlarged text when changing padding.
- White search fields and light controls must retain visible neutral edges. Keep purpose-specific shapes and semantic status colors. Header notification/settings shortcuts sit in the shared `LiquidGlassPill` capsule (solid since November 9) with a visible outline on white and a high-contrast fallback; do not replace them with a borderless capsule or bare icons (target students preferred the capsule, Nov 9). Home keeps its Scholaris logo and name row (owner decision, like major consumer apps). Home quick-stat tiles keep a small icon beside the number, drawn from the Hugeicons stroke-rounded set like the tab bar.
- Provider entry pages and workspace canvases use white, including loading/access-error surfaces. Student authentication/recovery pages retain their white canvas and outlined fields. Landing keeps its existing warm off-white section canvas; do not flatten its composition as a side effect of app surface changes.

## Dark mode

- User-approved November 9: the app gets a System / Light / Dark appearance setting (default System). The white-canvas rules in this file describe **light mode** and still apply there unchanged.
- Dark mode uses the near-black neutral palette: `#0B0B0C` canvas, `#161618` cards, `#26262A` card/field edges, `#EDEDED` primary text, `#A1A1A1` supporting text, lightened brand green `#4CA675` for text, icons and filled buttons (with near-black text on fills). Status colors stay meaningful but desaturated. Cards keep a visible edge instead of a shadow.
- `lib/shared/theme/scholaris_colors.dart` is the single source of light/dark color values. Shared colors are `ScholarisColors` tokens (`context.colors.<token>`); their light values must equal the legacy `k*` constants. Legacy one-off colors go through `context.adapt(color)`, which returns the color unchanged in light mode and `scholarisDarkVariant(color)` in dark mode. Never wrap a color that is already dark-specific in `adapt`, and never write a new bare color literal in a widget: use a token, or `context.adapt` for a genuine one-off.
- In an `async` method, don't read `context.colors`/`context.adapt` after an `await` (the widget may be gone): snapshot `final palette = context.colors;` at the top. Shared workspace helpers take a context for dark mode: `wsPanel(context: context)`, `wsInputDecoration(context: context)`, `ApplicationStatusUi.of(status, context: context)`.
- Dark mode is on in every build since November 9 (Appearance control in student Settings and in organization, individual and admin settings). `--dart-define=SCHOLARIS_DARK_MODE=false` is a kill switch that forces light and hides the control. Previews take `?appearance=dark|light|system` (student) or `?appearance=dark` (provider/admin).
- The landing page and the CAPTCHA dialog/challenge page stay light. Mascot and avatar artwork is not recolored for dark mode.
- Verify both modes with `test/dark_mode_capture_test.dart` (`--dart-define=DARK_CAPTURE_DIR=<folder>` writes PNGs) and on a real device.

## Quiet student surfaces

- User-approved November 3: student page canvases use `kStudentCanvas` (white); ordinary inset rows use neutral `kStudentSurfaceSubtle` and `kStudentDivider`. Keep the open white mascot hero and meaningful status colors. Guide scrims are neutral black, with white speech bubbles.
- User-approved November 9: the student dock is one connected floating capsule (Home, Discover, Tracker, Profile, Add). `StudentNavIcon` uses the Hugeicons free stroke-rounded set (`hugeicons` 1.2.0, MIT) with high-contrast ink; the selected tab turns brand green on a solid gray pill. The bar has no drop shadow, and since November 9 no glass: `LiquidGlassPill` (dock, collapsed pill, header shortcuts) is a solid surface in both modes (light white with a 1.2px `#D3D8D6` outline, dark `#1C1C1F` with a 1.2px `#3A3A40` outline), with no blur, sheen or gradient rim; high contrast strengthens the outline. It sits lower (`studentDockBottomInset`: safe bottom − 14, min 10) so the first Home scholarship card is fully visible (`test/student_home_fold_test.dart`). The bar is compact: 58pt tall, max 400pt wide (24pt side margins from 390pt screens), centred, 2pt icon-label gap. On scroll it collapses back to the original left anchor (the 16pt dock-row margin; `test/student_dock_collapse_anchor_test.dart`); the Add glyph gets +0.6 stroke to match the other icons. Scroll collapse uses `kStudentDockCollapseDuration`/`kStudentDockCollapseCurve` (340ms iOS-style deceleration) with eased item fades. Large-text accessible layout keeps the standalone + above the 2×2 grid.
- Match details describe actual matched criteria without simulated percentages or selection predictions. Profile completeness describes saved profile fields, not scholarship eligibility or invented grant counts. Requirements use quiet rows with genuine readiness labels; preserve neutral eligibility chips.

## Neutral operational workspaces

- User-approved November 3: individual provider, organization and admin workspaces use white canvases, neutral supporting surfaces, and charcoal-selected filters through the shared workspace theme. Keep the semantic SF Pro/Inter typography and visible crisp card/control edges. Do not restore seeded Material pastel chips, decorative green/blue/cream panels, or category-colored metric tiles.
- User-approved November 6: the organization and individual provider workspaces are being rebuilt to the "Scholarship Team Workspace" Figma Make prototype (structure, hierarchy, spacing, row-based lists, three-pane applicant review). Individual providers get the same workspace without team/reviewer management. Keep existing data providers, authorization and decision safeguards; replace the old layouts rather than restyling them. See `docs/reports/2026-11-06-portal-design-audit.md`.
- Preserve green primary actions/navigation and meaningful success, warning, error, decision, safety and chart-series indicators. Informational guidance and ordinary metadata stay neutral; color does not substitute for a status label.

## Every IPA must enable CAPTCHA

- **CAPTCHA is mandatory for every Scholaris IPA, including development, demo and sideload builds. Never build or hand off an IPA with CAPTCHA disabled.** Authentication must remain usable with the backend's CAPTCHA requirements.
- Prefer the existing `.github/workflows/build_ios.yml`. For manual runs explicitly set `captcha_enabled=true` and select the intended release branch/commit.
- A direct Flutter iOS build must provide all three existing production settings:
  - `--dart-define=SCHOLARIS_CAPTCHA_ENABLED=true`
  - `--dart-define=SCHOLARIS_CAPTCHA_SITE_KEY=<existing configured site key>`
  - `--dart-define=SCHOLARIS_CAPTCHA_PAGE_URL=https://scholaris-captcha.pages.dev/captcha_challenge`
- Preserve the native CAPTCHA WebView, current configured site key, challenge page and Supabase authentication configuration. Do not invent replacement keys or expose secrets in reports.
- Verify the actual compiler/build log includes the enabled flag and the expected key/page settings. Run `node tools/test_ios_captcha_build_config.mjs` and the CAPTCHA gate/mobile protocol tests when available. A default setting or a successful archive operation is not sufficient proof of the actual build configuration.
- Complete CAPTCHA and log in using the built IPA on a physical device when available. If device access is unavailable, explicitly label that verification pending; never claim login was tested. If CAPTCHA/login fails, diagnose and fix the configuration. Do not bypass the problem by disabling client CAPTCHA or server enforcement.
- Handoff must identify the exact source/release commit, version/build number, workflow run, IPA location and SHA-256, CAPTCHA build-log evidence, and device login verification status.

## Preserve unrelated work

- User-confirmed November 5: the canonical landing page is the latest approved `codex/auth-tour-polish` version in `C:/Users/Windows 11/.codex/worktrees/auth-tour-polish/scholaris/landing` (approved baseline `a6600ee`). Serve that checkout and verify its branch/commit before opening the landing page. The superseded `C:/scholaris/landing` server launcher was intentionally removed at the owner's request. Do not restore or serve that older copy, recreate approved screenshots/mascots, or substitute another branch's landing files. Preserve separate Home/navigation work.

- Before releasing a UI-only change, verify the latest intended product UI baseline and matched screens. A font migration must preserve newer product changes rather than inherit an outdated release checkout.

- Stage and commit only the authorized task's files. Preserve unrelated landing work, readiness/coordination reports, generated assets and IPA/ZIP archives.
- Build from the intended committed source using the production entry point, not a regression-preview entry point. Assign the next unused build number when a new IPA is authorized; keep old archives in place.

## Brand mark

- User-approved November 9: the Scholaris logo is a graduation cap with a gold tassel (`assets/brand/`, usage in its README). In app UI use `ScholarisMark(color: ...)` from `lib/shared/widgets/scholaris_mark.dart`; the cap takes the given color and the tassel stays gold. Do not reintroduce `Icons.school_rounded` as the brand logo, and do not redraw, recolor or add effects to the mark.

## Mascot identity

- User-approved November 4: mascot artwork uses deeper emerald gowns/caps, subtly warmer brown skin, vivid gold collar/cuff/tassel and continuous gold front bands. Use `assets/mascots/greetings/welcome_pair.png` as the palette/uniform reference and preserve pose framing and PNG transparency. See `assets/mascots/ARTWORK.md`.

- Ariel is the male mascot; Ari is the female mascot. Resolve both name and artwork from the student's stored gender using the shared mascot helpers. Tour/Home keep this matching identity. User-approved November 3 exception: Chat introduces the OTHER companion (male/unset student → Ari, female student → Ariel), with the matching new chest-up chat artwork. Chat must not change the Home/tour identity.

## Chat guide presentation

- User-approved November 3: show all three chat introduction screens whenever Chat is opened, including returning users with an old completion preference. Skip and Start chat dismiss the guide for that visit only; Help can replay it. Preserve all six bust poses and the opposite-companion pairing. Do not restore first-use-only behavior without user approval.

## Skill selection & delegation

- Only load installed skills (`.agents/skills/`) when they directly fit the task; never load UI or motion skills on backend, SQL, security, or data-integrity work.
- For Scholaris UI/motion craft, pick only the 1–2 matching skills (e.g., `emil-design-eng` for interaction polish, `apple-hig` / `apple-design` for HIG and mobile feel, `animate` / `choreograph` / `gestures` / `remove-animations` / `review-animations` for motion, `break-ui` for edge-case stress testing, `fix-layout-shift` for CLS). Skip non-Flutter skills (`animate-expo`, `ask-sonner`, `mobile-native`, `pick-ui-library`, `write-swift`) unless working on those stacks.
- Delegation (user-approved December 8): Lead Architect plans, reviews, verifies, manages Supabase/PRs, and delegates code edits to **Claude Account B** (`Opus 5.5` for DB/RLS/security/core architecture + at most **3 `Sonnet 5.5` helpers**, all at `medium`, scaling down to 1–2 helpers for smaller tasks).
