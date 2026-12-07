r"""Provider verification logic (Phase 5).

Status flow:   pending -> submitted -> approved
                              \-> rejected -> (provider fixes) -> submitted

Only the functions in this file change `verificationStatus`. The Firestore
rules stop providers from editing it themselves.

The decision logic is plain Python so it can be unit tested without Firebase.
"""

from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter
from firebase_functions import https_fn

Code = https_fn.FunctionsErrorCode

SUBMITTABLE = ("pending", "rejected")
REQUIRED_DOCS = ("cnic_front.jpg", "cnic_back.jpg")
REASON_MIN, REASON_MAX = 10, 300


def fail(code, message):
    return https_fn.HttpsError(code, message)


# ---------------------------------------------------------------- auth ----

def require_role(auth_data, role):
    """Return the caller's uid, or raise if they are not signed in / wrong role."""
    if auth_data is None:
        raise fail(Code.UNAUTHENTICATED, "Please sign in first.")
    token = auth_data.token or {}
    if token.get("role") != role:
        raise fail(Code.PERMISSION_DENIED, "You are not allowed to do this.")
    return auth_data.uid


# ------------------------------------------------------ submission checks ----

def _str_list(value, min_items, max_items, min_len, max_len):
    return (
        isinstance(value, list)
        and min_items <= len(value) <= max_items
        and all(isinstance(v, str) and min_len <= len(v.strip()) <= max_len
                for v in value)
    )


def missing_for_submission(provider, uid, active_category_ids):
    """List what is still missing from a provider profile (empty = ready)."""
    missing = []
    description = provider.get("description")
    if not (isinstance(description, str) and 20 <= len(description.strip()) <= 500):
        missing.append("a description of 20 to 500 characters")

    years = provider.get("experienceYears")
    if isinstance(years, bool) or not isinstance(years, int) or not 0 <= years <= 60:
        missing.append("years of experience (0 to 60)")

    if not _str_list(provider.get("skills"), 1, 15, 2, 40):
        missing.append("at least one skill")
    if not _str_list(provider.get("serviceAreas"), 1, 10, 2, 60):
        missing.append("at least one service area")

    categories = provider.get("categoryIds")
    if not (
        isinstance(categories, list)
        and 1 <= len(categories) <= 10
        and all(isinstance(c, str) and c in active_category_ids for c in categories)
    ):
        missing.append("at least one valid service category")

    documents = provider.get("verificationDocuments")
    documents = documents if isinstance(documents, list) else []
    for name in REQUIRED_DOCS:
        if f"verification_documents/{uid}/{name}" not in documents:
            label = "front" if "front" in name else "back"
            missing.append(f"the {label} of your CNIC")
    return missing


def submit_in_transaction(transaction, ref, uid, active_category_ids):
    snapshot = ref.get(transaction=transaction)
    if not snapshot.exists:
        raise fail(Code.NOT_FOUND, "Provider profile not found.")
    provider = snapshot.to_dict() or {}

    status = provider.get("verificationStatus")
    if status not in SUBMITTABLE:
        raise fail(
            Code.FAILED_PRECONDITION,
            "Your profile is already submitted or approved.",
        )

    missing = missing_for_submission(provider, uid, active_category_ids)
    if missing:
        raise fail(
            Code.FAILED_PRECONDITION,
            "Please add: " + ", ".join(missing) + ".",
        )

    transaction.update(
        ref,
        {
            "verificationStatus": "submitted",
            "rejectionReason": None,
            "submittedAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
    )


def submit_logic(auth_data, db):
    uid = require_role(auth_data, "provider")
    active = {
        doc.id
        for doc in db.collection("categories")
        .where(filter=FieldFilter("isActive", "==", True))
        .stream()
    }
    ref = db.document(f"providers/{uid}")
    run = firestore.transactional(submit_in_transaction)
    run(db.transaction(), ref, uid, active)
    return {"status": "submitted"}


# ---------------------------------------------------------------- review ----

def parse_review(data):
    """Validate the admin's decision. Returns (provider_id, decision, reason)."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    provider_id = data.get("providerId")
    decision = data.get("decision")
    reason = data.get("reason")

    if not isinstance(provider_id, str) or not 1 <= len(provider_id) <= 128 \
            or "/" in provider_id:
        raise fail(Code.INVALID_ARGUMENT, "A valid providerId is required.")
    if decision not in ("approve", "reject"):
        raise fail(Code.INVALID_ARGUMENT, "Decision must be approve or reject.")

    if decision == "reject":
        reason = reason.strip() if isinstance(reason, str) else ""
        if not REASON_MIN <= len(reason) <= REASON_MAX:
            raise fail(
                Code.INVALID_ARGUMENT,
                f"Give a reason of {REASON_MIN} to {REASON_MAX} characters.",
            )
    else:
        reason = None
    return provider_id, decision, reason


def review_in_transaction(transaction, ref, audit_ref, admin_uid,
                          provider_id, decision, reason):
    snapshot = ref.get(transaction=transaction)
    if not snapshot.exists:
        raise fail(Code.NOT_FOUND, "Provider not found.")
    current = (snapshot.to_dict() or {}).get("verificationStatus")
    if current != "submitted":
        raise fail(
            Code.FAILED_PRECONDITION,
            "Only submitted profiles can be reviewed.",
        )

    new_status = "approved" if decision == "approve" else "rejected"
    transaction.update(
        ref,
        {
            "verificationStatus": new_status,
            "rejectionReason": reason,
            "reviewedBy": admin_uid,
            "reviewedAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
    )
    transaction.set(
        audit_ref,
        {
            "action": f"provider_{decision}",
            "adminId": admin_uid,
            "providerId": provider_id,
            "reason": reason,
            "createdAt": firestore.SERVER_TIMESTAMP,
        },
    )
    return new_status


def review_logic(auth_data, data, db):
    admin_uid = require_role(auth_data, "admin")
    provider_id, decision, reason = parse_review(data)
    ref = db.document(f"providers/{provider_id}")
    audit_ref = db.collection("audit_logs").document()
    run = firestore.transactional(review_in_transaction)
    status = run(
        db.transaction(), ref, audit_ref, admin_uid, provider_id, decision, reason
    )
    return {"status": status}
