"""Quotations (Phase 8).

A provider who accepted a booking sends ONE price. The customer accepts or
rejects it. Accepting confirms the booking; rejecting sends the booking back
to "accepted" so the provider may send a new price (up to 3 in total).

Both answers run in a transaction, so a quotation can be accepted only once
and the booking and quotation can never disagree. Prices are whole rupees.
"""

from firebase_admin import firestore
from firebase_functions import https_fn

import booking_state as state
from bookings import _booking_id, _optional_note, fail
from verification import require_role

Code = https_fn.FunctionsErrorCode

MIN_PRICE = 100
MAX_PRICE = 1_000_000
MAX_QUOTATIONS = 3


def parse_submit(data):
    """Validate a new quotation. Returns (booking_id, price, description)."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    booking_id = _booking_id(data)

    price = data.get("estimatedPrice")
    if isinstance(price, bool) or not isinstance(price, int) \
            or not MIN_PRICE <= price <= MAX_PRICE:
        raise fail(
            Code.INVALID_ARGUMENT,
            f"The price must be a whole number from Rs {MIN_PRICE} "
            f"to Rs {MAX_PRICE:,}.",
        )

    description = data.get("description")
    if not isinstance(description, str) or not 10 <= len(description.strip()) <= 500:
        raise fail(Code.INVALID_ARGUMENT,
                   "Describe the work and price in 10 to 500 characters.")
    return booking_id, price, description.strip()


def parse_response(data):
    """Validate the customer's answer. Returns (quotation_id, decision, note)."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    quotation_id = data.get("quotationId")
    if not isinstance(quotation_id, str) or not _valid_id(quotation_id):
        raise fail(Code.INVALID_ARGUMENT, "Invalid quotation id.")
    decision = data.get("decision")
    if decision not in ("accept", "reject"):
        raise fail(Code.INVALID_ARGUMENT, "Decision must be accept or reject.")
    note = _optional_note(data, 3, 300) if decision == "reject" else None
    return quotation_id, decision, note


def _valid_id(value):
    # Firestore auto ids are 20 letters and digits.
    return 1 <= len(value) <= 64 and value.replace("-", "").replace("_", "").isalnum()


# --------------------------------------------------------------- submit ----

def submit_in_transaction(transaction, booking_ref, quotation_ref, event_ref,
                          provider_uid, price, description):
    snapshot = booking_ref.get(transaction=transaction)
    if not snapshot.exists:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    booking = snapshot.to_dict() or {}
    if booking.get("providerId") != provider_uid:
        raise fail(Code.NOT_FOUND, "Booking not found.")

    reason = state.check_transition(
        booking.get("status"), state.QUOTATION_SENT, "provider")
    if reason:
        raise fail(Code.FAILED_PRECONDITION,
                   "You can send a quotation only for an accepted booking.")

    count = booking.get("quotationCount", 0)
    count = count if isinstance(count, int) else 0
    if count >= MAX_QUOTATIONS:
        raise fail(Code.RESOURCE_EXHAUSTED,
                   f"You have already sent {MAX_QUOTATIONS} quotations for this booking.")

    transaction.set(quotation_ref, {
        "quotationId": quotation_ref.id,
        "bookingId": booking.get("bookingId"),
        "providerId": provider_uid,
        "providerName": booking.get("providerName", ""),
        "customerId": booking.get("customerId"),
        "estimatedPrice": price,
        "description": description,
        "status": "sent",
        "createdAt": firestore.SERVER_TIMESTAMP,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    transaction.update(booking_ref, {
        "status": state.QUOTATION_SENT,
        "quotationId": quotation_ref.id,
        "quotedPrice": price,
        "quotationCount": count + 1,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    transaction.set(event_ref, {
        "status": state.QUOTATION_SENT,
        "actorId": provider_uid,
        "note": f"Rs {price:,}",
        "createdAt": firestore.SERVER_TIMESTAMP,
    })


def submit_logic(auth_data, data, db):
    uid = require_role(auth_data, "provider")
    booking_id, price, description = parse_submit(data)
    booking_ref = db.document(f"bookings/{booking_id}")
    quotation_ref = db.collection("quotations").document()
    event_ref = booking_ref.collection("events").document()
    run = firestore.transactional(submit_in_transaction)
    run(db.transaction(), booking_ref, quotation_ref, event_ref,
        uid, price, description)
    return {"quotationId": quotation_ref.id, "status": state.QUOTATION_SENT}


# -------------------------------------------------------------- respond ----

def respond_in_transaction(transaction, db, quotation_ref,
                           customer_uid, decision, note):
    # All reads first, then all writes.
    q_snapshot = quotation_ref.get(transaction=transaction)
    if not q_snapshot.exists:
        raise fail(Code.NOT_FOUND, "Quotation not found.")
    quotation = q_snapshot.to_dict() or {}
    if quotation.get("customerId") != customer_uid:
        raise fail(Code.NOT_FOUND, "Quotation not found.")
    if quotation.get("status") != "sent":
        raise fail(Code.FAILED_PRECONDITION,
                   "This quotation was already answered or withdrawn.")

    booking_ref = db.document(f"bookings/{quotation.get('bookingId')}")
    b_snapshot = booking_ref.get(transaction=transaction)
    if not b_snapshot.exists:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    booking = b_snapshot.to_dict() or {}
    if booking.get("quotationId") != quotation_ref.id:
        raise fail(Code.FAILED_PRECONDITION,
                   "This quotation is no longer the current one.")

    accepted = decision == "accept"
    new_status = state.CONFIRMED if accepted else state.ACCEPTED
    reason = state.check_transition(booking.get("status"), new_status, "customer")
    if reason:
        raise fail(Code.FAILED_PRECONDITION, reason)

    transaction.update(quotation_ref, {
        "status": "accepted" if accepted else "rejected",
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    booking_update = {"status": new_status, "updatedAt": firestore.SERVER_TIMESTAMP}
    if not accepted:
        # Back to "accepted": the provider may send a new price.
        booking_update["quotationId"] = None
        booking_update["quotedPrice"] = None
    transaction.update(booking_ref, booking_update)
    event_ref = booking_ref.collection("events").document()
    transaction.set(event_ref, {
        "status": new_status,
        "actorId": customer_uid,
        "note": note if note else (
            f"Quotation of Rs {quotation.get('estimatedPrice'):,} accepted"
            if accepted and isinstance(quotation.get("estimatedPrice"), int)
            else None),
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return new_status


def respond_logic(auth_data, data, db):
    uid = require_role(auth_data, "customer")
    quotation_id, decision, note = parse_response(data)
    quotation_ref = db.document(f"quotations/{quotation_id}")
    run = firestore.transactional(respond_in_transaction)
    status = run(db.transaction(), db, quotation_ref, uid, decision, note)
    return {"quotationId": quotation_id, "status": status}
