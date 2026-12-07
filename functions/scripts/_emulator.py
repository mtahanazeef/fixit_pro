"""Shared setup for the dev scripts. They talk to the EMULATORS only."""

import os

PROJECT_ID = "fixit-pro-dev"
REGION = "asia-south1"

# setdefault: respects values you already exported, never points at production
# unless you deliberately remove these lines.
os.environ.setdefault("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080")
os.environ.setdefault("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9099")
os.environ.setdefault("GCLOUD_PROJECT", PROJECT_ID)

import firebase_admin  # noqa: E402
from firebase_admin import credentials, firestore  # noqa: E402
from google.auth.credentials import AnonymousCredentials  # noqa: E402


class _EmulatorCredential(credentials.Base):
    """The emulators do not check logins, so no Google account is needed."""

    def get_credential(self):
        return AnonymousCredentials()


def init():
    if not firebase_admin._apps:
        firebase_admin.initialize_app(
            _EmulatorCredential(), options={"projectId": PROJECT_ID}
        )
    return firestore.client()
