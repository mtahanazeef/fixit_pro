"""FixIt Pro Cloud Functions (Python).

Deploy with `firebase deploy --only functions` (needs the Blaze plan).
During development the functions run in the Firebase emulator.
"""

from firebase_admin import auth, firestore, initialize_app
from firebase_admin.auth import EmailAlreadyExistsError
from firebase_functions import https_fn, logger
from firebase_functions.options import set_global_options

from validation import ValidationError, parse_registration

# Same region as Firestore (Mumbai). Keep in sync with kFunctionsRegion in
# the Flutter app (lib/core/firebase/firebase_bootstrap.dart).
set_global_options(region="asia-south1", max_instances=10)

initialize_app()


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
                    "completedJobs": 0,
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


@https_fn.on_call()
def register_account(req: https_fn.CallableRequest) -> dict:
    """Public sign-up for customers and providers (called by the app)."""
    return register_account_logic(req.data)
