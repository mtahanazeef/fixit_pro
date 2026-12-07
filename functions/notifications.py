"""In-app notifications and push messages (Phase 11).

Notifications live in `notifications/{uid}/items/{id}`. Only these functions
create them. The owner can read them and mark them read (see the rules).
Push messages (FCM) are a bonus: if sending fails, the in-app notification
is still there, and a failure never breaks the booking or the chat.
"""

import hashlib

from firebase_admin import firestore, messaging
from firebase_functions import https_fn, logger

import bookings
import booking_state as state

Code = https_fn.FunctionsErrorCode
fail = bookings.fail

MAX_TOKENS_PER_USER = 10
PLATFORMS = ("android", "ios", "web")
BODY_LENGTH = 120


def _short(text):
    text = (text or "").strip()
    return text if len(text) <= BODY_LENGTH else text[: BODY_LENGTH - 1] + "…"


def _note(recipient, title, body, booking_id, kind="booking"):
    return {"recipientId": recipient, "title": title, "body": body,
            "type": kind, "bookingId": booking_id}


def _price(booking):
    price = booking.get("quotedPrice")
    return f"Rs {price:,}" if isinstance(price, int) else ""


def booking_notification(booking_id, before, after):
    """Who should hear about this booking change, and what to tell them.

    `before` is None when the booking was just created. Returns None when
    nobody needs to be told.
    """
    if not after:
        return None  # deleted
    status = after.get("status")
    previous = (before or {}).get("status")
    if status == previous:
        return None  # some other field changed

    customer, provider = after.get("customerId"), after.get("providerId")
    category = after.get("categoryName") or "a service"

    if status == state.REQUESTED:
        who = after.get("customerName") or "A customer"
        return _note(provider, "New booking request",
                     f"{who} needs {category}.", booking_id)
    if status == state.ACCEPTED:
        if previous == state.QUOTATION_SENT:
            return _note(provider, "Quotation rejected",
                         "The customer asked for a new quotation.", booking_id)
        return _note(customer, "Request accepted",
                     f"{after.get('providerName') or 'The provider'} accepted "
                     "your request. A quotation will follow.", booking_id)
    if status == state.QUOTATION_SENT:
        return _note(customer, "New quotation",
                     f"{after.get('providerName') or 'The provider'} sent "
                     f"{_price(after) or 'a price'} for your job.", booking_id)
    if status == state.CONFIRMED:
        return _note(provider, "Quotation accepted",
                     f"{after.get('customerName') or 'The customer'} confirmed "
                     "the booking.", booking_id)
    if status == state.IN_PROGRESS:
        return _note(customer, "Job started",
                     "Your provider started working on the job.", booking_id)
    if status == state.COMPLETED:
        return _note(customer, "Job completed",
                     "Your job was marked as completed.", booking_id)
    if status == state.REJECTED:
        return _note(customer, "Request declined",
                     "The provider could not take this job.", booking_id)
    if status == state.CANCELLED:
        # Only customers cancel (see booking_state.TRANSITIONS).
        return _note(provider, "Booking cancelled",
                     f"{after.get('customerName') or 'The customer'} cancelled "
                     "the booking.", booking_id)
    return None


def message_notification(booking_id, chat, message):
    """Tell the other person in the chat about a new message."""
    sender = message.get("senderId")
    customer, provider = chat.get("customerId"), chat.get("providerId")
    if sender == customer:
        recipient = provider
    elif sender == provider:
        recipient = customer
    else:
        return None
    if not recipient:
        return None
    return _note(recipient, "New message", _short(message.get("text")),
                 booking_id, kind="chat")


def store_notification(db, note):
    """Write the in-app copy. Returns the notification id."""
    ref = db.collection("notifications").document(note["recipientId"]) \
            .collection("items").document()
    ref.set({
        "title": note["title"],
        "body": note["body"],
        "type": note["type"],
        "bookingId": note["bookingId"],
        "isRead": False,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return ref.id


def send_push(db, note):
    """Best-effort FCM message to every device of the recipient."""
    try:
        token_docs = list(db.collection("device_tokens")
                          .document(note["recipientId"])
                          .collection("tokens").stream())
        tokens = [d.to_dict().get("token") for d in token_docs]
        tokens = [t for t in tokens if isinstance(t, str) and t]
        if not tokens:
            return 0
        result = messaging.send_each_for_multicast(messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(
                title=note["title"], body=note["body"]),
            data={"type": note["type"], "bookingId": note["bookingId"]},
        ))
        # Forget devices that no longer exist.
        for doc, response in zip(token_docs, result.responses):
            if not response.success and isinstance(
                    response.exception, messaging.UnregisteredError):
                doc.reference.delete()
        return result.success_count
    except Exception:  # noqa: BLE001 - push must never break the caller
        logger.error("Could not send a push message", exc_info=True)
        return 0


def deliver(db, note):
    """Store the notification, then try to push it."""
    if not note or not note.get("recipientId"):
        return None
    note_id = store_notification(db, note)
    send_push(db, note)
    return note_id


# ----------------------------------------------------------- device tokens --

def token_id(token):
    return hashlib.sha256(token.encode()).hexdigest()[:40]


def _signed_in(auth_data):
    if auth_data is None:
        raise fail(Code.UNAUTHENTICATED, "Please sign in first.")
    return auth_data.uid


def _parse_token(data):
    token = data.get("token") if isinstance(data, dict) else None
    if not isinstance(token, str) or not 20 <= len(token) <= 4096:
        raise fail(Code.INVALID_ARGUMENT, "Invalid device token.")
    return token


def register_token_logic(auth_data, data, db):
    uid = _signed_in(auth_data)
    token = _parse_token(data)
    platform = data.get("platform")
    if platform not in PLATFORMS:
        raise fail(Code.INVALID_ARGUMENT, "Invalid platform.")

    tokens = db.collection("device_tokens").document(uid).collection("tokens")
    mine = token_id(token)

    # A phone belongs to one account at a time. If somebody else signed in on
    # this phone before, stop sending THEIR notifications to it.
    owner_ref = db.collection("device_owners").document(mine)
    previous = owner_ref.get()
    if previous.exists:
        old_uid = (previous.to_dict() or {}).get("uid")
        if isinstance(old_uid, str) and old_uid and old_uid != uid:
            (db.collection("device_tokens").document(old_uid)
               .collection("tokens").document(mine).delete())

    existing = list(tokens.stream())
    others = [d for d in existing if d.id != mine]
    # Keep the newest devices if someone registers many.
    others.sort(key=lambda d: str((d.to_dict() or {}).get("updatedAt")))
    for old in others[: max(0, len(others) - (MAX_TOKENS_PER_USER - 1))]:
        old.reference.delete()
    tokens.document(mine).set({
        "token": token,
        "platform": platform,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    })
    owner_ref.set({"uid": uid, "updatedAt": firestore.SERVER_TIMESTAMP})
    return {"registered": True}


def unregister_token_logic(auth_data, data, db):
    uid = _signed_in(auth_data)
    token = _parse_token(data)
    mine = token_id(token)
    (db.collection("device_tokens").document(uid).collection("tokens")
       .document(mine).delete())
    owner_ref = db.collection("device_owners").document(mine)
    owner = owner_ref.get()
    if owner.exists and (owner.to_dict() or {}).get("uid") == uid:
        owner_ref.delete()
    return {"registered": False}
