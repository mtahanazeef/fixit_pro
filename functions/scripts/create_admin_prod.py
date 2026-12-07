r"""Create the FIRST administrator in the REAL Firebase project.

Admins cannot sign up in the app (by design), so the first one is made here.
This script talks to PRODUCTION. It never uses the emulators.

Before running:
  1. gcloud auth application-default login      (sign in as the project owner)
  2. gcloud config set project <your-project-id>
Run from the `functions` folder:
    venv\Scripts\python.exe scripts\create_admin_prod.py <project-id> admin@example.com
It asks for a password (not shown) and asks you to type the project id again
to confirm. Safe to run again for the same email.
"""

import getpass
import os
import sys

# Make sure no emulator setting from an earlier session leaks in.
for _name in ("FIRESTORE_EMULATOR_HOST", "FIREBASE_AUTH_EMULATOR_HOST"):
    os.environ.pop(_name, None)

import firebase_admin  # noqa: E402
from firebase_admin import auth, firestore  # noqa: E402


def main():
    if len(sys.argv) != 3:
        sys.exit("Usage: create_admin_prod.py <project-id> <email>")
    project_id, email = sys.argv[1].strip(), sys.argv[2].strip().lower()

    print(f"This will create or update an ADMIN in the REAL project: {project_id}")
    if input("Type the project id again to continue: ").strip() != project_id:
        sys.exit("Project ids did not match. Nothing was changed.")

    password = getpass.getpass("Password (min 12 chars): ")
    if len(password) < 12:
        sys.exit("Use at least 12 characters for a real admin account.")

    firebase_admin.initialize_app(options={"projectId": project_id})
    db = firestore.client()
    try:
        user = auth.get_user_by_email(email)
        auth.update_user(user.uid, password=password, email_verified=True)
    except auth.UserNotFoundError:
        user = auth.create_user(
            email=email, password=password,
            display_name="FixIt Admin", email_verified=True,
        )
    auth.set_custom_user_claims(user.uid, {"role": "admin"})
    db.document(f"users/{user.uid}").set(
        {
            "uid": user.uid,
            "fullName": "FixIt Admin",
            "email": email,
            "phone": "",
            "role": "admin",
            "profileImage": None,
            "isActive": True,
            "createdAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        }
    )
    print(f"Admin ready: {email} (uid {user.uid}). Sign in on the admin dashboard.")


if __name__ == "__main__":
    main()
