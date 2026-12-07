# FixIt Pro - Smart Home Services and Maintenance Marketplace

FixIt Pro connects customers who need home repairs with verified service providers. One Flutter project produces a **mobile app**
(customers and providers) and a **web admin dashboard**, both on one Firebase backend with Python Cloud Functions.

**Team:** FixIt Developers (2 students) · BSIT 6-A · Bahria University, Lahore Campus

## Features
| Role | What they can do |
|---|---|
| Customer | Browse and search providers, ask the FixIt AI assistant, book with photos, accept quotations, track jobs, chat, rate, report problems |
| Provider | Profile and document verification, availability, accept/reject requests, quotations, start/complete jobs, chat, reviews |
| Admin | Approve providers, manage users and categories, monitor bookings, resolve complaints |

Booking lifecycle: Requested -> Accepted -> Quotation sent -> Confirmed -> In progress -> Completed (or Rejected / Cancelled).

## How it is built
- Flutter 3.50, Riverpod, GoRouter, Material 3; entry points `lib/main_mobile.dart` and `lib/main_admin.dart`, shared code in `lib/core`.
- Firebase: Auth (roles as custom claims), Firestore, Storage, Cloud Messaging, Hosting.
- 20 Python callable functions plus 4 triggers hold all business rules; clients never write bookings, quotations, reviews, chats or statuses.
- AI assistant: Gemini through the backend (key never in the app) with an offline multilingual fallback.
- Security: closed-by-default rules, rate limits, optional App Check. See `docs/SECURITY.md`.

## Run locally (emulators, free)
```
# terminal 1 (repo root)
firebase emulators:start --project fixit-pro-dev
# terminal 2
cd functions
venv\Scripts\python.exe scripts\seed_categories.py
venv\Scripts\python.exe scripts\create_admin.py admin@fixit.test
# terminal 3
cd apps\fixit_pro
flutter run -t lib/main_mobile.dart                 # mobile app
flutter run -d chrome -t lib/main_admin.dart        # admin dashboard
```
Android emulator reaches the emulators at 10.0.2.2 (handled in `FirebaseBootstrap`).

## Test
```
cd functions && venv\Scripts\python.exe -m pytest -q
firebase emulators:exec --project demo-fixit-rules --only firestore,storage "npm test --prefix rules-tests"
cd apps\fixit_pro && flutter analyze && flutter test
```

## Documentation
| File | Contents |
|---|---|
| `docs/USER_GUIDE.md` | How customers, providers and admins use the app |
| `docs/API.md` | The 20 backend functions and the Gemini integration |
| `docs/SECURITY.md` | Threats, rate limits, App Check, checklist, known limits |
| `docs/DEPLOYMENT.md` | Going live step by step, rollback |
| `docs/REPORT.md` | Project report template with the content filled in |

## Status
Phases 1-16 delivered. Phases 1-13 were confirmed passing by the developer; Phases 14-15 and the documentation are delivered and
awaiting the developer's own test runs. Nothing has been deployed to a live project yet. Not done: online payments, iOS release,
dark mode, onboarding, web push.
