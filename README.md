# FixIt Pro – Smart Home Services & Maintenance Marketplace

FixIt Pro connects customers who need home maintenance with verified service providers. It is a single Flutter project with two entry points: a mobile app (Android, iOS-ready) for customers and providers, and a Flutter Web dashboard for administrators. Both share one Firebase backend.

> **Status:** Phases 1–2 complete · Phase 3 – Authentication (in progress).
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

One Flutter project (`apps/fixit_pro/`) produces two separate products:

```
             apps/fixit_pro/  (Flutter project: fixit_pro)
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
│  Cloud Functions (Python) · Cloud Messaging · Hosting│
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
├── apps/
│   └── fixit_pro/               # Flutter project (package name: fixit_pro)
│   ├── android/  ios/  web/
│   ├── lib/
│   │   ├── main_mobile.dart     # Mobile entry point
│   │   ├── main_admin.dart      # Admin web entry point
│   │   ├── core/                # Shared by both apps
│   │   │   ├── theme/           # app_colors.dart, app_theme.dart
│   │   │   ├── models/          # Booking, Quotation, UserRole...   [Phase 3+]
│   │   │   ├── firebase/        # firebase_bootstrap.dart (init + emulators)
│   │   │   └── widgets/         # Shared buttons, cards, badges
│   │   ├── mobile/              # Customer + provider app only
│   │   │   ├── mobile_app.dart
│   │   │   └── features/<feature>/{data,application,presentation}/
│   │   └── admin/               # Admin dashboard only
│   │       ├── admin_app.dart
│   │       └── features/<feature>/{data,application,presentation}/
│   ├── test/
│   └── pubspec.yaml
├── functions/                   # Firebase Cloud Functions (Python)
├── rules-tests/                 # Firestore security-rules tests
├── docs/                        # SRS, diagrams, test reports
├── firebase.json                # Firebase config
├── .firebaserc                  # Firebase project alias (fixit-pro-dev)
├── firestore.rules              # Firestore security rules
├── firestore.indexes.json       # Composite indexes
├── storage.rules                # Storage security rules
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
- Node.js LTS + npm (for the Firebase CLI and rules tests)
- Python 3.13 (for Cloud Functions)
- Firebase CLI (`npm install -g firebase-tools`)
- FlutterFire CLI (`dart pub global activate flutterfire_cli`)
- iOS builds only: a Mac with Xcode

Check your setup:

```bash
flutter doctor -v
```

---

## Running the Apps

Flutter commands run from the `apps/fixit_pro/` folder. Firebase and Git commands run from the repository root.

```bash
cd apps/fixit_pro
flutter pub get

# Start the Firebase emulators first (separate terminal, repo root):
#   firebase emulators:start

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

- **Project:** `fixit-pro-dev` · Firestore location `asia-south1` · Functions region `asia-south1`
- **Plan:** Spark (free). Storage buckets and Functions deployment need the Blaze plan, so development uses the **Firebase Emulator Suite**.
- **Debug builds connect to the emulators automatically** (see `lib/core/firebase/firebase_bootstrap.dart`). Use `--dart-define=USE_EMULATORS=false` to point a debug build at the real project. Release builds always use the real project.
- **Security rules** currently deny all access. Rules are opened per feature, never globally.

### First-time setup for a team member

```bash
npm install -g firebase-tools
firebase login                                 # account must be added to the Firebase project
dart pub global activate flutterfire_cli
cd functions
python -m venv venv
.\venv\Scripts\python.exe -m pip install -r requirements-dev.txt
cd ..
```

Add `C:\Users\<you>\AppData\Local\Pub\Cache\bin` to PATH for the `flutterfire` command, and make sure `java -version` works (the Firestore and Storage emulators need Java).

### Daily development

```bash
# Terminal 1 (repo root): start emulators, UI at http://127.0.0.1:4000
# (functions reload automatically when you save a .py file)
firebase emulators:start

# Terminal 2: run an app (see "Running the Apps")
```

| Emulator | Port |
|---|---|
| Authentication | 9099 |
| Firestore | 8080 |
| Storage | 9199 |
| Functions | 5001 |
| Hosting | 5000 |
| Emulator UI | 4000 |

The Android emulator reaches these at `10.0.2.2`; Chrome uses `127.0.0.1`.

## Authentication

- **Registration** goes through the `register_account` Cloud Function (`functions/main.py`). It validates the input, creates the Auth user, writes `users/{uid}` (and `providers/{uid}` with `verificationStatus: pending` for providers) and sets the `role` custom claim. If any step fails, everything is rolled back.
- **Roles** are only `customer` or `provider` from the public sign-up form. The function rejects any other value, so nobody can register as an admin. Admin accounts are created by a trusted backend process (added in Phase 12).
- **The app reads the role from the ID token claim**, never from a value the user can edit.
- **Email verification** is required before a user reaches their home screen. With the emulators, no email is sent: the verification link is printed in the `firebase emulators:start` terminal.
- **Navigation guard:** `lib/mobile/router/auth_redirect.dart` decides where each user may be (it is unit tested). It improves the experience only; security is enforced by Firestore rules and Cloud Functions.
- **Known gap:** the registration endpoint has no abuse protection yet. App Check and rate limiting are planned for Phase 15.

## Testing

```bash
# Flutter (from apps/fixit_pro)
flutter analyze
flutter test

# Cloud Functions tests (from functions)
.\venv\Scripts\python.exe -m pytest

# Firestore security rules (repo root; needs Java)
cd rules-tests && npm install && cd ..
firebase emulators:exec --only firestore "npm test --prefix rules-tests"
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
