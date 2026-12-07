# FixIt Pro - Smart Home Services and Maintenance Marketplace
**Project report** · Team FixIt Developers · BSIT 6-A · Department of Computer Sciences, Bahria University, Lahore Campus
Students: [name 1], [name 2] · Supervisor: [name] · Date: [date]

> Items in [brackets] are for you to fill in. Test results and screenshots must come from your own runs.

## 1. Introduction and problem
Finding a trustworthy plumber, electrician or AC technician is hard: people ask neighbours, call unknown numbers,
cannot compare prices, and have no record or recourse when a job goes wrong. Providers, in turn, depend on word of mouth.
Households face this whenever something breaks, often urgently.

## 2. Objectives
1. Let customers find verified providers by service and book them with a clear description and photos.
2. Let providers receive requests, quote a price and manage jobs.
3. Let administrators verify providers and resolve complaints.
4. Keep users informed (live status, chat, push notifications) and keep data safe.
5. Help customers who do not know what they need, with an AI assistant that works even offline.

## 3. Scope and users
Customers, service providers, administrators. Out of scope: online payment, live location tracking, iOS release build, multi-city operations.

## 4. Requirements
**Functional:** registration with roles; provider verification; category browsing and search; booking with photos; quotation accept/reject;
status lifecycle; chat; push and in-app notifications; reviews and complaints; admin dashboard; AI assistant.
**Non-functional:** security (server-enforced rules), reliability (offline fallback for the assistant), maintainability (tested modules),
low cost (Firebase free allowances), usability (English-first, Urdu-friendly assistant).

## 5. System design
**Architecture.** One Flutter project with two entry points (mobile app and admin web dashboard) sharing `lib/core`. Firebase provides
Authentication, Firestore, Storage, Cloud Messaging and Hosting. Business logic lives in 20 Python Cloud Functions (see `docs/API.md`).
**Key decision.** Clients never write bookings, quotations, reviews, chats or statuses. They call functions, which validate the caller,
role and state, then write. Firestore rules deny those writes even if the app is modified.
**Roles** are Auth custom claims set only by the backend.
**Booking lifecycle:** Requested -> Accepted -> Quotation sent -> Confirmed -> In progress -> Completed (or Rejected / Cancelled);
every transition is checked in one table (`booking_state.py`).
**Main collections:** users, providers, provider_listings (public copy), categories, bookings (+events), quotations, chats (+messages),
notifications, reviews, complaints, audit_logs; backend-only: device_tokens, rate_limits, ai_usage.
**State management:** Riverpod; **navigation:** GoRouter; **UI:** Material 3.
[Insert diagrams: architecture, ER diagram, booking state diagram, use-case diagram.]

## 6. FixIt AI assistant
The app calls `ask_assistant`; the server sends the message to the Gemini API (key kept server-side), checks that the suggested category is
active, adds a 1122 safety notice for emergencies, and limits use to 30 per day. If the AI is unreachable, a built-in multilingual helper
(English, Roman Urdu, Urdu, with spelling tolerance) answers, so the feature never fails silently.

## 7. Security
Server-enforced rules, closed-by-default Firestore and Storage, custom-claim roles, audit logs, per-user rate limits, App Check (optional
switch), complaint privacy, no secrets in the app. Details and known limits: `docs/SECURITY.md`.

## 8. Implementation phases
Phases 1-16: foundation and tooling, Firebase setup and emulators, authentication and roles, profiles, provider verification, categories and
listings, bookings, quotations, chat, notifications, admin dashboard, AI assistant, reviews/complaints/settings, security hardening, deployment and documentation.

## 9. Testing
| Layer | Tool | Result |
|---|---|---|
| Backend logic | pytest | [your count and result; I measured 547 passing in my environment before Phase 16] |
| Security rules | Firebase emulator + Node test runner | [your result] |
| Flutter | `flutter analyze`, `flutter test` | [your result] |
| Manual | live smoke test (`docs/DEPLOYMENT.md` step 8) | [your table of 10 checks] |
Honest note: Flutter code and rules tests were written without my being able to run them; your runs are the evidence.

## 10. Limitations
No payments; Android is the tested target; push-token API uses a deprecated method; Gemini request format needs live confirmation;
registration endpoint is public and only rate-limited per account; the first admin is created by a script.

## 11. Future work
Provider search by location, online payment, photo understanding and real-provider suggestions in the assistant, dark mode, onboarding,
web push, an iOS release, analytics.

## 12. Conclusion
FixIt Pro delivers an end-to-end marketplace with server-enforced security and a resilient AI helper, built in tested phases.

## References
Flutter, Firebase, Riverpod, GoRouter and Gemini documentation (add the pages you used with access dates).
