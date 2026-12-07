"""FixIt Pro Cloud Functions (Python).

Deploy with `firebase deploy --only functions` (needs the Blaze plan).
During development the functions run in the Firebase emulator.
"""

import functools

from firebase_admin import auth, firestore, initialize_app
from firebase_admin.auth import EmailAlreadyExistsError
from firebase_functions import firestore_fn, https_fn, logger
from firebase_functions.options import set_global_options

import admin
import assistant
import bookings
import chats
import feedback
import listings
import notifications
import quotations
import ratelimit
import verification
from validation import ValidationError, parse_registration

# Same region as Firestore (Mumbai). Keep in sync with kFunctionsRegion in
# the Flutter app (lib/core/firebase/firebase_bootstrap.dart).
set_global_options(region="asia-south1", max_instances=10)

initialize_app()

# Every callable uses this. App Check is enforced only when the environment
# variable ENFORCE_APP_CHECK is "true" (production); emulators skip it.
_call = functools.partial(
    https_fn.on_call, enforce_app_check=ratelimit.app_check_enforced())


def register_account_logic(data):
    """Create a customer or provider account and return its role.

    Why this runs on the backend and not in the app:
      * The role is stored as a Firebase Auth custom claim, which only the
        backend can set. Nobody can register themselves as an admin.
      * The Auth user and its Firestore documents are created together and
        rolled back together if something fails (no half-created accounts).

    Raises https_fn.HttpsError, so callers get a clean error code.
    """
    try:
        registration = parse_registration(data)
    except ValidationError as error:
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.INVALID_ARGUMENT, str(error)
        )

    try:
        user = auth.create_user(
            email=registration.email,
            password=registration.password,
            display_name=registration.full_name,
            email_verified=False,
        )
    except EmailAlreadyExistsError:
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.ALREADY_EXISTS,
            "An account with this email already exists.",
        )
    except Exception as error:  # noqa: BLE001 - never leak details to clients
        logger.error("create_user failed", error=type(error).__name__)
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.INTERNAL,
            "Could not create the account. Please try again.",
        )

    uid = user.uid
    db = firestore.client()

    try:
        batch = db.batch()
        batch.set(
            db.document(f"users/{uid}"),
            {
                "uid": uid,
                "fullName": registration.full_name,
                "email": registration.email,
                "phone": registration.phone,
                "role": registration.role,
                "profileImage": None,
                "isActive": True,
                "createdAt": firestore.SERVER_TIMESTAMP,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
        )
        if registration.role == "provider":
            # Providers start as "pending" and cannot accept jobs until an
            # admin approves them (Phase 5 and Phase 12).
            batch.set(
                db.document(f"providers/{uid}"),
                {
                    "providerId": uid,
                    "skills": [],
                    "experienceYears": 0,
                    "description": "",
                    "serviceAreas": [],
                    "categoryIds": [],
                    "verificationStatus": "pending",
                    "verificationDocuments": [],
                    "availability": {},
                    "averageRating": 0,
                    "reviewCount": 0,
                    "completedJobs": 0,
                    "totalEarnings": 0,
                    "isAvailable": True,
                    "createdAt": firestore.SERVER_TIMESTAMP,
                },
            )
        batch.commit()
        auth.set_custom_user_claims(uid, {"role": registration.role})
    except Exception as error:  # noqa: BLE001
        logger.error(
            "registration failed, rolling back",
            uid=uid,
            error=type(error).__name__,
        )
        _roll_back(db, uid)
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.INTERNAL,
            "Could not create the account. Please try again.",
        )

    return {"role": registration.role}


def _roll_back(db, uid):
    """Best-effort cleanup so a failed sign-up leaves nothing behind."""
    for undo in (
        lambda: auth.delete_user(uid),
        lambda: db.document(f"users/{uid}").delete(),
        lambda: db.document(f"providers/{uid}").delete(),
    ):
        try:
            undo()
        except Exception as error:  # noqa: BLE001
            logger.error("rollback step failed", error=type(error).__name__)


@_call()
def register_account(req: https_fn.CallableRequest) -> dict:
    """Public sign-up for customers and providers (called by the app)."""
    return register_account_logic(req.data)


@_call()
def submit_verification(req: https_fn.CallableRequest) -> dict:
    """A provider sends their completed profile for admin review."""
    ratelimit.enforce(req.auth, "submit_verification", firestore.client())
    return verification.submit_logic(req.auth, firestore.client())


@_call()
def review_provider(req: https_fn.CallableRequest) -> dict:
    """An admin approves or rejects a submitted provider profile."""
    return verification.review_logic(req.auth, req.data, firestore.client())


@firestore_fn.on_document_written(document="providers/{uid}")
def sync_listing_from_provider(event: firestore_fn.Event) -> None:
    """Keep the public listing in step with the provider document."""
    listings.sync_listing(firestore.client(), event.params["uid"])


@firestore_fn.on_document_written(document="users/{uid}")
def sync_listing_from_user(event: firestore_fn.Event) -> None:
    """A provider's name or photo changed (or the account was disabled)."""
    after = event.data.after if event.data else None
    if after is not None and after.to_dict().get("role") != "provider":
        return  # customers and admins never have listings
    listings.sync_listing(firestore.client(), event.params["uid"])


