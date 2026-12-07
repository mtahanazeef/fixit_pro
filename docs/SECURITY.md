# FixIt Pro security notes

What protects the system, what is not done yet, and what must be switched on before real users.
Written for the project report and for whoever deploys it.

## 1. What an attacker could try, and what stops it

| Attack | Defence |
|---|---|
| Register as an admin | The role is an Auth custom claim set only by backend code. Sign-up callable accepts customer or provider only. |
| Edit a booking, quotation, review or chat from the app | Firestore rules deny every client write to these. Only Cloud Functions write them, after checking who is calling and the booking state. |
| Skip a booking step (complete an unconfirmed job) | The state machine in `booking_state.py` rejects any transition that is not allowed for that person from that status. |
| Read someone else's chat, complaint or documents | Rules: chat via the booking's parties, complaints only the reporter and admins, verification documents only the owner and admins. |
| Admin account misuse | Admins have read-only rules. Every admin action goes through a function and writes `audit_logs`. Admins cannot suspend themselves or other admins. |
| Spam: flood bookings, messages, complaints | Per-user rate limits (`ratelimit.py`) on 7 write callables, plus a daily limit for FixIt AI. |
| A script instead of the real app calls the backend | App Check (switch below). |
| Steal the AI key | The key exists only in the server environment. The app never sees it. |
| Trick the AI | The AI only suggests; its output is validated; user text cannot change the rules; daily limit. |
| Push messages leaking to another account on a shared phone | Device tokens have one owner and move to the next signed-in user. |
| Oversized or wrong files | Storage rules: fixed file names, size and type limits. |

## 2. Rate limits (backend)
Fixed windows per user and action (`LIMITS` in `functions/ratelimit.py`): create_booking 20/hour, submit_quotation 30/hour,
send_message 60/minute, submit_verification 10/hour, submit_review 20/hour, file_complaint 10/hour, register_device_token 30/hour.
FixIt AI has its own 30/day limit. Counters live in `rate_limits` and `ai_usage` (closed to every client).

**Clean-up:** these documents have an `expireAt` field. Add a Firestore TTL policy so old counters delete themselves
(Firebase console -> Firestore -> TTL, or `gcloud firestore fields ttls update expireAt --collection-group=rate_limits --enable-ttl`).
Check the current gcloud syntax before running it. The `ai_usage` documents have no `expireAt` yet, so they are small but permanent.

## 3. App Check (production only)
App Check makes Firebase reject calls that do not come from your real app. It is **off by default** so emulators keep working.
1. Firebase console -> App Check -> register the Android app (Play Integrity) and the web app (reCAPTCHA v3 or Enterprise).
2. Add the app-side activation (Phase 15B).
3. In `functions/.env.<your-project-id>` put `ENFORCE_APP_CHECK=true` and redeploy functions.
4. Watch the App Check metrics for a few days in "unenforced" mode first if you can, then enforce.
Without step 2 done first, turning enforcement on will block your own app.

## 4. Before going live (deployment checklist)
- Move the AI key from `functions/.env` to a Firebase secret (`firebase functions:secrets:set GEMINI_API_KEY`) and bind it to `ask_assistant`.
- Never commit `.env`, service-account JSON files or `emulator-data`.
- Run `firebase deploy --only firestore:rules,storage` and confirm in the console that the deployed rules match the files.
- Configure CORS on the Storage bucket if the admin dashboard shows verification images from production.
- Add security headers to Hosting (`firebase.json`, inside `"hosting"`):
```json
"headers": [{
  "source": "**",
  "headers": [
    {"key": "X-Content-Type-Options", "value": "nosniff"},
    {"key": "X-Frame-Options", "value": "DENY"},
    {"key": "Referrer-Policy", "value": "strict-origin-when-cross-origin"},
    {"key": "Permissions-Policy", "value": "camera=(), microphone=(), geolocation=()"}
  ]
}]
```
- Set a billing budget alert (Cloud Billing) so a bug or attack cannot create a surprise bill.
- Create the first admin with a one-time script on a trusted machine, then delete the script's credentials.

## 5. Known limits (honest list)
- `register_account` is public (nobody is signed in yet), so it cannot be limited per user. App Check is the protection; per-IP limits need a gateway.
- Rate limits are per account: someone can create many accounts. Email verification and App Check reduce, not remove, this.
- Push tokens still use the older Firebase token API (a deprecation notice appears); migration is planned.
- No online payments, so no payment data is handled.
- Rules tests were written and run on emulators only; test again against the deployed project after deployment.
