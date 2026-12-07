"""Tests for bookings with Firebase replaced by mocks."""

from datetime import datetime, timezone
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from firebase_functions import https_fn
from google.api_core.exceptions import AlreadyExists

import bookings as b

# 10:00 in Pakistan (05:00 UTC) on Wed 2026-12-02
NOW = datetime(2026, 12, 2, 5, 0, tzinfo=timezone.utc)
BID = "booking_abcdefgh12345"

VALID = {
    "bookingId": BID,
    "providerId": "prov1",
    "categoryId": "plumbing",
    "description": "The kitchen sink is leaking badly.",
    "address": "House 5, Street 3, Johar Town, Lahore",
    "preferredDate": "2026-12-03",
    "preferredTime": "11:00",
    "imageCount": 2,
}


def auth(uid="cust1", role="customer"):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def code(e):
    return e.value.code


# ------------------------------------------------------------- parse_create

def test_valid_request_is_accepted():
    clean = b.parse_create(VALID, NOW)
    assert clean["bookingId"] == BID and clean["imageCount"] == 2


def test_text_is_trimmed():
    clean = b.parse_create({**VALID, "address": "  House 5, Lahore  "}, NOW)
    assert clean["address"] == "House 5, Lahore"


@pytest.mark.parametrize("changes", [
    {"bookingId": "short"},
    {"bookingId": "has spaces in it!!!"},
    {"bookingId": None},
    {"providerId": ""},
    {"providerId": "a/b"},
    {"categoryId": 5},
    {"description": "short"},
    {"description": "x" * 1001},
    {"description": None},
    {"address": "abc"},
    {"address": "x" * 201},
    {"imageCount": 5},
    {"imageCount": -1},
    {"imageCount": True},
    {"imageCount": "2"},
    {"preferredDate": "03/12/2026"},
    {"preferredDate": "2026-13-45"},
    {"preferredDate": "2026-12-01"},   # past
    {"preferredDate": "2027-06-01"},   # too far ahead
    {"preferredTime": "9am"},
    {"preferredTime": "25:00"},
    {"preferredTime": "07:59"},
    {"preferredTime": "20:01"},
])
def test_bad_fields_are_refused(changes):
    with pytest.raises(https_fn.HttpsError) as e:
        b.parse_create({**VALID, **changes}, NOW)
    assert code(e) == "invalid-argument"


def test_not_a_dict_is_refused():
    with pytest.raises(https_fn.HttpsError):
        b.parse_create("x", NOW)


def test_today_needs_a_time_in_the_future():
    today = {**VALID, "preferredDate": "2026-12-02"}
    assert b.parse_create({**today, "preferredTime": "10:30"}, NOW)
    for t in ("10:00", "09:00"):
        with pytest.raises(https_fn.HttpsError):
            b.parse_create({**today, "preferredTime": t}, NOW)


def test_today_is_pakistan_time_not_utc():
    # 20:30 UTC on Dec 2 is already Dec 3, 01:30 in Pakistan.
    late = datetime(2026, 12, 2, 20, 30, tzinfo=timezone.utc)
    with pytest.raises(https_fn.HttpsError):
        b.parse_create({**VALID, "preferredDate": "2026-12-02"}, late)


def test_image_paths_belong_to_the_customer():
    assert b.image_paths("cust1", BID, 2) == [
        f"booking_images/cust1/{BID}/1.jpg",
        f"booking_images/cust1/{BID}/2.jpg",
    ]
    assert b.image_paths("cust1", BID, 0) == []


# ----------------------------------------------------------- create_logic

def doc(data):
    return SimpleNamespace(exists=data is not None, to_dict=lambda: data)


@pytest.fixture
def db():
    d = MagicMock()
    data = {
        "provider_listings/prov1": {"fullName": "Sara Ahmed", "categoryIds": ["plumbing"]},
        "categories/plumbing": {"name": "Plumbing", "isActive": True},
        "users/cust1": {"fullName": "Ali Khan"},
    }
    d.document.side_effect = lambda path: MagicMock(
        get=MagicMock(return_value=doc(data.get(path))),
        collection=MagicMock(return_value=MagicMock(document=MagicMock(return_value=MagicMock()))),
    )
    d.data = data
    (d.collection.return_value.where.return_value.where.return_value
     .limit.return_value.stream.return_value) = []
    return d


def open_requests(db, n):
    (db.collection.return_value.where.return_value.where.return_value
     .limit.return_value.stream.return_value) = [object()] * n


