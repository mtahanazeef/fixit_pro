r"""Create an admin account in the Auth/Firestore EMULATORS.

Admins cannot sign up in the app (by design). Run:
    venv\Scripts\python.exe scripts\create_admin.py admin@fixit.test
It asks for a password (not shown). Safe to run again for the same email.
"""

import getpass
import sys

from firebase_admin import auth

from _emulator import firestore, init


def main():
    if len(sys.argv) != 2:
        sys.exit("Usage: create_admin.py <email>")
    email = sys.argv[1].strip().lower()
    password = getpass.getpass("Password (min 8 chars): ")
    if len(password) < 8:
        sys.exit("Password must be at least 8 characters.")

    db = init()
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
            "phone": "03000000000",
            "role": "admin",
            "profileImage": None,
            "isActive": True,
            "createdAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        }
    )
    print(f"Admin ready: {email} (uid {user.uid})")


if __name__ == "__main__":
    main()
