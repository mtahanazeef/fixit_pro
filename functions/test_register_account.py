"""Tests for the registration flow with Firebase replaced by mocks.

They check the logic (what is written, in which order, and what is rolled
back). They do not replace trying the real flow in the emulator.
"""

from unittest.mock import MagicMock, patch

import pytest
from firebase_admin.auth import EmailAlreadyExistsError
from firebase_functions import https_fn

import main

VALID = {
    "email": "ali@example.com",
    "password": "Secret123",
    "fullName": "Ali Khan",
    "phone": "03001234567",
    "role": "customer",
}


@pytest.fixture
def fb():
    """Mocked auth and firestore modules."""
    with patch.object(main, "auth") as auth, patch.object(
        main, "firestore"
    ) as firestore:
        auth.create_user.return_value = MagicMock(uid="uid123")
        db = firestore.client.return_value
        yield auth, firestore, db


def error_code(exc_info):
    return exc_info.value.code


def test_customer_gets_user_doc_and_role_claim(fb):
    auth, _, db = fb
    result = main.register_account_logic(VALID)

    assert result == {"role": "customer"}
    batch = db.batch.return_value
    assert batch.set.call_count == 1  # users only
    db.document.assert_any_call("users/uid123")
    batch.commit.assert_called_once()
    auth.set_custom_user_claims.assert_called_once_with(
        "uid123", {"role": "customer"}
    )


def test_provider_also_gets_pending_provider_doc(fb):
    auth, _, db = fb
    result = main.register_account_logic({**VALID, "role": "provider"})

    assert result == {"role": "provider"}
    batch = db.batch.return_value
    assert batch.set.call_count == 2
    provider_data = batch.set.call_args_list[1].args[1]
    assert provider_data["verificationStatus"] == "pending"
    assert provider_data["providerId"] == "uid123"
    auth.set_custom_user_claims.assert_called_once_with(
        "uid123", {"role": "provider"}
    )


def test_admin_role_is_rejected_before_anything_is_created(fb):
    auth, _, _ = fb
    with pytest.raises(https_fn.HttpsError) as exc:
        main.register_account_logic({**VALID, "role": "admin"})
    assert error_code(exc) == https_fn.FunctionsErrorCode.INVALID_ARGUMENT
    auth.create_user.assert_not_called()


def test_duplicate_email_gives_already_exists(fb):
    auth, _, _ = fb
    auth.create_user.side_effect = EmailAlreadyExistsError(
        "exists", None, None
    )
    with pytest.raises(https_fn.HttpsError) as exc:
        main.register_account_logic(VALID)
    assert error_code(exc) == https_fn.FunctionsErrorCode.ALREADY_EXISTS


def test_firestore_failure_rolls_everything_back(fb):
    auth, _, db = fb
    db.batch.return_value.commit.side_effect = RuntimeError("boom")

    with pytest.raises(https_fn.HttpsError) as exc:
        main.register_account_logic(VALID)

    assert error_code(exc) == https_fn.FunctionsErrorCode.INTERNAL
    auth.delete_user.assert_called_once_with("uid123")
    auth.set_custom_user_claims.assert_not_called()


def test_claim_failure_rolls_back_too(fb):
    auth, _, _ = fb
    auth.set_custom_user_claims.side_effect = RuntimeError("boom")

    with pytest.raises(https_fn.HttpsError):
        main.register_account_logic(VALID)

    auth.delete_user.assert_called_once_with("uid123")