def test_create_writes_booking_and_history(db):
    result = b.create_logic(auth(), VALID, db, NOW)
    assert result == {"bookingId": BID, "status": "requested"}

    batch = db.batch.return_value
    booking = batch.create.call_args.args[1]
    assert booking["customerId"] == "cust1"          # from the token
    assert booking["status"] == "requested"
    assert booking["customerName"] == "Ali Khan"
    assert booking["providerName"] == "Sara Ahmed"
    assert booking["categoryName"] == "Plumbing"
    assert booking["imageUrls"] == [f"booking_images/cust1/{BID}/1.jpg",
                                    f"booking_images/cust1/{BID}/2.jpg"]
    assert booking["quotationId"] is None
    event = batch.set.call_args.args[1]
    assert event["status"] == "requested" and event["actorId"] == "cust1"
    batch.commit.assert_called_once()


def test_client_cannot_choose_the_status_or_owner(db):
    b.create_logic(auth(), {**VALID, "status": "confirmed",
                            "customerId": "someone-else"}, db, NOW)
    booking = db.batch.return_value.create.call_args.args[1]
    assert booking["status"] == "requested"
    assert booking["customerId"] == "cust1"


@pytest.mark.parametrize("role", ["provider", "admin", None])
def test_only_customers_can_book(db, role):
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(auth(role=role), VALID, db, NOW)
    assert code(e) == "permission-denied"
    db.batch.return_value.commit.assert_not_called()


def test_signed_out_is_refused(db):
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(None, VALID, db, NOW)
    assert code(e) == "unauthenticated"


def test_unlisted_provider_is_refused(db):
    del db.data["provider_listings/prov1"]
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(auth(), VALID, db, NOW)
    assert code(e) == "failed-precondition"


def test_provider_must_offer_the_category(db):
    db.data["provider_listings/prov1"]["categoryIds"] = ["electrical"]
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(auth(), VALID, db, NOW)
    assert code(e) == "invalid-argument"


def test_inactive_or_missing_category_is_refused(db):
    db.data["categories/plumbing"]["isActive"] = False
    with pytest.raises(https_fn.HttpsError):
        b.create_logic(auth(), VALID, db, NOW)
    del db.data["categories/plumbing"]
    with pytest.raises(https_fn.HttpsError):
        b.create_logic(auth(), VALID, db, NOW)


def test_too_many_open_requests(db):
    open_requests(db, 10)
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(auth(), VALID, db, NOW)
    assert code(e) == "resource-exhausted"


def test_duplicate_booking_id_is_reported(db):
    db.batch.return_value.commit.side_effect = AlreadyExists("exists")
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(auth(), VALID, db, NOW)
    assert code(e) == "already-exists"


# ------------------------------------------------- cancel and respond

@pytest.fixture
def txdb():
    with patch.object(b, "firestore") as fs:
        fs.transactional.side_effect = lambda fn: fn
        fs.SERVER_TIMESTAMP = "TS"
        d = MagicMock()
        yield d


def booking_ref(d, data):
    ref = d.document.return_value
    ref.get.return_value = doc(data)
    return ref


def booking(**changes):
    return {"customerId": "cust1", "providerId": "prov1", "status": "requested", **changes}


def test_customer_cancels_own_requested_booking(txdb):
    booking_ref(txdb, booking())
    result = b.cancel_logic(auth(), {"bookingId": BID, "reason": "Fixed it myself"}, txdb)
    assert result == {"bookingId": BID, "status": "cancelled"}
    txn = txdb.transaction.return_value
    assert txn.update.call_args.args[1]["status"] == "cancelled"
    assert txn.update.call_args.args[1]["statusNote"] == "Fixed it myself"
    assert txn.set.call_args.args[1]["actorId"] == "cust1"


@pytest.mark.parametrize("status", ["confirmed", "in_progress", "completed",
                                    "rejected", "cancelled"])
def test_customer_cannot_cancel_after_the_work_started_or_ended(txdb, status):
    booking_ref(txdb, booking(status=status))
    with pytest.raises(https_fn.HttpsError) as e:
        b.cancel_logic(auth(), {"bookingId": BID}, txdb)
    assert code(e) == "failed-precondition"
    txdb.transaction.return_value.update.assert_not_called()


@pytest.mark.parametrize("status", ["accepted", "quotation_sent"])
def test_customer_can_cancel_before_confirmation(txdb, status):
    booking_ref(txdb, booking(status=status))
    assert b.cancel_logic(auth(), {"bookingId": BID}, txdb)["status"] == "cancelled"


