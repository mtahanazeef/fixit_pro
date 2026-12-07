"""Create, cancel, answer and progress bookings (Phases 7 and 9).

Clients cannot write `bookings` at all (see firestore.rules). These
functions check who is calling, validate every field, and write the booking
and its history together.
"""

import re
from datetime import datetime, timedelta, timezone

from firebase_admin import firestore
from firebase_functions import https_fn
from google.api_core.exceptions import AlreadyExists

import booking_state as state
from verification import require_role

Code = https_fn.FunctionsErrorCode

PKT = timezone(timedelta(hours=5))  # Pakistan time: "today" for customers
MAX_OPEN_REQUESTS = 10
MAX_IMAGES = 4
MAX_DAYS_AHEAD = 90

_ID = re.compile(r"^[A-Za-z0-9_-]{16,64}$")
_DATE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
_TIME = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")


def fail(code, message):
    return https_fn.HttpsError(code, message)


def _text(data, key, label, low, high):
    value = data.get(key)
    if not isinstance(value, str):
        raise fail(Code.INVALID_ARGUMENT, f"{label} is required.")
    value = value.strip()
    if not low <= len(value) <= high:
        raise fail(Code.INVALID_ARGUMENT,
                   f"{label} must be {low} to {high} characters.")
    return value


def image_paths(uid, booking_id, count):
    return [f"booking_images/{uid}/{booking_id}/{i}.jpg"
            for i in range(1, count + 1)]


