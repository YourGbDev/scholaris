<div align="center">

<img src="assets/mascots/greetings/welcome_pair.png" alt="Ariel and Ari, the Scholaris student mascots, waving" width="300" />

# Scholaris

**Discover opportunities. Apply with confidence. Know where you stand.**

A scholarship app for Filipino senior high and college students, with workspaces for the organizations and individual sponsors who fund them.

![Status: In development](https://img.shields.io/badge/status-in_development-B49135)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?logo=supabase&logoColor=white)
![Platforms](https://img.shields.io/badge/platforms-iOS%20·%20Android%20·%20Web-154734)

[Why](#why-scholaris) · [What it does](#what-it-does) · [Status](#status) · [Trust and safety](#trust-and-safety) · [Tech](#tech) · [Development guide](docs/DEVELOPMENT.md)

</div>

## Why Scholaris

Scholarship announcements are scattered across pages and posts. Students find opportunities after the deadline, make repeated trips to hand in the same documents, and keep checking different channels to learn where they stand.

Scholaris puts discovery, applying, and tracking in one place for students, and gives scholarship providers one place to publish programs, review applicants, and record decisions.

## What it does

**For students**

| | |
| --- | --- |
| **Discover** | Browse scholarships and see which criteria you meet: grades, year level, course or strand, location, and income. |
| **Apply** | Fill in your profile once and apply in the app. Your grade comes with its basis, so an incoming freshman can use their Grade 12 average. |
| **Track** | Follow each application from submitted to decided, with decision letters and in-app notifications. |
| **Senior high ready** | Grade 11 and 12 students pick their strand. Students under 18 record a parent or guardian's consent before sharing family income. |
| **Ari and Ariel** | Two student mascots guide the app tour and the chat introduction. |

**For providers and administrators**

| | |
| --- | --- |
| **Organizations** | Publish programs, manage slots and school restrictions, assign reviewers, and review applicants in a three-pane workspace. |
| **Reviewers** | Evaluate and endorse applications, and verify declared income and documents. Final decisions stay with the organization. |
| **Individual sponsors** | The same workspace without team management, plus a support budget and payment record. |
| **Platform admins** | Users, provider verification, programs, safety reports, and an audit trail. |

People make scholarship decisions. Matching helps students find opportunities; it never predicts selection or guarantees funding.

## Status

Scholaris is a student capstone project in active development. **It is not publicly launched**, and demo builds use fictional scholarships and providers.

- **Working now:** the student app (Discover, Tracker, Profile, onboarding, tour, light and dark mode), the organization, reviewer, individual sponsor and admin workspaces, email verification and recovery, and CAPTCHA on every build.
- **Built, being tested:** the Student Vault (save a document once and attach it to any application).
- **Planned:** the Ask Scholaris AI guide, push notifications, offline browsing, and suggested scholars for providers.

Current matching is rule-based. Nothing in the app is an AI decision system.

## Trust and safety

- Row-level security on every table; providers only see applicants to their own programs.
- Approving an application and paying a scholarship are separate, recorded events.
- The Scholaris team reviews every provider verification, and individual sponsors must be verified before they can review applicants.
- Students can report unsafe requests from any scholarship.
- Students under 18 need recorded guardian consent before sharing family income.
- Admin actions and sign-ins are kept in an audit log.

## Tech

Flutter and Dart · Riverpod · GoRouter · Supabase (Auth, PostgreSQL with row-level security, private Storage) · Freezed and JSON Serializable · GitHub Actions for iOS builds.

About 1,500 automated tests cover the student, provider, and admin flows, plus a typography gate and light/dark capture tests.

## Development

Setup, migrations, verification, data rules, and build rules are in the [development guide](docs/DEVELOPMENT.md). Everyone working on the code, people and AI agents alike, must follow [AGENTS.md](AGENTS.md). Plans live in [`docs/plans/`](docs/plans/).

## License

No open-source license has been chosen yet. All rights reserved by the project team; please ask before reusing code, artwork, or the Ari and Ariel mascots.
