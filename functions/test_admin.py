"""Tests for the admin actions with Firebase replaced by mocks."""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from firebase_functions import https_fn

import admin as a


def auth(uid="root", role="admin"):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def code(e):
    return e.value.code


def user_db(user=None, extra=None):
    """A db where users/<uid> and categories/<id> return `user`."""
    db = MagicMock()
    snap = SimpleNamespace(exists=user is not None, to_dict=lambda: user)
    db.document.return_value.get.return_value = snap
    audit = MagicMock()
    db.collection.return_value.document.return_value = audit
    db.audit = audit
    return db


@pytest.fixture(autouse=True)
def fixed_timestamp():
    with patch.object(a.firestore, "SERVER_TIMESTAMP", "TS"):
        yield


# ------------------------------------------------------------ set active ----

def test_admin_suspends_a_user():
    db = user_db({"role": "customer", "isActive": True})
    api = MagicMock()
    result = a.set_active_logic(auth(), {"uid": "u1", "isActive": False}, db, api)
    assert result == {"uid": "u1", "isActive": False}
    db.document.assert_called_with("users/u1")
    db.document.return_value.update.assert_called_once_with(
        {"isActive": False, "updatedAt": "TS"})
    api.update_user.assert_called_once_with("u1", disabled=True)
    api.revoke_refresh_tokens.assert_called_once_with("u1")
    log = db.audit.set.call_args.args[0]
    assert log == {"action": "user_suspended", "adminId": "root",
                   "targetId": "u1", "createdAt": "TS"}


def test_admin_restores_a_user_without_revoking_tokens():
    db = user_db({"role": "provider", "isActive": False})
    api = MagicMock()
    a.set_active_logic(auth(), {"uid": "u1", "isActive": True}, db, api)
    api.update_user.assert_called_once_with("u1", disabled=False)
    api.revoke_refresh_tokens.assert_not_called()
    assert db.audit.set.call_args.args[0]["action"] == "user_activated"


@pytest.mark.parametrize("role", ["customer", "provider", None])
def test_only_admins_can_suspend(role):
    db, api = user_db({"role": "customer"}), MagicMock()
    with pytest.raises(https_fn.HttpsError) as e:
        a.set_active_logic(auth("x", role), {"uid": "u1", "isActive": False}, db, api)
    assert code(e) == "permission-denied"
    api.update_user.assert_not_called()


def test_signed_out_is_refused():
    with pytest.raises(https_fn.HttpsError) as e:
        a.set_active_logic(None, {"uid": "u1", "isActive": False}, user_db(), MagicMock())
    assert code(e) == "unauthenticated"


def test_an_admin_cannot_suspend_themselves():
    db, api = user_db({"role": "admin"}), MagicMock()
    with pytest.raises(https_fn.HttpsError) as e:
        a.set_active_logic(auth("root"), {"uid": "root", "isActive": False}, db, api)
    assert code(e) == "failed-precondition"
    api.update_user.assert_not_called()


def test_admin_accounts_cannot_be_changed():
    db, api = user_db({"role": "admin"}), MagicMock()
    with pytest.raises(https_fn.HttpsError) as e:
        a.set_active_logic(auth(), {"uid": "other-admin", "isActive": False}, db, api)
    assert code(e) == "permission-denied"
    api.update_user.assert_not_called()
    db.document.return_value.update.assert_not_called()


def test_unknown_user():
    db, api = user_db(None), MagicMock()
    with pytest.raises(https_fn.HttpsError) as e:
        a.set_active_logic(auth(), {"uid": "ghost", "isActive": False}, db, api)
    assert code(e) == "not-found"


@pytest.mark.parametrize("data", [None, {}, {"uid": "u1"}, {"isActive": True},
                                  {"uid": "u1", "isActive": "yes"},
                                  {"uid": "u1", "isActive": 1},
                                  {"uid": "a/b", "isActive": True},
                                  {"uid": "", "isActive": True},
                                  {"uid": "x" * 129, "isActive": True}])
def test_set_active_validates_input(data):
    with pytest.raises(https_fn.HttpsError) as e:
        a.set_active_logic(auth(), data, user_db({"role": "customer"}), MagicMock())
    assert code(e) == "invalid-argument"


# ------------------------------------------------------------ categories ----

VALID = {"categoryId": "ac-repair", "name": " AC Repair ", "sortOrder": 2,
         "isActive": True}


def test_admin_creates_a_category():
    db = user_db(None)
    result = a.save_category_logic(auth(), {**VALID, "isNew": True}, db)
    assert result == {"categoryId": "ac-repair"}
    db.document.assert_called_with("categories/ac-repair")
    saved = db.document.return_value.set.call_args.args[0]
    assert saved == {"name": "AC Repair", "sortOrder": 2, "isActive": True,
                     "icon": "build", "createdAt": "TS"}
    assert db.audit.set.call_args.args[0]["action"] == "category_created"


def test_creating_over_an_existing_category_is_refused():
    db = user_db({"name": "x"})
    with pytest.raises(https_fn.HttpsError) as e:
        a.save_category_logic(auth(), {**VALID, "isNew": True}, db)
    assert code(e) == "already-exists"
    db.document.return_value.set.assert_not_called()


def test_admin_updates_a_category_and_keeps_its_icon():
    db = user_db({"name": "Old"})
    a.save_category_logic(auth(), {**VALID, "isActive": False}, db)
    update = db.document.return_value.update.call_args.args[0]
    assert update == {"name": "AC Repair", "sortOrder": 2, "isActive": False,
                      "updatedAt": "TS"}
    assert "icon" not in update and "createdAt" not in update
    assert db.audit.set.call_args.args[0]["action"] == "category_updated"


def test_updating_a_missing_category():
    with pytest.raises(https_fn.HttpsError) as e:
        a.save_category_logic(auth(), VALID, user_db(None))
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["customer", "provider", None])
def test_only_admins_manage_categories(role):
    db = user_db(None)
    with pytest.raises(https_fn.HttpsError) as e:
        a.save_category_logic(auth("x", role), {**VALID, "isNew": True}, db)
    assert code(e) == "permission-denied"
    db.document.return_value.set.assert_not_called()


@pytest.mark.parametrize("change", [
    {"categoryId": "AC Repair"}, {"categoryId": "a"}, {"categoryId": "-x-"},
    {"categoryId": "a/b"}, {"categoryId": "x" * 41}, {"categoryId": 5},
    {"name": "x"}, {"name": "x" * 41}, {"name": "   "}, {"name": 5},
    {"sortOrder": -1}, {"sortOrder": 1000}, {"sortOrder": "1"},
    {"sortOrder": 1.5}, {"sortOrder": True},
    {"isActive": "yes"}, {"isActive": None},
])
def test_category_validation(change):
    with pytest.raises(https_fn.HttpsError) as e:
        a.save_category_logic(auth(), {**VALID, "isNew": True, **change}, user_db(None))
    assert code(e) == "invalid-argument"


def test_category_needs_a_dict():
    with pytest.raises(https_fn.HttpsError) as e:
        a.save_category_logic(auth(), None, user_db(None))
    assert code(e) == "invalid-argument"
