"""Tests for provider verification, with Firebase replaced by mocks.

They check the decisions (who may call, what is required, what is written).
They do not replace trying the flow in the emulator.
"""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from firebase_functions import https_fn

import verification as v

UID = "prov1"
CATS = {"plumbing", "electrical"}


def good_provider(**changes):
    data = {
        "description": "Ten years of home plumbing and pipe repair work.",
        "experienceYears": 10,
        "skills": ["Pipe fitting"],
        "serviceAreas": ["Lahore"],
        "categoryIds": ["plumbing"],
        "verificationDocuments": [
            f"verification_documents/{UID}/cnic_front.jpg",
            f"verification_documents/{UID}/cnic_back.jpg",
        ],
        "verificationStatus": "pending",
    }
    data.update(changes)
    return data


def auth(uid=UID, role="provider"):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def code(exc_info):
    return exc_info.value.code


# ------------------------------------------------------------ require_role

def test_require_role_accepts_matching_role():
    assert v.require_role(auth(), "provider") == UID


def test_require_role_rejects_signed_out():
    with pytest.raises(https_fn.HttpsError) as e:
        v.require_role(None, "provider")
    assert code(e) == "unauthenticated"


@pytest.mark.parametrize("role", ["customer", "admin", None])
def test_require_role_rejects_other_roles(role):
    with pytest.raises(https_fn.HttpsError) as e:
        v.require_role(auth(role=role), "provider")
    assert code(e) == "permission-denied"


# ------------------------------------------------- missing_for_submission

def test_complete_profile_has_nothing_missing():
    assert v.missing_for_submission(good_provider(), UID, CATS) == []


@pytest.mark.parametrize(
    "changes",
    [
        {"description": "too short"},
        {"description": "x" * 501},
        {"description": None},
        {"experienceYears": -1},
        {"experienceYears": 61},
        {"experienceYears": True},
        {"experienceYears": "5"},
        {"skills": []},
        {"skills": ["a"]},
        {"skills": ["ok skill"] * 16},
        {"serviceAreas": []},
        {"categoryIds": []},
        {"categoryIds": ["unknown"]},
        {"categoryIds": "plumbing"},
        {"verificationDocuments": []},
        {"verificationDocuments": [f"verification_documents/{UID}/cnic_front.jpg"]},
        {"verificationDocuments": ["verification_documents/other/cnic_front.jpg",
                                   "verification_documents/other/cnic_back.jpg"]},
    ],
)
def test_each_problem_is_reported(changes):
    assert v.missing_for_submission(good_provider(**changes), UID, CATS)


def test_inactive_category_is_not_accepted():
    assert v.missing_for_submission(good_provider(), UID, set())


# --------------------------------------------------------- submit logic

@pytest.fixture
def fb():
    with patch.object(v, "firestore") as firestore:
        firestore.transactional.side_effect = lambda fn: fn
        firestore.SERVER_TIMESTAMP = "TS"
        db = MagicMock()
        db.collection.return_value.where.return_value.stream.return_value = [
            SimpleNamespace(id=c) for c in CATS
        ]
        yield db


def provider_ref(db, data, exists=True):
    ref = db.document.return_value
    ref.get.return_value = SimpleNamespace(exists=exists, to_dict=lambda: data)
    return ref


def test_submit_moves_status_to_submitted(fb):
    ref = provider_ref(fb, good_provider())
    assert v.submit_logic(auth(), fb) == {"status": "submitted"}
    update = fb.transaction.return_value.update.call_args.args
    assert update[0] is ref
    assert update[1]["verificationStatus"] == "submitted"
    assert update[1]["rejectionReason"] is None
    fb.document.assert_called_with(f"providers/{UID}")


def test_submit_works_again_after_rejection(fb):
    provider_ref(fb, good_provider(verificationStatus="rejected"))
    assert v.submit_logic(auth(), fb)["status"] == "submitted"


@pytest.mark.parametrize("status", ["submitted", "approved", "banana", None])
def test_submit_blocked_unless_pending_or_rejected(fb, status):
    provider_ref(fb, good_provider(verificationStatus=status))
    with pytest.raises(https_fn.HttpsError) as e:
        v.submit_logic(auth(), fb)
    assert code(e) == "failed-precondition"
    fb.transaction.return_value.update.assert_not_called()


def test_submit_lists_what_is_missing(fb):
    provider_ref(fb, good_provider(skills=[], verificationDocuments=[]))
    with pytest.raises(https_fn.HttpsError) as e:
        v.submit_logic(auth(), fb)
    assert code(e) == "failed-precondition"
    assert "skill" in e.value.message and "CNIC" in e.value.message
    fb.transaction.return_value.update.assert_not_called()


