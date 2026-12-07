# FixIt Pro - Deployment Guide

Until now everything ran on the **emulators** (free, local). Going live means using a real Firebase project.
Follow the steps in order and stop at any step that fails. **I could not run any of this** (no Firebase account
or Flutter in my sandbox), so each step has a check. Commands are for Windows PowerShell from `E:\dev\fixit_pro`.

## 0. What it costs and what you need
- **Python Cloud Functions need the Blaze (pay-as-you-go) plan.** Spark cannot deploy them. Blaze has a free
  monthly allowance; a student project normally stays inside it, but it needs a billing account.
  Set a **budget alert** first: Google Cloud console -> Billing -> Budgets & alerts (for example 5 USD).
- Tools: Flutter 3.50, Firebase CLI (`firebase --version`), Python 3.12 venv in `functions\venv`, `gcloud` (for the admin script).
- A Gemini API key from Google AI Studio (optional; without it the built-in helper answers).

## 1. Project and app registration
1. Decide the project: reuse `fixit-pro-dev` after upgrading it to Blaze, or create `fixit-pro-prod`. A separate
   production project is cleaner; the rest of this guide uses `<project-id>`.
2. Enable in the console: Authentication (Email/Password), Firestore (location `asia-south1`), Storage, Functions, Cloud Messaging, Hosting.
3. From `apps\fixit_pro` run `flutterfire configure --project=<project-id>`. This regenerates
   `lib/firebase_options.dart` for the real project. Commit that file (it contains public identifiers, not secrets).
4. Add your Android release **SHA-256** fingerprint to the Android app (Project settings) - App Check and sign-in need it.

## 2. Check before you ship
```
cd functions
venv\Scripts\python.exe -m pytest -q
cd ..
firebase emulators:exec --project demo-fixit-rules --only firestore,storage "npm test --prefix rules-tests"
cd apps\fixit_pro
flutter analyze
flutter test
```
All four must pass. Do not deploy red tests.

## 3. Secrets and configuration
- `functions\.env.<project-id>` (never commit; check `.gitignore` lists `.env*`):
```
GEMINI_API_KEY=your-key
ENFORCE_APP_CHECK=false
```
  Leave `ENFORCE_APP_CHECK` false until step 7.
- Limitation: a value in `.env` is deployed with the function and visible to project owners in the console.
  A stricter setup uses a Firebase secret (`firebase functions:secrets:set GEMINI_API_KEY`) read through
  `secrets=[...]` on the function. That needs a small code change that I have not made or tested.
- Never put the Gemini key, service-account files or admin passwords in Flutter code or Git.

## 4. Deploy the backend
```
firebase use <project-id>
firebase deploy --only firestore:rules,storage
firebase deploy --only firestore:indexes      # only if you have a firestore.indexes.json
firebase deploy --only functions
```
Check: console -> Functions shows the 20 callables and 4 triggers in `asia-south1`; Firestore -> Rules shows today's date.
If the deploy complains about the runtime, check `"runtime"` under `functions` in `firebase.json` (use a Python version Firebase supports).

If a query screen later shows "The query requires an index", click the link in the error; it creates the index.

**TTL (automatic cleanup of rate-limit records).** Rate-limit documents carry an `expireAt` field. Create the policy once:
```
gcloud firestore fields ttls update expireAt --collection-group=rate_limits --enable-ttl --project=<project-id>
```
(Command from memory of the gcloud docs; run `gcloud firestore fields ttls update --help` if it errors.)

## 5. First administrator and categories
```
cd functions
gcloud auth application-default login
venv\Scripts\python.exe scripts\create_admin_prod.py <project-id> you@example.com
```
It needs the project id typed twice and a 12+ character password. Then build/run the admin dashboard (step 6),
sign in, open **Categories** and add Plumbing, Electrical, AC Repair, and so on. (`seed_categories.py` is emulator-only on purpose.)

## 6. Build and publish
**Admin dashboard (web, Firebase Hosting)**
```
cd apps\fixit_pro
flutter build web --release -t lib/main_admin.dart --dart-define=USE_EMULATORS=false
```
In `firebase.json`, hosting must serve `apps/fixit_pro/build/web` with a single-page rewrite:
```json
"hosting": {
  "public": "apps/fixit_pro/build/web",
  "ignore": ["firebase.json", "**/.*", "**/node_modules/**"],
  "rewrites": [{ "source": "**", "destination": "/index.html" }],
  "headers": [{
    "source": "**",
    "headers": [
      { "key": "X-Content-Type-Options", "value": "nosniff" },
      { "key": "X-Frame-Options", "value": "DENY" },
      { "key": "Referrer-Policy", "value": "strict-origin-when-cross-origin" }
    ]
  }]
}
```
Then `firebase deploy --only hosting`. Open the printed URL and sign in as the admin.

**Mobile app (Android)**
```
flutter build apk --release -t lib/main_mobile.dart --dart-define=USE_EMULATORS=false
```
Output: `build\app\outputs\flutter-apk\app-release.apk`. For a demo, copy it to a phone. For Play Store you also need a
release keystore and `flutter build appbundle`. Keep the keystore and its password out of Git.
If verification images or documents fail to load on web, apply Storage CORS (`gsutil cors set cors.json gs://<bucket>`)
allowing only your Hosting domain.

## 7. Turn on App Check (after everything works)
Follow `README_PHASE15B.md`: register the apps, build with `--dart-define=APP_CHECK=true`
(plus `RECAPTCHA_SITE_KEY` for web), watch the console metrics show verified requests, and only then set
`ENFORCE_APP_CHECK=true` and redeploy functions. Enforcing first would block your own app.

## 8. Smoke test on the live project (about 15 minutes)
1. Admin signs in on the dashboard. 2. Register a customer and a provider in the app. 3. Provider uploads
documents; admin approves. 4. Customer finds the provider, books with a photo. 5. Provider accepts and quotes;
customer accepts. 6. Chat both ways. 7. Provider starts and completes. 8. Customer rates; a complaint is filed and resolved.
9. Push alert arrives on a real device. 10. Ask FixIt AI a question (check `source`).
Write down each result; any failure is a bug to fix before the demo.

## 9. Rollback and cost control
- Bad functions release: `firebase deploy --only functions` again from the last good commit (tag releases in Git).
- Bad rules: redeploy the previous `firestore.rules`.
- Runaway cost: Billing budget alert, then disable the app's sign-up or delete the function in the console.

## 10. Known limits
See the last section of `docs/SECURITY.md`. In short: `register_account` is public (rate limiting per account only),
the deprecated push-token API still works but needs migrating, and the Gemini request format was not run live by me.
