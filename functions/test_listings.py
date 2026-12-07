"""Tests for public provider listings, with Firestore replaced by mocks."""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest

import listings

PROVIDER = {
    "verificationStatus": "approved",
    "description": "Ten years of plumbing work.",
    "experienceYears": 10,
    "skills": ["Pipe fitting", 5, None],
    "serviceAreas": ["Lahore"],
    "categoryIds": ["plumbing"],
    "averageRating": 4.5,
    "completedJobs": 12,
    # Private fields that must never reach the listing:
    "verificationDocuments": ["verification_documents/p1/cnic_front.jpg"],
    "rejectionReason": "secret",
    "reviewedBy": "admin1",
}
USER = {
    "fullName": "Sara Ahmed",
    "email": "sara@example.com",
    "phone": "03001234567",
    "profileImage": "https://example.com/a.jpg",
    "isActive": True,
}


@pytest.fixture(autouse=True)
def fake_firestore():
    with patch.object(listings, "firestore") as fs:
        fs.SERVER_TIMESTAMP = "TS"
        yield fs


def test_approved_provider_gets_a_listing():
    result = listings.build_listing({**PROVIDER, "providerId": "p1"}, USER)
    assert result["providerId"] == "p1"
    assert result["fullName"] == "Sara Ahmed"
    assert result["profileImage"] == "https://example.com/a.jpg"
    assert result["skills"] == ["Pipe fitting"]  # non-strings dropped
    assert result["averageRating"] == 4.5
    assert result["completedJobs"] == 12


def test_listing_never_contains_private_fields():
    result = listings.build_listing({**PROVIDER, "providerId": "p1"}, USER)
    text = repr(result)
    for secret in ("email", "phone", "03001234567", "sara@example.com",
                   "verificationDocuments", "cnic_front", "rejectionReason",
                   "secret", "reviewedBy", "admin1", "verificationStatus"):
        assert secret not in text


@pytest.mark.parametrize("status", ["pending", "submitted", "rejected", None, "banana"])
def test_unapproved_providers_have_no_listing(status):
    assert listings.build_listing({**PROVIDER, "verificationStatus": status}, USER) is None


def test_disabled_account_has_no_listing():
    assert listings.build_listing(PROVIDER, {**USER, "isActive": False}) is None


def test_missing_documents_have_no_listing():
    assert listings.build_listing(None, USER) is None
    assert listings.build_listing(PROVIDER, None) is None


def test_bad_types_do_not_crash():
    result = listings.build_listing(
        {"verificationStatus": "approved", "experienceYears": "ten",
         "averageRating": True, "skills": "plumbing", "description": 5},
        {"fullName": 7, "profileImage": ""},
    )
    assert result["experienceYears"] == 0
    assert result["averageRating"] == 0.0
    assert result["skills"] == []
    assert result["description"] == ""
    assert result["fullName"] == ""
    assert result["profileImage"] is None


def make_db(provider, user):
    db = MagicMock()
    refs = {}

    def document(path):
        if path in refs:
            return refs[path]
        ref = MagicMock()
        data = {"providers/p1": provider, "users/p1": user}.get(path)
        ref.get.return_value = SimpleNamespace(
            exists=data is not None, to_dict=lambda d=data: d)
        refs[path] = ref
        return ref

    db.document.side_effect = document
    return db, refs


def test_sync_publishes_for_approved_provider():
    db, refs = make_db(PROVIDER, USER)
    assert listings.sync_listing(db, "p1") == "published"
    data = refs["provider_listings/p1"].set.call_args.args[0]
    assert data["providerId"] == "p1"  # taken from the document id
    refs["provider_listings/p1"].delete.assert_not_called()


def test_sync_removes_when_not_approved():
    db, refs = make_db({**PROVIDER, "verificationStatus": "rejected"}, USER)
    assert listings.sync_listing(db, "p1") == "removed"
    refs["provider_listings/p1"].delete.assert_called_once()
    refs["provider_listings/p1"].set.assert_not_called()


def test_sync_removes_when_provider_deleted():
    db, refs = make_db(None, USER)
    assert listings.sync_listing(db, "p1") == "removed"


def test_sync_for_a_customer_is_harmless():
    db, refs = make_db(None, {**USER})
    assert listings.sync_listing(db, "p1") == "removed"


def test_rebuild_all_counts_results():
    db = MagicMock()
    db.collection.return_value.stream.return_value = [
        SimpleNamespace(id="a"), SimpleNamespace(id="b")]
    with patch.object(listings, "sync_listing", side_effect=["published", "removed"]):
        assert listings.rebuild_all(db) == {"published": 1, "removed": 1}


def test_listing_shows_availability():
    assert listings.build_listing(PROVIDER, USER)["isAvailable"] is True
    assert listings.build_listing({**PROVIDER, "isAvailable": True}, USER)["isAvailable"] is True
    assert listings.build_listing({**PROVIDER, "isAvailable": False}, USER)["isAvailable"] is False
    # Anything that is not exactly False counts as available.
    assert listings.build_listing({**PROVIDER, "isAvailable": "no"}, USER)["isAvailable"] is True