def test_customer_cannot_cancel_someone_elses_booking(txdb):
    booking_ref(txdb, booking(customerId="other"))
    with pytest.raises(https_fn.HttpsError) as e:
        b.cancel_logic(auth(), {"bookingId": BID}, txdb)
    assert code(e) == "not-found"  # does not reveal that it exists
    txdb.transaction.return_value.update.assert_not_called()


def test_cancel_unknown_booking(txdb):
    booking_ref(txdb, None)
    with pytest.raises(https_fn.HttpsError) as e:
        b.cancel_logic(auth(), {"bookingId": BID}, txdb)
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["provider", "admin", None])
def test_only_customers_cancel(txdb, role):
    with pytest.raises(https_fn.HttpsError) as e:
        b.cancel_logic(auth(role=role), {"bookingId": BID}, txdb)
    assert code(e) == "permission-denied"


def test_cancel_validates_input(txdb):
    for data in ({}, {"bookingId": "bad"}, {"bookingId": BID, "reason": 5},
                 {"bookingId": BID, "reason": "x"}):
        with pytest.raises(https_fn.HttpsError) as e:
            b.cancel_logic(auth(), data, txdb)
        assert code(e) == "invalid-argument"


def test_provider_accepts(txdb):
    booking_ref(txdb, booking())
    result = b.respond_logic(auth("prov1", "provider"),
                             {"bookingId": BID, "decision": "accept"}, txdb)
    assert result["status"] == "accepted"


def test_provider_rejects_with_a_reason(txdb):
    booking_ref(txdb, booking())
    result = b.respond_logic(
        auth("prov1", "provider"),
        {"bookingId": BID, "decision": "reject", "reason": "Fully booked this week"},
        txdb)
    assert result["status"] == "rejected"
    assert txdb.transaction.return_value.update.call_args.args[1]["statusNote"] \
        == "Fully booked this week"


def test_rejecting_needs_a_reason(txdb):
    for data in ({"bookingId": BID, "decision": "reject"},
                 {"bookingId": BID, "decision": "reject", "reason": "no"}):
        with pytest.raises(https_fn.HttpsError) as e:
            b.respond_logic(auth("prov1", "provider"), data, txdb)
        assert code(e) == "invalid-argument"


def test_bad_decision_is_refused(txdb):
    with pytest.raises(https_fn.HttpsError) as e:
        b.respond_logic(auth("prov1", "provider"),
                        {"bookingId": BID, "decision": "maybe"}, txdb)
    assert code(e) == "invalid-argument"


@pytest.mark.parametrize("status", ["accepted", "confirmed", "completed", "cancelled"])
def test_provider_can_only_answer_requested_bookings(txdb, status):
    booking_ref(txdb, booking(status=status))
    with pytest.raises(https_fn.HttpsError) as e:
        b.respond_logic(auth("prov1", "provider"),
                        {"bookingId": BID, "decision": "accept"}, txdb)
    assert code(e) == "failed-precondition"


def test_provider_cannot_answer_another_providers_booking(txdb):
    booking_ref(txdb, booking(providerId="other"))
    with pytest.raises(https_fn.HttpsError) as e:
        b.respond_logic(auth("prov1", "provider"),
                        {"bookingId": BID, "decision": "accept"}, txdb)
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["customer", "admin", None])
def test_only_providers_respond(txdb, role):
    with pytest.raises(https_fn.HttpsError) as e:
        b.respond_logic(auth(role=role), {"bookingId": BID, "decision": "accept"}, txdb)
    assert code(e) == "permission-denied"


# ------------------------------------------------------- start / complete

def test_provider_starts_a_confirmed_job(txdb):
    booking_ref(txdb, booking(status="confirmed"))
    result = b.start_job_logic(auth("prov1", "provider"), {"bookingId": BID}, txdb)
    assert result == {"bookingId": BID, "status": "in_progress"}
    txn = txdb.transaction.return_value
    update = txn.update.call_args.args[1]
    assert update["status"] == "in_progress"
    assert update["startedAt"] == "TS"
    assert "completedAt" not in update
    event = txn.set.call_args.args[1]
    assert event["status"] == "in_progress" and event["actorId"] == "prov1"


def test_provider_completes_an_in_progress_job_with_a_note(txdb):
    booking_ref(txdb, booking(status="in_progress"))
    result = b.complete_job_logic(
        auth("prov1", "provider"),
        {"bookingId": BID, "reason": "  Replaced the tap  "}, txdb)
    assert result["status"] == "completed"
    update = txdb.transaction.return_value.update.call_args_list[0].args[1]
    assert update["completedAt"] == "TS"
    assert update["statusNote"] == "Replaced the tap"