def test_submit_missing_provider_document(fb):
    provider_ref(fb, {}, exists=False)
    with pytest.raises(https_fn.HttpsError) as e:
        v.submit_logic(auth(), fb)
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["customer", "admin"])
def test_submit_refuses_non_providers(fb, role):
    with pytest.raises(https_fn.HttpsError) as e:
        v.submit_logic(auth(role=role), fb)
    assert code(e) == "permission-denied"


def test_submit_cannot_target_another_provider(fb):
    """The provider id always comes from the token, never from the request."""
    provider_ref(fb, good_provider(verificationDocuments=[
        "verification_documents/me/cnic_front.jpg",
        "verification_documents/me/cnic_back.jpg",
    ]))
    v.submit_logic(auth(uid="me"), fb)
    fb.document.assert_called_with("providers/me")


# ---------------------------------------------------------- review logic

def review(data, who=None):
    return {"providerId": "p1", **data}


def test_parse_review_approve_ignores_reason():
    assert v.parse_review({"providerId": "p1", "decision": "approve",
                           "reason": "whatever"}) == ("p1", "approve", None)


def test_parse_review_reject_trims_reason():
    assert v.parse_review({"providerId": "p1", "decision": "reject",
                           "reason": "  CNIC photo is blurry  "}) == (
        "p1", "reject", "CNIC photo is blurry")


@pytest.mark.parametrize(
    "data",
    [
        None,
        "x",
        {},
        {"providerId": "", "decision": "approve"},
        {"providerId": "a/b", "decision": "approve"},
        {"providerId": 5, "decision": "approve"},
        {"providerId": "p1", "decision": "maybe"},
        {"providerId": "p1", "decision": "reject"},
        {"providerId": "p1", "decision": "reject", "reason": "short"},
        {"providerId": "p1", "decision": "reject", "reason": "x" * 301},
        {"providerId": "p1", "decision": "reject", "reason": 123},
    ],
)
def test_parse_review_rejects_bad_input(data):
    with pytest.raises(https_fn.HttpsError) as e:
        v.parse_review(data)
    assert code(e) == "invalid-argument"


def test_admin_approves_and_logs(fb):
    ref = provider_ref(fb, good_provider(verificationStatus="submitted"))
    result = v.review_logic(auth("root", "admin"),
                            {"providerId": "p1", "decision": "approve"}, fb)
    assert result == {"status": "approved"}

    txn = fb.transaction.return_value
    update = txn.update.call_args.args
    assert update[0] is ref
    assert update[1]["verificationStatus"] == "approved"
    assert update[1]["reviewedBy"] == "root"
    audit = txn.set.call_args.args[1]
    assert audit["action"] == "provider_approve"
    assert audit["adminId"] == "root" and audit["providerId"] == "p1"
    fb.document.assert_called_with("providers/p1")


def test_admin_rejects_with_reason(fb):
    provider_ref(fb, good_provider(verificationStatus="submitted"))
    result = v.review_logic(
        auth("root", "admin"),
        {"providerId": "p1", "decision": "reject", "reason": "CNIC is unreadable"},
        fb,
    )
    assert result == {"status": "rejected"}
    update = fb.transaction.return_value.update.call_args.args[1]
    assert update["rejectionReason"] == "CNIC is unreadable"


@pytest.mark.parametrize("status", ["pending", "approved", "rejected", None])
def test_review_only_for_submitted(fb, status):
    provider_ref(fb, good_provider(verificationStatus=status))
    with pytest.raises(https_fn.HttpsError) as e:
        v.review_logic(auth("root", "admin"),
                       {"providerId": "p1", "decision": "approve"}, fb)
    assert code(e) == "failed-precondition"
    fb.transaction.return_value.update.assert_not_called()
    fb.transaction.return_value.set.assert_not_called()


def test_review_unknown_provider(fb):
    provider_ref(fb, {}, exists=False)
    with pytest.raises(https_fn.HttpsError) as e:
        v.review_logic(auth("root", "admin"),
                       {"providerId": "zz", "decision": "approve"}, fb)
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["provider", "customer", None])
def test_review_refuses_non_admins(fb, role):
    with pytest.raises(https_fn.HttpsError) as e:
        v.review_logic(auth(role=role),
                       {"providerId": "p1", "decision": "approve"}, fb)
    assert code(e) == "permission-denied"
    fb.transaction.return_value.update.assert_not_called()


def test_review_refuses_signed_out(fb):
    with pytest.raises(https_fn.HttpsError) as e:
        v.review_logic(None, {"providerId": "p1", "decision": "approve"}, fb)
    assert code(e) == "unauthenticated"
