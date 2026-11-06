# Final Checking Readiness Review & IAS/AppDev Clearance Audit

**Evaluation Milestone:** Academic Final Checking & Clearance (November 4–6, 2026)  
**Evaluators:**  
- **Mr. Ian Celmar A. Avila, MIT** (App Dev Program Chair) — 4th Increment & Full Scholarship Demo Cycle  
- **Mr. Roel Daniot, MSIT** (IT Security Instructor) — IAS 1 Final Project Security Requirements  
**Student:** Gilbert Bulado (No. 44)  
**Repository Branch:** `fix/touch-targets-oct02` (Canonical workspace `C:\scholaris`)  
**Active Release Candidate:** Build 14 (`1.0.0+14`)  
- **Build Commit:** [`6af250fcc70114db22b054af21a1842f2b75cb7a`](https://github.com/YourGbDev/scholaris/commit/6af250fcc70114db22b054af21a1842f2b75cb7a)  
- **Reviewed Source Base:** [`5c2acf57356889759c36bb5998d8514a5425a3e7`](https://github.com/YourGbDev/scholaris/commit/5c2acf57356889759c36bb5998d8514a5425a3e7)  
- **Packaged Sideloadable IPA:** [`C:\scholaris\latest_ipa_student_build14_oct30\Scholaris.ipa`](file:///C:/scholaris/latest_ipa_student_build14_oct30/Scholaris.ipa)  
- **Sideloadly Drop Path:** [`C:\scholaris\Scholaris.ipa`](file:///C:/scholaris/Scholaris.ipa)  
- **IPA SHA-256:** `0E52F26DCFE64ACE638E65666D2C5337A5CA4BA0317837BF71B40A9768BFB35B`  
- **GitHub Actions Run:** [Run #41024719071](https://github.com/YourGbDev/scholaris/actions/runs/41024719071) (macOS runner, 4m13s)  
**Date of Audit Update:** October 30, 2026 (Asia/Manila)  

---

> [!IMPORTANT]
> ### Clearance Readiness Verdict
> **CURRENT STATUS: BLOCKED / NOT YET CLEARED FOR FINAL PRESENTATION**  
> While all automated component suites, static analysis, and isolated database migrations have passed ([COMPONENT PASS]), the system has **3 active blockers** before clearance:
> 1. **Blocker 1 (Device QA)**: Sideloading Build 14 on physical iPhone hardware and executing the 6-point physical checklist (CAPTCHA login, Geist layout, 14m warning, 15m auto-logout with white concealment, force-close persistence).
> 2. **Blocker 2 (AppDev E2E Rehearsal)**: Live multi-actor rehearsal of the 7-step scholarship lifecycle across separate desktop/mobile sessions against remote Supabase (`yqwbarzxpduzmtrxnrbm.supabase.co`).
> 3. **Blocker 3 (Security Rubric Gap)**: Disclosing the server-boundary lockout limitation under Supabase Free tier to Mr. Roel Daniot with the architectural assessment.
>
> **Notice on Demo State:** Do NOT execute `SELECT public.reset_demo_student();` or any other state mutation outside an authorized, scheduled rehearsal window.

---

## 1. Verified Environment & Build Configuration

### A. Mobile Client Build 14
- **Version Bump**: `1.0.0+14` in [`pubspec.yaml`](file:///C:/scholaris/pubspec.yaml#L4). Staged and committed in isolation on commit `6af250f`; unrelated local changes (`landing/index.html`, uncommitted test fixtures) remain untouched and unstaged.
- **Typography Standard**: All student, provider, and admin interfaces use **Geist** and **Geist Mono** typography (retiring legacy Outfit, Open Sans, and Poppins). Primary text surfaces and high-contrast buttons were designed for readability; however, **blanket WCAG AA compliance across every nested view has not been certified via comprehensive automated accessibility scans**.
- **Compiler Dart-Defines (Verified in CI runner log)**:
  ```bash
  flutter build ios --release --no-codesign -v \
    --dart-define=SCHOLARIS_CAPTCHA_ENABLED=true \
    --dart-define=SCHOLARIS_CAPTCHA_SITE_KEY=0x4AAAAAAFq-mSfnVs6Xvvjo \
    --dart-define=SCHOLARIS_CAPTCHA_PAGE_URL=https://scholaris-captcha.pages.dev/captcha_challenge
  ```

### B. Joint CAPTCHA Reconciliation (Live Backend Evidence vs. Hardware Status)
- **The Disagreement**: QA's earlier report marked CAPTCHA as disabled on live project `yqwbarzxpduzmtrxnrbm` based on historical coordination notes from October 29. Lead Architect performed an empirical read-only HTTP probe.
- **Timestamped Configuration Evidence (Project: `yqwbarzxpduzmtrxnrbm`)**:
  - **Timestamp (UTC)**: `2026-10-30T08:58:28Z` (4:58 PM Manila)
  - **Endpoint & Method**: `POST https://yqwbarzxpduzmtrxnrbm.supabase.co/auth/v1/token?grant_type=password`
  - **Headers**: `apikey: [REDACTED_ANON_KEY]`, `Content-Type: application/json`
  - **Probe 1 (Missing Token)**: Payload `{ "email": "probe_read_only@scholaris.test", "password": "[REDACTED]" }`  
    $\rightarrow$ **Result**: `HTTP 400 Bad Request`  
    $\rightarrow$ **Body**: `{"code":400,"error_code":"captcha_failed","msg":"captcha protection: request disallowed (no captcha_token found)"}`
  - **Probe 2 (Invalid Token)**: Payload with `"gotrue_meta_security": {"captcha_token": "[REDACTED_INVALID_TOKEN]"}`  
    $\rightarrow$ **Result**: `HTTP 400 Bad Request`  
    $\rightarrow$ **Body**: `{"code":400,"error_code":"captcha_failed","msg":"captcha protection: request disallowed (invalid-input-response)"}`
- **Authoritative Reconciliation**:
  1. **Backend Enforcement**: Verified actively **ENABLED** on Supabase Auth. Any password grant request lacking a valid Cloudflare Turnstile token is rejected at the server boundary.
  2. **Physical Device Login on Build 14**: **`[PENDING HARDWARE VERIFICATION]`**. Backend enforcement does NOT constitute proof of successful mobile authentication. Successful Turnstile challenge completion in WebView and login on a physical iPhone running Build 14 has not yet been demonstrated.

### C. Database Migrations & Live Privilege Hardening
All migrations up to `0039` were applied live to Supabase project `yqwbarzxpduzmtrxnrbm`:
- **`0034_restrict_signup_roles.sql`** (Applied Oct 28): Hardens `handle_new_user` trigger to ignore client-supplied metadata and enforce default `'student'` role.
- **`0035_guard_profile_status.sql`** (Applied Oct 29, 22:49 Manila): Prevents unauthorized role and status modification.
- **`0036_sync_confirmed_auth_email.sql`** (Applied Oct 29, 22:49 Manila): Synchronizes confirmed email changes from `auth.users` to `public.profiles`.
- **`0037_admin_profile_audit.sql`** (Applied Oct 29, 22:49 Manila): Enforces actor-bound audit logging on admin profile modifications.
- **`0038_audit_log_mutation_privileges.sql`** (Applied Oct 29, 22:56 Manila, SHA-256 `69A26F93C5B3786B2939BF7AC6ED5D97AE79B166130E144D50E04DC81560EC05`): Revoked `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, and `TRIGGER` on `public.audit_logs` from `PUBLIC`, `anon`, and `authenticated`.
- **`0039_trusted_audit_events.sql`** (Applied Oct 29, 23:44 Manila, SHA-256 `F74F23CB777FC08B51E6D437DF79428A637093E2B09D39094382EBFC1E01BF98`): Revoked direct client `INSERT` on `public.audit_logs`. Restricted admin audit RPCs and attached database triggers to mirror whitelisted auth events transactionally.

---

## 2. Inactivity Guard: Exact Parameters vs. Implementation

The inactivity system in [`lib/core/security/inactivity_guard.dart`](file:///C:/scholaris/lib/core/security/inactivity_guard.dart) was audited against delivered commit `5c2acf5`:

| Characteristic | Architectural Requirement | Actual Delivered Implementation | Status |
|---|---|---|:---:|
| **Total Inactivity Timeout** | 15 minutes of idle time | `static const _timeout = Duration(minutes: 15)` | **[COMPONENT PASS]** |
| **Pre-Expiry Warning Window** | 1 minute before expiry | `static const _warningBefore = Duration(minutes: 1)` (Triggers at **14 minutes**) | **[COMPONENT PASS]** |
| **Warning Dialog Presentation** | Modal warning with reset | Title: `"Your session is about to expire"`<br>Content: `"You will be signed out in one minute due to inactivity."`<br>Action: `"Stay signed in"` resets timer to 15m. | **[COMPONENT PASS]** |
| **Numeric Countdown Ticking** | Second-by-second countdown | **NOT IMPLEMENTED**: Dialog text is static (`"in one minute"`). No ticking timer. | **CORRECTED IN REPORT** |
| **Visual Concealment Barrier** | Hide sensitive applicant data | `ColoredBox(color: Colors.white)` stack overlay masks protected child during `_loading`, `_expired`, or `_storageFailed`. | **[COMPONENT PASS]** |
| **Clock Rollback Clamping** | Prevent bypass via clock manipulation | Clamps backward or forward jumps exceeding 15 minutes on resume (`remaining > _timeout ? remaining = _timeout`). | **[COMPONENT PASS]** |
| **Malformed Storage Defense** | Fail closed on corrupt storage | `parseInactivityDeadline` treats absent key as valid new session (`null`), but treats empty or non-numeric strings as corrupted, triggering immediate fail-closed expiry. | **[COMPONENT PASS]** |
| **Physical iPhone Verification** | 14m warning & 15m auto-logout on iOS | Untested on physical hardware. | **[PENDING HARDWARE VERIFICATION]** |

---

## 3. Security Assessment: Server-Enforced Progressive Lockout (IAS Section D)

> [!CAUTION]
> ### Authoritative Rubric Gap Analysis (IAS Section D2)
> **Authoritative IAS 1 Requirement (Mr. Roel Daniot):**  
> *"System must enforce progressive account lockout after 3 failed password attempts (e.g., 5 min, 15 min, 60 min) to protect against credential stuffing and brute-force attacks at the authentication boundary. CAPTCHA challenge required on repeated failures."*

### Current Status: UNRESOLVED RUBRIC GAP
Scholaris currently implements progressive lockout **strictly on the client side** via `LoginLockoutService` (persisted in `SharedPreferences`). On the Supabase Free tier, direct requests to `POST /auth/v1/token?grant_type=password` are not locked out at the server boundary.

### Security Assessment of Server-Enforced Options (Feasibility, Risks, Cost, Scope)

Security evaluated three potential server-side options before proposing implementation:

```
┌────────────────────────────────────────────────────────────────────────────────────────┐
│                   SERVER-SIDE LOCKOUT OPTIONS EVALUATION MATRIX                        │
├─────────────────────────┬──────────────────────┬─────────────┬───────────┬─────────────┤
│ Option                  │ Feasibility          │ Bypass Risk │ Cost      │ Scope       │
├─────────────────────────┼──────────────────────┼─────────────┼───────────┼─────────────┤
│ 1. Supabase Auth Hook   │ Highly Feasible with │ ZERO BYPASS │ $25–$599/ │ Minimal     │
│    (Password Attempt)   │ Paid Tier            │ AT ENDPOINT │ month     │ (PL/pgSQL)  │
├─────────────────────────┼──────────────────────┼─────────────┼───────────┼─────────────┤
│ 2. Cloudflare Reverse   │ Feasible on Free Tier│ HIGH BYPASS │ $0        │ Moderate    │
│    Proxy / Worker       │                      │ (Raw Origin)│           │ (Edge Code) │
├─────────────────────────┼──────────────────────┼─────────────┼───────────┼─────────────┤
│ 3. Custom DB Auth RPC   │ Inadvisable          │ COMPLETE    │ $0        │ Invasive &  │
│    (Bypass GoTrue)      │                      │ BYPASS      │           │ Hazardous   │
└─────────────────────────┴──────────────────────┴─────────────┴───────────┴─────────────┘
```

1. **Option 1: Supabase Commercial Plan + Native Password Verification Auth Hook**
   - *Mechanism*: Supabase Auth natively provides an HTTP/PostgreSQL Auth Hook (`Password Verification Attempt`). When configured, GoTrue synchronously calls a Postgres function before verifying credentials, allowing `public.login_attempts` to enforce a 5m/15m/60m lockout and return HTTP 429/403.
   - *Bypass Risk*: **Zero**. Supabase GoTrue executes the hook on every direct authentication request.
   - *Cost*: Requires upgrading from Free tier to **Pro ($25/mo)** or **Team ($599/mo)** depending on hook feature gating.
   - *Scope*: Minimal code change (one PL/pgSQL function bound to Auth Hook in dashboard).
   - *Recommendation*: The only robust architectural solution, but blocked by the project owner's decision to remain on the Free tier.

2. **Option 2: Reverse Proxy / Cloudflare Worker in Front of Supabase**
   - *Mechanism*: Intercept authentication calls via a Cloudflare Worker that tracks failed attempts in Cloudflare KV/D1 and enforces progressive delays before proxying to Supabase.
   - *Bypass Risk*: **HIGH**. Because Supabase project `yqwbarzxpduzmtrxnrbm.supabase.co` is publicly hosted, attackers can bypass the Cloudflare proxy entirely and hit the Supabase origin endpoint directly using the public anon key. Restricting direct access requires Supabase Network Restrictions (available only on paid tiers).
   - *Cost*: $0 (Free tier).
   - *Scope*: Moderate engineering scope (deploy Worker, reconfigure Flutter URL, handle CORS).

3. **Option 3: Custom Database RPC Wrapper (`login_with_lockout`)**
   - *Mechanism*: Implement a custom PostgreSQL RPC that validates credentials using `pgcrypto` and tracks attempts.
   - *Bypass Risk*: **COMPLETE BYPASS**. The default Supabase Auth endpoint cannot be disabled on Free tier. Attackers will simply target the raw `/auth/v1/token` endpoint. Furthermore, handling raw passwords in custom functions bypasses GoTrue's session rotation and security protections.
   - *Cost*: $0.
   - *Scope*: High complexity, hazardous security regression.

### Strategic Presentation Decision
**Do not implement a fragile proxy or custom RPC.** Gilbert Bulado must present the architecture honestly to Mr. Roel Daniot:
- Acknowledge that progressive lockout is currently client-enforced due to Supabase Free tier boundaries.
- Demonstrate that **Cloudflare Turnstile CAPTCHA** is actively enforced live on the endpoint as the primary compensating control against automated brute-force attacks.

---

## 4. Backup & Disaster Recovery Audit (IAS Section H)

| Item | Requirement & Claim | Evidence & Tested Revision | Status |
|---|---|---|:---:|
| **H1: Scheduled Backups** | Daily automated backups | Windows Task Scheduler daily job registered Oct 29, 22:17 Manila, scheduled for 02:00 Manila daily. Creates AES-256-GCM `.scb` archive via `tools/scholaris_backup.py`. Verified archive `scholaris-20261029T180007485036Z.scb` (646,085 bytes) created on `10/30/2026 2:00:01 AM` (Task Result `0`). | **[VERIFIED PASS]** |
| **H2: Secure Off-Site Mirror** | Encrypted cloud storage | Archive automatically mirrored to `G:\My Drive\Scholaris Encrypted Backups` (`1frg8dpoT7d4t_ZmEQgmfyYjBS0mbba7h`). Owner confirmed off-computer key saved in private iPhone Notes. | **[VERIFIED PASS]** |
| **H3: Isolated Database Recovery** | Demonstrated restoration proof | Rehearsed Oct 29, 22:17 Manila. Archive `scholaris-20261029T140248455668Z.scb` restored to isolated local PostgreSQL 18.4 cluster (`127.0.0.1:55479`). All 15 public tables matched live row counts (profiles: 161, auth.users: 167) and content checksums with 0 errors. | **[VERIFIED PASS]** |
| **Storage Bucket Blob Recovery** | Restore uploaded student documents | Supabase Storage bucket binary blobs are NOT included in PostgreSQL logical dumps. Storage bucket replication/restore has not been tested. | **[NOT VERIFIED]** |
| **Full Cloud Infrastructure Restore** | Complete cloud disaster failover | Supabase Vault, Edge Functions, and cloud project reconstruction have not been rehearsed. | **[NOT VERIFIED]** |

---

## 5. Comprehensive Coverage Matrix (Strict Empirical Classification)

### Legend:
- `[COMPONENT PASS]`: Verified in automated unit, widget, or isolated Node/SQL test suites.
- `[PENDING LIVE REHEARSAL]`: Requires live end-to-end multi-actor execution against Supabase `yqwbarzxpduzmtrxnrbm`.
- `[PENDING HARDWARE VERIFICATION]`: Requires manual testing on physical iPhone Build 14.
- `[UNRESOLVED RUBRIC GAP]`: Architectural limitation at the backend provider boundary.
- `[NOT VERIFIED]`: Unsupported claim marked explicitly as unverified.

### Part I: App Dev 4th Increment (Mr. Avila)

| Step | Workflow Stage | Screens / Endpoints | Component Status | Live Rehearsal Status | Physical Device Status |
| :---: | :--- | :--- | :---: | :---: | :---: |
| **1** | **Provider Registration** | `ProviderSignupScreen` (`/provider-signup`) | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | N/A (Desktop Web) |
| **2** | **Admin Provider Approval** | `AdminHomeScreen` (Tab 2 - Providers) | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | N/A (Desktop Web) |
| **3** | **Scholarship Posting** | `OrgScholarshipsTab` (`/provider-home`) | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | N/A (Desktop Web) |
| **4** | **Student Discovery & Submission** | `DiscoverScreen` $\rightarrow$ `ApplicationDetailScreen` | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | `[PENDING HARDWARE VERIFICATION]` |
| **5** | **Provider Committee Review & Award** | `ApplicantReviewDrawer` (Endorse $\rightarrow$ Award) | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | N/A (Desktop Web) |
| **6** | **Decision Letter & Notification** | `ApplicationDecisionLetter` (`/application/:id/decision`) | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | `[PENDING HARDWARE VERIFICATION]` |
| **7** | **Safety Oversight & Privacy** | `StudentSafetyReportDialog` $\rightarrow$ Admin Tab 9 | `[COMPONENT PASS]` | `[PENDING LIVE REHEARSAL]` | `[PENDING HARDWARE VERIFICATION]` |

### Part II: IAS 1 Final Security Requirements (Mr. Daniot)

| Section | Description | Implementation Evidence | Status Classification | Physical Device Status |
| :---: | :--- | :--- | :---: | :---: |
| **A1** | Relational Integrity & Accounts | Migrations 0001–0039; unique email constraint; signup trigger | `[COMPONENT PASS]` | N/A (Backend) |
| **A2** | Password Show/Hide & Reset Link | `LoginScreen` password toggle and reset navigation | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **A3** | Admin User Management | `AdminHomeScreen` Tab 1: search, filter, status toggles | `[COMPONENT PASS]` | N/A (Desktop Web) |
| **A4** | Role-Based Routing Gates | `lib/app/router.dart` redirect decision matrix | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **B1** | OTP Email Verification | `VerifyEmailScreen` (Supabase Auth email delivery) | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **B2** | OTP Cooldown & Limits | 60-second client resend cooldown | `[COMPONENT PASS]` (Server limits `[NOT VERIFIED]`) | `[PENDING HARDWARE VERIFICATION]` |
| **B3** | Password Recovery Deep Links | `scholaris://reset-password` route handler | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **C1** | Password Complexity | `PasswordValidator.isComplex` (>=8 chars, Aa1@) | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **C2** | Dynamic Password Meter | Dynamic real-time badges on `SignupScreen` | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **C3** | Secure Password Hashing | Supabase Auth bcrypt hashing; no password in `profiles` | `[COMPONENT PASS]` | N/A (Backend) |
| **C4** | Session Invalidation on Change | `signOut(scope: SignOutScope.others)` called | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **D1** | Failed Attempt Counter | Banner warning on 1st & 2nd failed attempts | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **D2** | Progressive Lockout Backoff | Client backoff (5m / 15m / 60m) in `LoginLockoutService` | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **D3** | Server-Enforced Lockout | Supabase Auth Hook unavailable on Free tier | **`[UNRESOLVED RUBRIC GAP]`** | N/A (Backend) |
| **D4** | Anti-Automation Gate | Cloudflare Turnstile CAPTCHA enabled on auth endpoint | `[COMPONENT PASS]` (Live endpoint verified) | `[PENDING HARDWARE VERIFICATION]` |
| **E1** | Secure Session Purge on Logout | `LogoutConfirmationDialog` clears tokens and storage | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **E2** | Multi-Tab Web Isolation | `TabScopedLocalStorage` + `BroadcastChannel` | `[COMPONENT PASS]` (69/69 checks) | N/A (Desktop Web) |
| **E3** | 15-Minute Inactivity Logout | 14m warning, 15m logout, white privacy shield | `[COMPONENT PASS]` (69/69 tests) | `[PENDING HARDWARE VERIFICATION]` |
| **F1** | Immutable Audit Ledger | Migrations 0038 & 0039: mutation and direct insert revoked | `[COMPONENT PASS]` (Live applied & tested) | N/A (Backend) |
| **F2** | Structured JSONB Audit Schema | Schema captures actor, action, resource, metadata | `[COMPONENT PASS]` | N/A (Backend) |
| **F3** | Admin Audit Trail View | `AdminAuditLogsTab` in Admin Portal | `[COMPONENT PASS]` | N/A (Desktop Web) |
| **F4** | Sensitive Data Scrubbing | Passwords, tokens, OTPs stripped from audit records | `[COMPONENT PASS]` | N/A (Backend) |
| **G1** | Dual Client/Server Validation | Dart form validators + PostgreSQL CHECK constraints | `[COMPONENT PASS]` | `[PENDING HARDWARE VERIFICATION]` |
| **G2** | Parameterized PostgREST Calls | PostgREST SQL injection prevention | `[COMPONENT PASS]` | N/A (Backend) |
| **G3** | Atomic Privileged Auditing | Server triggers execute audit inserts transactionally | `[COMPONENT PASS]` | N/A (Backend) |
| **H1** | Scheduled Database Backups | Windows Task Scheduler daily encrypted `.scb` backup | `[VERIFIED PASS]` | N/A (Windows Host) |
| **H2** | Off-Site Encrypted Storage | Google Drive desktop sync + owner-saved offline key | `[VERIFIED PASS]` | N/A (Cloud Mirror) |
| **H3** | Admin Restoration Proof | Oct 29 isolated restore into PostgreSQL 18.4 (15 tables) | `[VERIFIED PASS]` (Database only) | N/A (Host DB) |

---

## 6. Agreed Readiness Status & Remaining Blockers

### Overall Readiness: BLOCKED / PENDING OWNER HARDWARE REHEARSAL

| Remaining Blocker | Description | Responsible Role | Verification Method |
|---|---|---|---|
| **Blocker 1: Physical iPhone Verification** | Sideload Build 14 (`Scholaris.ipa`, SHA-256 `0E52F26DCFE64ACE638E65666D2C5337A5CA4BA0317837BF71B40A9768BFB35B`) via Sideloadly. Execute 6-point checklist on physical hardware: CAPTCHA login, Geist layout, 14m warning dialog, 15m auto-logout with white privacy screen, and force-close before/after deadline. | Presenter (Gilbert Bulado) | Record physical device logs and execution timestamps. |
| **Blocker 2: App Dev 7-Step Multi-Actor Rehearsal** | Rehearse full live cycle against remote Supabase (`yqwbarzxpduzmtrxnrbm`) without synthetic data: Provider Signup $\rightarrow$ Admin Verify $\rightarrow$ Provider Post $\rightarrow$ Student Apply (iPhone) $\rightarrow$ Reviewer Endorse & Admin Award $\rightarrow$ Student Decision Letter $\rightarrow$ Safety Report. | Presenter + Evaluator Demo Setup | Live multi-actor verification ledger. |
| **Blocker 3: IAS Security Rubric Presentation Framing** | Brief Gilbert Bulado to present client-side progressive lockout as an architectural Free-tier constraint (lack of server auth hook) and present Turnstile CAPTCHA as the network-level defense against automated brute-force attacks. | Architect & Presenter | Formal presentation script for Mr. Roel Daniot. |
