"""Reviews and complaints (Phase 14).

Clients cannot write `reviews` or `complaints` (see firestore.rules). These
functions check who is calling and what state the booking is in, so a rating
can only come from the customer of a COMPLETED job, once, and a complaint can
only come from someone who took part in the booking.
"""

import re

from firebase_admin import firestore
from firebase_functions import https_fn, logger
from google.api_core.exceptions import AlreadyExists

import booking_state as state
import notifications
from bookings import _booking_id
from verification import fail, require_role

Code = https_fn.FunctionsErrorCode

COMMENT_MAX = 500
DESCRIPTION_MIN, DESCRIPTION_MAX = 10, 500
RESOLUTION_MIN, RESOLUTION_MAX = 10, 500
COMPLAINT_REASONS = (
    "no_show", "poor_quality", "overcharged", "rude_behavior", "safety", "other",
)
# A request nobody answered, or that was turned down, has nothing to complain about.
COMPLAINT_STATUSES = (
    state.ACCEPTED, state.QUOTATION_SENT, state.CONFIRMED, state.IN_PROGRESS,
    state.COMPLETED, state.CANCELLED,
)
_COMPLAINT_ID = re.compile(r"^[A-Za-z0-9_-]{16,140}$")


def _text(value, label, low, high):
    if not isinstance(value, str):
        raise fail(Code.INVALID_ARGUMENT, f"{label} is required.")
    value = value.strip()
    if not low <= len(value) <= high:
        raise fail(Code.INVALID_ARGUMENT,
                   f"{label} must be {low} to {high} characters.")
    return value


def _first_name(name):
    parts = name.split() if isinstance(name, str) else []
    return parts[0] if parts else "Customer"


# ------------------------------------------------------------- reviews ----

def parse_review(data):
    """Return (booking_id, rating, comment or None)."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    booking_id = _booking_id(data)
    rating = data.get("rating")
    if isinstance(rating, bool) or not isinstance(rating, int) or not 1 <= rating <= 5:
        raise fail(Code.INVALID_ARGUMENT, "Choose a rating from 1 to 5 stars.")
    comment = data.get("comment")
    if comment is None:
        return booking_id, rating, None
    if not isinstance(comment, str):
        raise fail(Code.INVALID_ARGUMENT, "Invalid comment.")
    comment = comment.strip()
    if len(comment) > COMMENT_MAX:
        raise fail(Code.INVALID_ARGUMENT,
                   f"Your comment must be at most {COMMENT_MAX} characters.")
    return booking_id, rating, comment or None


def new_average(average, count, rating):
    """Running average after one more rating, to two decimals."""
    average = average if isinstance(average, (int, float)) else 0
    count = count if isinstance(count, int) and count >= 0 else 0
    return round((average * count + rating) / (count + 1), 2)


def _review_in_transaction(transaction, uid, booking_id, rating, comment,
                           booking_ref, review_ref, db):
    booking_snap = booking_ref.get(transaction=transaction)
    booking = booking_snap.to_dict() if booking_snap.exists else None
    # Someone else's booking looks the same as a missing one.
    if not booking or booking.get("customerId") != uid:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    if booking.get("status") != state.COMPLETED:
        raise fail(Code.FAILED_PRECONDITION,
                   "You can rate a job after it is completed.")
    if review_ref.get(transaction=transaction).exists:
        raise fail(Code.ALREADY_EXISTS, "You already reviewed this job.")

    provider_id = booking.get("providerId")
    provider_ref = db.document(f"providers/{provider_id}")
    provider_snap = provider_ref.get(transaction=transaction)
    if not provider_snap.exists:
        raise fail(Code.NOT_FOUND, "Provider not found.")
    provider = provider_snap.to_dict() or {}

    count = provider.get("reviewCount")
    count = count if isinstance(count, int) and count >= 0 else 0
    transaction.set(review_ref, {
        "bookingId": booking_id,
        "customerId": uid,
        # First name only: reviews are visible to every signed-in user.
        "customerName": _first_name(booking.get("customerName")),
        "providerId": provider_id,
        "categoryName": booking.get("categoryName") or "",
        "rating": rating,
        "comment": comment,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    transaction.update(provider_ref, {
        "averageRating": new_average(provider.get("averageRating"), count, rating),
        "reviewCount": count + 1,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    return provider_id


def submit_review_logic(auth_data, data, db):
    uid = require_role(auth_data, "customer")
    booking_id, rating, comment = parse_review(data)
    run = firestore.transactional(_review_in_transaction)
    provider_id = run(
        db.transaction(), uid, booking_id, rating, comment,
        db.document(f"bookings/{booking_id}"), db.document(f"reviews/{booking_id}"), db,
    )
    _tell(db, notifications._note(
        provider_id, "New review",
        f"A customer rated your job {rating} out of 5.", booking_id, "review"))
    return {"bookingId": booking_id, "rating": rating}


# ----------------------------------------------------------- complaints ----

def parse_complaint(data):
    """Return (booking_id, reason, description)."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    booking_id = _booking_id(data)
    reason = data.get("reason")
    if reason not in COMPLAINT_REASONS:
        raise fail(Code.INVALID_ARGUMENT, "Choose what the problem is.")
    description = _text(data.get("description"), "The description",
                        DESCRIPTION_MIN, DESCRIPTION_MAX)
    return booking_id, reason, description