@pytest.mark.parametrize("status", ["requested", "accepted", "quotation_sent",
                                    "in_progress", "completed", "rejected",
                                    "cancelled"])
def test_cannot_start_unless_confirmed(txdb, status):
    booking_ref(txdb, booking(status=status))
    with pytest.raises(https_fn.HttpsError) as e:
        b.start_job_logic(auth("prov1", "provider"), {"bookingId": BID}, txdb)
    assert code(e) == "failed-precondition"
    txdb.transaction.return_value.update.assert_not_called()


@pytest.mark.parametrize("status", ["requested", "accepted", "quotation_sent",
                                    "confirmed", "completed", "rejected",
                                    "cancelled"])
def test_cannot_complete_unless_in_progress(txdb, status):
    booking_ref(txdb, booking(status=status))
    with pytest.raises(https_fn.HttpsError) as e:
        b.complete_job_logic(auth("prov1", "provider"), {"bookingId": BID}, txdb)
    assert code(e) == "failed-precondition"
    txdb.transaction.return_value.update.assert_not_called()


@pytest.mark.parametrize("logic", ["start_job_logic", "complete_job_logic"])
def test_another_provider_cannot_progress_the_job(txdb, logic):
    booking_ref(txdb, booking(status="confirmed"))
    with pytest.raises(https_fn.HttpsError) as e:
        getattr(b, logic)(auth("other", "provider"), {"bookingId": BID}, txdb)
    assert code(e) == "not-found"


@pytest.mark.parametrize("logic", ["start_job_logic", "complete_job_logic"])
@pytest.mark.parametrize("role", ["customer", "admin", None])
def test_only_providers_progress_jobs(txdb, logic, role):
    booking_ref(txdb, booking(status="confirmed"))
    with pytest.raises(https_fn.HttpsError):
        getattr(b, logic)(auth("prov1", role), {"bookingId": BID}, txdb)
    txdb.transaction.return_value.update.assert_not_called()


@pytest.mark.parametrize("logic", ["start_job_logic", "complete_job_logic"])
def test_progress_validates_input(txdb, logic):
    for data in ({}, {"bookingId": "bad"}, {"bookingId": BID, "reason": "x"},
                 {"bookingId": BID, "reason": "y" * 301}, None):
        with pytest.raises(https_fn.HttpsError) as e:
            getattr(b, logic)(auth("prov1", "provider"), data, txdb)
        assert code(e) == "invalid-argument"


# ------------------------------------------------- Phase 10: totals, pause

def test_completing_adds_to_the_providers_totals(txdb):
    booking_ref(txdb, booking(status="in_progress", quotedPrice=2500))
    with patch.object(b.firestore, "Increment", side_effect=lambda n: ("inc", n)):
        b.complete_job_logic(auth("prov1", "provider"), {"bookingId": BID}, txdb)
    txn = txdb.transaction.return_value
    updates = [c.args for c in txn.update.call_args_list]
    provider_update = [u for u in updates if u[1].get("completedJobs") is not None]
    assert len(provider_update) == 1
    assert provider_update[0][1] == {
        "completedJobs": ("inc", 1),
        "totalEarnings": ("inc", 2500),
    }
    txdb.document.assert_any_call("providers/prov1")


def test_completing_without_a_price_adds_zero(txdb):
    booking_ref(txdb, booking(status="in_progress"))
    with patch.object(b.firestore, "Increment", side_effect=lambda n: ("inc", n)):
        b.complete_job_logic(auth("prov1", "provider"), {"bookingId": BID}, txdb)
    updates = [c.args[1] for c in txdb.transaction.return_value.update.call_args_list]
    assert {"completedJobs": ("inc", 1), "totalEarnings": ("inc", 0)} in updates


def test_other_status_changes_do_not_touch_the_totals(txdb):
    booking_ref(txdb, booking(status="confirmed"))
    b.start_job_logic(auth("prov1", "provider"), {"bookingId": BID}, txdb)
    updates = [c.args[1] for c in txdb.transaction.return_value.update.call_args_list]
    assert all("completedJobs" not in u for u in updates)


def test_a_paused_provider_cannot_be_booked(db):
    db.data["provider_listings/prov1"]["isAvailable"] = False
    with pytest.raises(https_fn.HttpsError) as e:
        b.create_logic(auth(), VALID, db, now_utc=NOW)
    assert code(e) == "failed-precondition"
    assert "not taking new requests" in e.value.message
