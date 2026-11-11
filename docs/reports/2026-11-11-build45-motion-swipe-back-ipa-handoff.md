# Scholaris iOS IPA Build 45 Handoff — iOS swipe-back & motion polish

- **Date**: 2026-11-11 (Asia/Manila)
- **Version**: `1.0.0+45`
- **Branch**: `claude/workspace-redesign`
- **Feature commit**: `f9bfa41` — feat(motion): iOS edge swipe-back, calmer bookmark, snappier workspaces
- **Release commit (built)**: `23144dc` — chore(release): build 1.0.0+45
- **Workflow run**: https://github.com/YourGbDev/scholaris/actions/runs/42967233540 (workflow_dispatch, `captcha_enabled=true`, `document_upload=true`, success)

## Artifact

- IPA: `C:\scholaris\build_ios_build45_nov11\Scholaris.ipa` (51,567,691 bytes)
- IPA SHA-256: `747aa125c53e9ca701ffcd79f4b241f565d016e76b8114b4be46650d4a7fb533`
- Artifact zip: `artifact.zip` (51,477,899 bytes), SHA-256 `ffe558788ece2543b5919059d1266620fe963d7bc73b308908d77c5bcc459261`
- Build log: `C:\scholaris\build_ios_build45_nov11\build_log.txt`

## CAPTCHA evidence (from build log)

- `-DSCHOLARIS_CAPTCHA_ENABLED=true`
- `-DSCHOLARIS_CAPTCHA_SITE_KEY=0x4AAAAAA…` (configured production key, masked)
- `-DSCHOLARIS_CAPTCHA_PAGE_URL=https://scholaris-captcha.pages.dev/captcha_challenge`
- `-DFLUTTER_BUILD_NUMBER=45`
- `node tools/test_ios_captcha_build_config.mjs`: PASS

## What's in it

- iOS pushed screens (scholarship detail, application detail, Saved, receipt, QR scanner, notification pages) use the native Cupertino push, so left-edge swipe-back works. Android/web unchanged.
- Bookmark burst settles with ease-out and respects Reduce Motion.
- Org workspace tabs switch instantly; workspace page entrance 500ms → 270ms.
- Provider login/signup toggle and workspace hover easing; workspace durations tokenized in `WsMotion`.

Before build: `flutter analyze lib` clean; typography guard passed.

## Verification status

- **Device login with CAPTCHA: PENDING** (owner to sideload and test).
- **Edge swipe-back feel on iPhone: PENDING** — swipe slowly from the left edge on a scholarship detail (should follow the finger, snap back if released halfway, pop on a flick).