@_call()
def create_booking(req: https_fn.CallableRequest) -> dict:
    """A customer asks one provider for a service."""
    ratelimit.enforce(req.auth, "create_booking", firestore.client())
    return bookings.create_logic(req.auth, req.data, firestore.client())


@_call()
def cancel_booking(req: https_fn.CallableRequest) -> dict:
    """A customer cancels their own booking, while that is still allowed."""
    return bookings.cancel_logic(req.auth, req.data, firestore.client())


@_call()
def respond_to_booking(req: https_fn.CallableRequest) -> dict:
    """A provider accepts or rejects a booking request."""
    return bookings.respond_logic(req.auth, req.data, firestore.client())


@_call()
def start_job(req: https_fn.CallableRequest) -> dict:
    """A provider starts work on a confirmed booking."""
    return bookings.start_job_logic(req.auth, req.data, firestore.client())


@_call()
def complete_job(req: https_fn.CallableRequest) -> dict:
    """A provider marks an in-progress booking as completed."""
    return bookings.complete_job_logic(req.auth, req.data, firestore.client())


@_call()
def submit_quotation(req: https_fn.CallableRequest) -> dict:
    """A provider sends a price for a booking they accepted."""
    ratelimit.enforce(req.auth, "submit_quotation", firestore.client())
    return quotations.submit_logic(req.auth, req.data, firestore.client())


@_call()
def respond_to_quotation(req: https_fn.CallableRequest) -> dict:
    """A customer accepts or rejects a quotation."""
    return quotations.respond_logic(req.auth, req.data, firestore.client())


# ---------------------------------------------------- Phase 11: chat, push --

@_call()
def send_message(req: https_fn.CallableRequest) -> dict:
    """Send a chat message about a booking."""
    ratelimit.enforce(req.auth, "send_message", firestore.client())
    return chats.send_logic(req.auth, req.data, firestore.client())


@_call()
def mark_chat_read(req: https_fn.CallableRequest) -> dict:
    """The caller opened the chat: reset their unread counter."""
    return chats.mark_read_logic(req.auth, req.data, firestore.client())


@_call()
def register_device_token(req: https_fn.CallableRequest) -> dict:
    """Remember this phone for push messages."""
    ratelimit.enforce(req.auth, "register_device_token", firestore.client())
    return notifications.register_token_logic(
        req.auth, req.data, firestore.client())


@_call()
def unregister_device_token(req: https_fn.CallableRequest) -> dict:
    """Stop push messages to this phone (called on log out)."""
    return notifications.unregister_token_logic(
        req.auth, req.data, firestore.client())


def _snapshot_data(snapshot):
    return snapshot.to_dict() if snapshot is not None and snapshot.exists else None


@firestore_fn.on_document_written(document="bookings/{bookingId}")
def notify_booking_change(event: firestore_fn.Event) -> None:
    """Tell the other person when a booking changes status."""
    if event.data is None:
        return
    note = notifications.booking_notification(
        event.params["bookingId"],
        _snapshot_data(event.data.before),
        _snapshot_data(event.data.after),
    )
    notifications.deliver(firestore.client(), note)


@firestore_fn.on_document_created(
    document="chats/{bookingId}/messages/{messageId}")
def notify_new_message(event: firestore_fn.Event) -> None:
    """Tell the other person about a new chat message."""
    if event.data is None:
        return
    db = firestore.client()
    booking_id = event.params["bookingId"]
    chat = db.collection("chats").document(booking_id).get()
    note = notifications.message_notification(
        booking_id, chat.to_dict() or {}, event.data.to_dict() or {})
    notifications.deliver(db, note)


# ----------------------------------------------------- Phase 12: admin ------

@_call()
def set_user_active(req: https_fn.CallableRequest) -> dict:
    """Admin: suspend or restore a customer or provider account."""
    return admin.set_active_logic(req.auth, req.data, firestore.client())


@_call()
def save_category(req: https_fn.CallableRequest) -> dict:
    """Admin: create or update a service category."""
    return admin.save_category_logic(req.auth, req.data, firestore.client())


# ------------------------------------------------------ Phase 13: AI --------

@_call()
def ask_assistant(req: https_fn.CallableRequest) -> dict:
    """Customer or provider: ask FixIt AI which service they need."""
    return assistant.ask_logic(
        req.auth, req.data, firestore.client(), assistant.default_client()
    )


# --------------------------------------------- Phase 14: reviews, complaints ---

@_call()
def submit_review(req: https_fn.CallableRequest) -> dict:
    """Customer: rate a completed job (once)."""
    ratelimit.enforce(req.auth, "submit_review", firestore.client())
    return feedback.submit_review_logic(req.auth, req.data, firestore.client())


@_call()
def file_complaint(req: https_fn.CallableRequest) -> dict:
    """Customer or provider: report a problem with a booking."""
    ratelimit.enforce(req.auth, "file_complaint", firestore.client())
    return feedback.file_complaint_logic(req.auth, req.data, firestore.client())


@_call()
def resolve_complaint(req: https_fn.CallableRequest) -> dict:
    """Admin: close a complaint with a note."""
    return feedback.resolve_complaint_logic(req.auth, req.data, firestore.client())
