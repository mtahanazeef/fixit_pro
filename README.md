# FixIt Pro – Smart Home Services & Maintenance Marketplace

FixIt Pro connects customers who need home maintenance with verified service providers. It is a single Flutter project with two entry points: a mobile app (Android, iOS-ready) for customers and providers, and a Flutter Web dashboard for administrators. Both share one Firebase backend.

> **Status:** Phase 1 – Project setup and architecture (in progress).
> This README describes the planned system. Features are marked complete only after they have been implemented and tested.

**Team:** FixIt Developers (2 students) · BSIT 6-A · Department of Computer Sciences, Bahria University, Lahore Campus

---

## Planned Features

| Role | Capabilities |
|------|--------------|
| Customer | Browse categories, search providers, create bookings with photos, accept/reject quotations, track jobs, chat, review, complain, FixIt AI assistant |
| Service Provider | Professional profile, skills, verification, availability, accept/reject requests, quotations, job status updates, chat, reviews |
| Administrator | User and provider management, provider verification, categories, booking monitoring, complaints, review moderation, analytics |

**Booking lifecycle:** Requested → Accepted → Quotation Sent → Confirmed → In Progress → Completed (plus Rejected / Cancelled). All transitions are validated on the backend.

---

## Architecture

One Flutter project (`app/`) produces two separate products:

```
                    app/  (Flutter project: fixit_pro)
        ┌───────────────────────┴───────────────────────┐
lib/main_mobile.dart                            lib/main_admin.dart
 Mobile app (Android / iOS)                      Admin dashboard (Web)
 Customer + Provider                             Administrator only
        └──────────── lib/core/ (shared) ───────────────┘
           theme · models · widgets · Firebase services
                              │
                              ▼
┌─────────────────────────────────────────────────────────┐
│                     Firebase project                     │
│  Auth (roles via custom claims) · Firestore · Storage    │
│  Cloud Functions (TypeScript) · Cloud Messaging · Hosting│
│  Functions handle: bookings, quotations, verification,   │
│  reviews, notifications, admin actions, FixIt AI proxy   │
└─────────────────────────────────────────────────────────┘
```

- **Two entry points, two builds.** The APK is built from `main_mobile.dart` and the web dashboard from `main_admin.dart`. Code that an entry point never imports is left out of that build, so admin screens do not ship in the mobile app.
- **Rule:** files under `lib/mobile/` must never import from `lib/admin/`, and vice versa. Shared code goes in `lib/core/`.
- **Clients never perform privileged writes.** Status changes, quotation acceptance, verification, and admin actions go through Cloud Functions.
- **Roles** are stored as Firebase Auth custom claims, which only the backend sets, and are mirrored in `users/{uid}.role` for display. Admin access is enforced by security rules and Functions, not by which entry point is used.
- **AI keys** live only in Cloud Functions secrets and are never included in Flutter code.

---

## Folder Structure

```
fixit-pro/
├── app/                         # Flutter project (package name: fixit_pro)
│   ├── android/  ios/  web/
│   ├── lib/
│   │   ├── main_mobile.dart     # Mobile entry point
│   │   ├── main_admin.dart      # Admin web entry point
│   │   ├── core/                # Shared by both apps
│   │   │   ├── theme/           # app_colors.dart, app_theme.dart
│   │   │   ├── models/          # Booking, Quotation, UserRole...   [Phase 3+]
│   │   │   ├── services/        # Firebase wrappers                 [Phase 2+]
│   │   │   └── widgets/         # Shared buttons, cards, badges
│   │   ├── mobile/              # Customer + provider app only
│   │   │   ├── mobile_app.dart
│   │   │   └── features/<feature>/{data,application,presentation}/
│   │   └── admin/               # Admin dashboard only
│   │       ├── admin_app.dart
│   │       └── features/<feature>/{data,application,presentation}/
│   ├── test/
│   └── pubspec.yaml
├── functions/                   # Firebase Cloud Functions (TypeScript)   [Phase 2]
├── docs/                        # SRS, diagrams, test reports
├── firebase.json                # Firebase config                          [Phase 2]
├── firestore.rules              # Firestore security rules                 [Phase 2]
├── storage.rules                # Storage security rules                   [Phase 2]
├── .gitignore
└── README.md
```

---

## Prerequisites

**Team toolchain (both members must match):** Flutter 3.50.0 (stable) · Dart 3.14.0. Do not run `flutter upgrade` unless both members upgrade together.

- Flutter SDK (stable channel) with Dart
- Android Studio with the Flutter plugin, Android SDK, and an emulator or USB-debugging device
- Google Chrome (for the admin dashboard)
- Git
- Node.js LTS + npm (for Firebase CLI and Cloud Functions)
- Firebase CLI (`npm install -g firebase-tools`)
- FlutterFire CLI (`dart pub global activate flutterfire_cli`)
- iOS builds only: a Mac with Xcode

Check your setup:

```bash
flutter doctor -v
```

---

## Running the Apps

All commands run from the `app/` folder.

```bash
cd app
flutter pub get

# Mobile app (start an Android emulator first)
flutter run -t lib/main_mobile.dart

# Admin dashboard
flutter run -t lib/main_admin.dart -d chrome
```

In Android Studio, use the **Mobile** and **Admin** run configurations (Run → Edit Configurations), each pointing at its own Dart entrypoint.

### Building

```bash
flutter build apk -t lib/main_mobile.dart     # Android
flutter build web -t lib/main_admin.dart      # Admin dashboard
```

---

## Firebase Setup

To be documented in Phase 2. Development will use the **Firebase Emulator Suite** first.

## Testing

```bash
cd app
flutter analyze
flutter test
```

Full test plan to be documented in Phase 15: unit, widget, integration, security rules (Emulator), booking workflow, and AI response validation.

## Deployment

To be documented in Phase 16.

---

## Team Responsibilities

- **Student 1 – Mobile:** `lib/mobile/`
- **Student 2 – Admin:** `lib/admin/`
- **Shared:** `lib/core/`, `functions/`, security rules, documentation. Changes to `lib/core/` should be reviewed by both members, because they affect both apps.

## Git Workflow

- `main`: stable, demo-ready code only
- `develop`: integration branch
- `feature/<name>`: one branch per feature, e.g. `feature/auth`, `feature/admin-dashboard`
- Merge feature → `develop` through a pull request reviewed by the other team member, then `develop` → `main` at the end of each phase.
- Commit message style: `feat(auth): add login screen`, `fix(booking): validate status transition`, `docs: update README`
