"""Admin actions (Phase 12): suspend or restore accounts, manage categories.

Everything the admin dashboard changes goes through these functions, so each
change is checked, and recorded in `audit_logs`. The admin app can only READ
data directly (see firestore.rules).
"""

import re

from firebase_admin import auth, firestore
from firebase_functions import https_fn

from verification import fail, require_role

Code = https_fn.FunctionsErrorCode

CATEGORY_ID = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
NAME_MIN, NAME_MAX = 2, 40
MAX_SORT_ORDER = 999


def _uid(value):
    if not isinstance(value, str) or not 1 <= len(value) <= 128 or "/" in value:
        raise fail(Code.INVALID_ARGUMENT, "A valid uid is required.")
    return value


# ------------------------------------------------------------ accounts ----

def parse_set_active(data):
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    uid = _uid(data.get("uid"))
    active = data.get("isActive")
    if not isinstance(active, bool):
        raise fail(Code.INVALID_ARGUMENT, "isActive must be true or false.")
    return uid, active


def set_active_logic(auth_data, data, db, auth_api=auth):
    """Suspend (isActive false) or restore a customer or provider account.

    A suspended user cannot sign in, loses their sessions, and (if a provider)
    disappears from search because the listing sync removes them.
    """
    admin_uid = require_role(auth_data, "admin")
    uid, active = parse_set_active(data)
    if uid == admin_uid:
        raise fail(Code.FAILED_PRECONDITION, "You cannot suspend your own account.")

    user_ref = db.document(f"users/{uid}")
    snapshot = user_ref.get()
    if not snapshot.exists:
        raise fail(Code.NOT_FOUND, "User not found.")
    if (snapshot.to_dict() or {}).get("role") == "admin":
        raise fail(Code.PERMISSION_DENIED,
                   "Admin accounts cannot be changed here.")

    user_ref.update({"isActive": active, "updatedAt": firestore.SERVER_TIMESTAMP})
    # Disabling blocks new sign-ins; revoking ends the sessions that exist.
    auth_api.update_user(uid, disabled=not active)
    if not active:
        auth_api.revoke_refresh_tokens(uid)

    db.collection("audit_logs").document().set({
        "action": "user_activated" if active else "user_suspended",
        "adminId": admin_uid,
        "targetId": uid,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return {"uid": uid, "isActive": active}


# ---------------------------------------------------------- categories ----

def parse_category(data):
    """Returns (category_id, fields). `isNew` says whether it must not exist."""
    if not isinstance(data, dict):
        raise fail(Code.INVALID_ARGUMENT, "Invalid request.")
    category_id = data.get("categoryId")
    if not isinstance(category_id, str) or not 2 <= len(category_id) <= 40 \
            or not CATEGORY_ID.match(category_id):
        raise fail(Code.INVALID_ARGUMENT,
                   "The id must be lowercase letters, digits and dashes, "
                   "for example ac-repair.")
    name = data.get("name")
    name = name.strip() if isinstance(name, str) else ""
    if not NAME_MIN <= len(name) <= NAME_MAX:
        raise fail(Code.INVALID_ARGUMENT,
                   f"The name needs {NAME_MIN} to {NAME_MAX} characters.")
    order = data.get("sortOrder")
    if not isinstance(order, int) or isinstance(order, bool) \
            or not 0 <= order <= MAX_SORT_ORDER:
        raise fail(Code.INVALID_ARGUMENT,
                   f"The order must be a whole number from 0 to {MAX_SORT_ORDER}.")
    active = data.get("isActive")
    if not isinstance(active, bool):
        raise fail(Code.INVALID_ARGUMENT, "isActive must be true or false.")
    is_new = data.get("isNew") is True
    return category_id, {"name": name, "sortOrder": order, "isActive": active}, is_new


def save_category_logic(auth_data, data, db):
    """Create a category (isNew true) or update an existing one."""
    admin_uid = require_role(auth_data, "admin")
    category_id, fields, is_new = parse_category(data)
    ref = db.document(f"categories/{category_id}")
    exists = ref.get().exists

    if is_new and exists:
        raise fail(Code.ALREADY_EXISTS, "A category with this id already exists.")
    if not is_new and not exists:
        raise fail(Code.NOT_FOUND, "Category not found.")

    if is_new:
        ref.set({**fields, "icon": "build",
                 "createdAt": firestore.SERVER_TIMESTAMP})
    else:
        ref.update({**fields, "updatedAt": firestore.SERVER_TIMESTAMP})

    db.collection("audit_logs").document().set({
        "action": "category_created" if is_new else "category_updated",
        "adminId": admin_uid,
        "targetId": category_id,
        "createdAt": firestore.SERVER_TIMESTAMP,
    })
    return {"categoryId": category_id}
