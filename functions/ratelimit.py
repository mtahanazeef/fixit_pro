"""Abuse protection (Phase 15): per-user rate limits and App Check switch.

* App Check proves a request comes from the real FixIt app. It is OFF while
  developing on emulators and switched on in production with the environment
  variable ENFORCE_APP_CHECK=true (see docs/SECURITY.md).
* Rate limits stop one signed-in account from flooding the backend. Each
  limit is a counter per user, action and time window in `rate_limits`
  (closed to every client by the rules; only this code writes it).
"""

import os
from datetime import datetime, timedelta, timezone

from firebase_admin import firestore
from firebase_functions import https_fn

from verification import fail

Code = https_fn.FunctionsErrorCode

# action name -> (allowed calls, window in seconds)
LIMITS = {
    "create_booking": (20, 3600),
    "submit_quotation": (30, 3600),
    "send_message": (60, 60),
    "submit_verification": (10, 3600),
    "submit_review": (20, 3600),
    "file_complaint": (10, 3600),
    "register_device_token": (30, 3600),
}

TOO_OFTEN = "You are doing that too often. Please wait a little and try again."


def app_check_enforced(environ=None):
    """True only when ENFORCE_APP_CHECK is exactly "true" (any case)."""
    env = os.environ if environ is None else environ
    return str(env.get("ENFORCE_APP_CHECK", "")).strip().lower() == "true"


def window_start(now, seconds):
    """Start of the fixed window that contains `now`, as epoch seconds."""
    return int(now.timestamp()) // seconds * seconds


def limit_doc_id(uid, action, start):
    return f"{uid}_{action}_{start}"


def check(db, uid, action, now=None):
    """Count one call, or raise resource-exhausted when over the limit.

    An unknown action is not limited (so a typo can never lock people out).
    """
    if action not in LIMITS:
        return
    limit, seconds = LIMITS[action]
    now = now or datetime.now(timezone.utc)
    start = window_start(now, seconds)
    ref = db.collection("rate_limits").document(limit_doc_id(uid, action, start))

    @firestore.transactional
    def run(transaction):
        snapshot = ref.get(transaction=transaction)
        used = (snapshot.to_dict() or {}).get("count", 0) if snapshot.exists else 0
        if used >= limit:
            raise fail(Code.RESOURCE_EXHAUSTED, TOO_OFTEN)
        transaction.set(ref, {
            "uid": uid,
            "action": action,
            "count": used + 1,
            # For a Firestore TTL policy on `expireAt` (docs/SECURITY.md).
            "expireAt": now + timedelta(seconds=2 * seconds),
        })

    run(db.transaction())


def enforce(auth_data, action, db):
    """Rate-limit a signed-in caller. Signed-out calls are left for the
    function itself to refuse as unauthenticated."""
    if auth_data is None:
        return
    check(db, auth_data.uid, action)