def complaint_id(booking_id, uid):
    return f"{booking_id}_{uid}"


def file_complaint_logic(auth_data, data, db):
    """A customer or provider of a booking reports a problem with it."""
    if auth_data is None:
        raise fail(Code.UNAUTHENTICATED, "Please sign in first.")
    role = (auth_data.token or {}).get("role")
    if role not in ("customer", "provider"):
        raise fail(Code.PERMISSION_DENIED, "You are not allowed to do this.")
    uid = auth_data.uid
    booking_id, reason, description = parse_complaint(data)

    snap = db.document(f"bookings/{booking_id}").get()
    booking = snap.to_dict() if snap.exists else None
    party_field = "customerId" if role == "customer" else "providerId"
    other_field = "providerId" if role == "customer" else "customerId"
    if not booking or booking.get(party_field) != uid:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    if booking.get("status") not in COMPLAINT_STATUSES:
        raise fail(Code.FAILED_PRECONDITION,
                   "You can report a problem once the request was accepted.")

    ref = db.document(f"complaints/{complaint_id(booking_id, uid)}")
    try:
        ref.create({
            "bookingId": booking_id,
            "reporterId": uid,
            "reporterRole": role,
            "againstId": booking.get(other_field),
            "reason": reason,
            "description": description,
            "status": "open",
            "resolution": None,
            "createdAt": firestore.SERVER_TIMESTAMP,
        })
    except AlreadyExists:
        raise fail(Code.ALREADY_EXISTS, "You already reported this booking.")
    return {"complaintId": ref.id}


def parse_resolution(data):
    """Return (complaint_id, status, resolution)."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    cid = data.get("complaintId")
    if not isinstance(cid, str) or not _COMPLAINT_ID.match(cid):
        raise fail(Code.INVALID_ARGUMENT, "Invalid complaint id.")
    status = data.get("status")
    if status not in ("resolved", "dismissed"):
        raise fail(Code.INVALID_ARGUMENT, "Choose resolved or dismissed.")
    resolution = _text(data.get("resolution"), "The note",
                       RESOLUTION_MIN, RESOLUTION_MAX)
    return cid, status, resolution


def resolve_complaint_logic(auth_data, data, db):
    """Admin closes a complaint with a note the reporter will see."""
    admin_uid = require_role(auth_data, "admin")
    cid, status, resolution = parse_resolution(data)

    ref = db.document(f"complaints/{cid}")
    snap = ref.get()
    if not snap.exists:
        raise fail(Code.NOT_FOUND, "Complaint not found.")
    complaint = snap.to_dict() or {}
    if complaint.get("status") != "open":
        raise fail(Code.FAILED_PRECONDITION, "This complaint is already closed.")

    ref.update({
        "status": status,
        "resolution": resolution,
        "resolvedBy": admin_uid,
        "resolvedAt": firestore.SERVER_TIMESTAMP,
    })
    db.collection("audit_logs").document().set({
        "action": f"complaint_{status}",
        "adminId": admin_uid,
        "targetId": cid,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    _tell(db, notifications._note(
        complaint.get("reporterId"), "Your report was reviewed",
        notifications._short(resolution), complaint.get("bookingId"), "complaint"))
    return {"complaintId": cid, "status": status}


def _tell(db, note):
    """A notification problem must never undo a review or a resolution."""
    try:
        notifications.deliver(db, note)
    except Exception as error:  # noqa: BLE001 - best effort by design
        logger.warn(f"feedback: notification failed ({type(error).__name__})")
