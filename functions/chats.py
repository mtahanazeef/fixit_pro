"""Booking chat (Phase 11).

One chat per booking: `chats/{bookingId}` plus `chats/{bookingId}/messages`.
Clients can read their own chats but never write (see firestore.rules), so
every message goes through `send_message`, which checks the sender, the
booking status, the length and the sending speed.
"""

from datetime import datetime, timedelta, timezone

from firebase_admin import firestore
from firebase_functions import https_fn

import bookings
import booking_state as state

Code = https_fn.FunctionsErrorCode
fail = bookings.fail

MAX_TEXT = 1000
PREVIEW_LENGTH = 100
MIN_SECONDS_BETWEEN_MESSAGES = 1

# Chat opens once the provider accepted, and stays open after completion so
# both sides can sort out last details. It is closed for requests that were
# never answered and for rejected or cancelled bookings.
CHAT_STATUSES = frozenset({
    state.ACCEPTED, state.QUOTATION_SENT, state.CONFIRMED,
    state.IN_PROGRESS, state.COMPLETED,
})


def parse_send(data):
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    booking_id = bookings._booking_id(data)
    text = data.get("text")
    if not isinstance(text, str) or not text.strip():
        raise fail(Code.INVALID_ARGUMENT, "Write a message first.")
    text = text.strip()
    if len(text) > MAX_TEXT:
        raise fail(Code.INVALID_ARGUMENT,
                   f"Messages can have at most {MAX_TEXT} characters.")
    return booking_id, text


def _party(auth_data, booking):
    """('customer'|'provider', uid) if the caller is part of this booking."""
    if auth_data is None:
        raise fail(Code.UNAUTHENTICATED, "Please sign in first.")
    uid = auth_data.uid
    role = (auth_data.token or {}).get("role")
    if role == "customer" and booking.get("customerId") == uid:
        return "customer", uid
    if role == "provider" and booking.get("providerId") == uid:
        return "provider", uid
    # Same answer as a missing booking: do not reveal other people's bookings.
    raise fail(Code.NOT_FOUND, "Booking not found.")


def _as_utc(value):
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    return None


def send_in_transaction(transaction, db, booking_ref, chat_ref, message_ref,
                        auth_data, text, now):
    booking_doc = booking_ref.get(transaction=transaction)
    if not booking_doc.exists:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    booking = booking_doc.to_dict() or {}
    role, uid = _party(auth_data, booking)

    if booking.get("status") not in CHAT_STATUSES:
        raise fail(Code.FAILED_PRECONDITION,
                   "Chat opens after the provider accepts the request.")

    chat_doc = chat_ref.get(transaction=transaction)
    chat = (chat_doc.to_dict() or {}) if chat_doc.exists else {}
    last = _as_utc(chat.get("lastMessageAt"))
    if (chat.get("lastSenderId") == uid and last is not None
            and now - last < timedelta(seconds=MIN_SECONDS_BETWEEN_MESSAGES)):
        raise fail(Code.RESOURCE_EXHAUSTED, "You are sending messages too fast.")

    other = "provider" if role == "customer" else "customer"
    transaction.set(message_ref, {
        "senderId": uid,
        "senderRole": role,
        "text": text,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    transaction.set(chat_ref, {
        "bookingId": booking_ref.id,
        "customerId": booking.get("customerId"),
        "providerId": booking.get("providerId"),
        "lastMessage": text[:PREVIEW_LENGTH],
        "lastSenderId": uid,
        # The server time is what the speed limit compares against, so use
        # the same clock for it here.
        "lastMessageAt": now,
        f"{other}Unread": firestore.Increment(1),
    }, merge=True)
    return {"messageId": message_ref.id}


def send_logic(auth_data, data, db, now=None):
    booking_id, text = parse_send(data)
    now = now or datetime.now(timezone.utc)
    booking_ref = db.collection("bookings").document(booking_id)
    chat_ref = db.collection("chats").document(booking_id)
    message_ref = chat_ref.collection("messages").document()
    run = firestore.transactional(send_in_transaction)
    return run(db.transaction(), db, booking_ref, chat_ref, message_ref,
               auth_data, text, now)


def mark_read_logic(auth_data, data, db):
    """The caller has opened the chat: reset their unread counter."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    booking_id = bookings._booking_id(data)
    booking_doc = db.collection("bookings").document(booking_id).get()
    if not booking_doc.exists:
        raise fail(Code.NOT_FOUND, "Booking not found.")
    role, _ = _party(auth_data, booking_doc.to_dict() or {})
    chat_ref = db.collection("chats").document(booking_id)
    if chat_ref.get().exists:
        chat_ref.update({f"{role}Unread": 0})
    return {"bookingId": booking_id}