def parse_create(data, now_utc):
    """Validate a new booking request. Returns a dict of clean values."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")

    booking_id = data.get("bookingId")
    if not isinstance(booking_id, str) or not _ID.match(booking_id):
        raise fail(Code.INVALID_ARGUMENT, "Invalid booking id.")
    provider_id = data.get("providerId")
    category_id = data.get("categoryId")
    for value, label in ((provider_id, "provider"), (category_id, "category")):
        if not isinstance(value, str) or not 1 <= len(value) <= 128 or "/" in value:
            raise fail(Code.INVALID_ARGUMENT, f"A valid {label} is required.")

    description = _text(data, "description", "Description", 10, 1000)
    address = _text(data, "address", "Address", 5, 200)

    count = data.get("imageCount", 0)
    if isinstance(count, bool) or not isinstance(count, int) \
            or not 0 <= count <= MAX_IMAGES:
        raise fail(Code.INVALID_ARGUMENT,
                   f"You can attach up to {MAX_IMAGES} photos.")

    date_text, time_text = data.get("preferredDate"), data.get("preferredTime")
    if not isinstance(date_text, str) or not _DATE.match(date_text):
        raise fail(Code.INVALID_ARGUMENT, "Choose a valid date.")
    if not isinstance(time_text, str) or not _TIME.match(time_text):
        raise fail(Code.INVALID_ARGUMENT, "Choose a valid time.")
    try:
        day = datetime.strptime(date_text, "%Y-%m-%d").date()
    except ValueError:
        raise fail(Code.INVALID_ARGUMENT, "Choose a valid date.")

    local_now = now_utc.astimezone(PKT)
    today = local_now.date()
    if day < today:
        raise fail(Code.INVALID_ARGUMENT, "The date cannot be in the past.")
    if day > today + timedelta(days=MAX_DAYS_AHEAD):
        raise fail(Code.INVALID_ARGUMENT,
                   f"Choose a date within the next {MAX_DAYS_AHEAD} days.")
    if not "08:00" <= time_text <= "20:00":
        raise fail(Code.INVALID_ARGUMENT, "Choose a time between 08:00 and 20:00.")
    if day == today and time_text <= local_now.strftime("%H:%M"):
        raise fail(Code.INVALID_ARGUMENT, "That time has already passed today.")

    return {
        "bookingId": booking_id,
        "providerId": provider_id,
        "categoryId": category_id,
        "description": description,
        "address": address,
        "imageCount": count,
        "preferredDate": date_text,
        "preferredTime": time_text,
    }


def _event(db, booking_ref, status, actor_id, note=None):
    return booking_ref.collection("events").document(), {
        "status": status,
        "actorId": actor_id,
        "note": note,
        "createdAt": firestore.SERVER_TIMESTAMP,
    }


def create_logic(auth_data, data, db, now_utc=None):
    uid = require_role(auth_data, "customer")
    now_utc = now_utc or datetime.now(timezone.utc)
    clean = parse_create(data, now_utc)

    # The provider must be listed, i.e. approved and active (Phase 6).
    listing = db.document(f"provider_listings/{clean['providerId']}").get()
    if not listing.exists:
        raise fail(Code.FAILED_PRECONDITION, "This provider is not available.")
    listing_data = listing.to_dict() or {}
    if listing_data.get("isAvailable") is False:
        raise fail(Code.FAILED_PRECONDITION,
                   "This provider is not taking new requests right now.")
    if clean["categoryId"] not in (listing_data.get("categoryIds") or []):
        raise fail(Code.INVALID_ARGUMENT,
                   "This provider does not offer that service.")

    category = db.document(f"categories/{clean['categoryId']}").get()
    category_data = category.to_dict() if category.exists else None
    if not category_data or category_data.get("isActive") is not True:
        raise fail(Code.INVALID_ARGUMENT, "That service is not available.")

    open_requests = list(
        db.collection("bookings")
        .where(filter=_filter("customerId", uid))
        .where(filter=_filter("status", state.REQUESTED))
        .limit(MAX_OPEN_REQUESTS)
        .stream()
    )
    if len(open_requests) >= MAX_OPEN_REQUESTS:
        raise fail(Code.RESOURCE_EXHAUSTED,
                   "You have too many open requests. Wait for answers or cancel some.")

    user = db.document(f"users/{uid}").get()
    user_data = user.to_dict() if user.exists else {}

    ref = db.document(f"bookings/{clean['bookingId']}")
    booking = {
        "bookingId": clean["bookingId"],
        "customerId": uid,
        "customerName": user_data.get("fullName", ""),
        "providerId": clean["providerId"],
        "providerName": listing_data.get("fullName", ""),
        "categoryId": clean["categoryId"],
        "categoryName": category_data.get("name", clean["categoryId"]),
        "description": clean["description"],
        "imageUrls": image_paths(uid, clean["bookingId"], clean["imageCount"]),
        "address": clean["address"],
        "preferredDate": clean["preferredDate"],
        "preferredTime": clean["preferredTime"],
        "status": state.REQUESTED,
        "quotationId": None,
        "createdAt": firestore.SERVER_TIMESTAMP,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }
    event_ref, event = _event(db, ref, state.REQUESTED, uid)

    batch = db.batch()
    batch.create(ref, booking)  # fails if this id already exists
    batch.set(event_ref, event)
    try:
        batch.commit()
    except AlreadyExists:
        raise fail(Code.ALREADY_EXISTS, "This booking was already created.")
    return {"bookingId": clean["bookingId"], "status": state.REQUESTED}


def _filter(field, value):
    from google.cloud.firestore_v1.base_query import FieldFilter
    return FieldFilter(field, "==", value)


# ------------------------------------------------------- status changes ----

def _booking_id(data):
    booking_id = data.get("bookingId") if isinstance(data, dict) else None
    if not isinstance(booking_id, str) or not _ID.match(booking_id):
        raise fail(Code.INVALID_ARGUMENT, "Invalid booking id.")
    return booking_id


def _optional_note(data, low, high, required=False):
    note = data.get("reason")
    if note is None or note == "":
        if required:
            raise fail(Code.INVALID_ARGUMENT,
                       f"Give a reason of {low} to {high} characters.")
        return None
    if not isinstance(note, str) or not low <= len(note.strip()) <= high:
        raise fail(Code.INVALID_ARGUMENT,
                   f"The reason must be {low} to {high} characters.")
    return note.strip()


def change_in_transaction(transaction, ref, event_ref, actor_uid, actor_role,
                          new_status, note, db=None, extra=None):
    snapshot = ref.get(transaction=transaction)
    if not snapshot.exists:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    booking = snapshot.to_dict() or {}

    owner_field = "customerId" if actor_role == "customer" else "providerId"
    if booking.get(owner_field) != actor_uid:
        # Same answer as "not found": do not reveal other people's bookings.
        raise fail(Code.NOT_FOUND, "Booking not found.")

    reason = state.check_transition(booking.get("status"), new_status, actor_role)
    if reason:
        raise fail(Code.FAILED_PRECONDITION, reason)

    update = {"status": new_status, "updatedAt": firestore.SERVER_TIMESTAMP}
    if note:
        update["statusNote"] = note
    if extra:
        update.update(extra)
    transaction.update(ref, update)

    # Cancelling while a quotation is waiting closes that quotation too, so
    # it can never be accepted later.
    quotation_id = booking.get("quotationId")
    if new_status == state.CANCELLED and quotation_id and db is not None:
        transaction.update(db.document(f"quotations/{quotation_id}"), {
            "status": "withdrawn",
            "updatedAt": firestore.SERVER_TIMESTAMP,
        })

    # A finished job counts towards the provider's totals (Phase 10). The
    # price is the one the customer agreed to; no quotation means 0.
    if new_status == state.COMPLETED and db is not None:
        price = booking.get("quotedPrice")
        price = price if isinstance(price, int) and not isinstance(price, bool) else 0
        transaction.update(db.document(f"providers/{actor_uid}"), {
            "completedJobs": firestore.Increment(1),
            "totalEarnings": firestore.Increment(price),
        })

    transaction.set(event_ref, {
        "status": new_status,
        "actorId": actor_uid,
        "note": note,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })


def _change(db, booking_id, actor_uid, actor_role, new_status, note, extra=None):
    ref = db.document(f"bookings/{booking_id}")
    event_ref = ref.collection("events").document()
    run = firestore.transactional(change_in_transaction)
    run(db.transaction(), ref, event_ref, actor_uid, actor_role, new_status,
        note, db, extra)
    return {"bookingId": booking_id, "status": new_status}


def cancel_logic(auth_data, data, db):
    uid = require_role(auth_data, "customer")
    booking_id = _booking_id(data)
    note = _optional_note(data, 3, 300)
    return _change(db, booking_id, uid, "customer", state.CANCELLED, note)


def respond_logic(auth_data, data, db):
    """A provider accepts or rejects a requested booking."""
    uid = require_role(auth_data, "provider")
    booking_id = _booking_id(data)
    decision = data.get("decision")
    if decision not in ("accept", "reject"):
        raise fail(Code.INVALID_ARGUMENT, "Decision must be accept or reject.")
    if decision == "reject":
        note = _optional_note(data, 10, 300, required=True)
        new_status = state.REJECTED
    else:
        note = None
        new_status = state.ACCEPTED
    return _change(db, booking_id, uid, "provider", new_status, note)


# ------------------------------------------------------ job progress (9) ----

def start_job_logic(auth_data, data, db):
    """The provider starts a confirmed job (confirmed -> in progress)."""
    uid = require_role(auth_data, "provider")
    booking_id = _booking_id(data)
    note = _optional_note(data, 3, 300)
    return _change(db, booking_id, uid, "provider", state.IN_PROGRESS, note,
                   extra={"startedAt": firestore.SERVER_TIMESTAMP})


def complete_job_logic(auth_data, data, db):
    """The provider finishes the job (in progress -> completed)."""
    uid = require_role(auth_data, "provider")
    booking_id = _booking_id(data)
    note = _optional_note(data, 3, 300)
    return _change(db, booking_id, uid, "provider", state.COMPLETED, note,
                   extra={"completedAt": firestore.SERVER_TIMESTAMP})
