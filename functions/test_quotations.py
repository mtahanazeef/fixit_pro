"""Tests for quotations, with Firebase replaced by mocks."""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from firebase_functions import https_fn

import bookings as b
import quotations as q

BID = "booking_abcdefgh12345"
QID = "quoteAbCdEf1234567890"


def auth(uid, role):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def code(e):
    return e.value.code


def snap(data):
    return SimpleNamespace(exists=data is not None, to_dict=lambda: data)


def booking(**changes):
    return {
        "bookingId": BID, "customerId": "cust1", "providerId": "prov1",
        "providerName": "Sara Ahmed", "status": "accepted", **changes,
    }


def quotation(**changes):
    return {
        "quotationId": QID, "bookingId": BID, "providerId": "prov1",
        "customerId": "cust1", "estimatedPrice": 2500, "status": "sent", **changes,
    }


@pytest.fixture
def world():
    """A fake database: documents by path, one shared transaction."""
    with patch.object(q, "firestore") as fs_q, patch.object(b, "firestore") as fs_b:
        for fs in (fs_q, fs_b):
            fs.transactional.side_effect = lambda fn: fn
            fs.SERVER_TIMESTAMP = "TS"
        data = {}
        refs = {}

        def document(path):
            if path not in refs:
                ref = MagicMock(name=path)
                ref.id = path.split("/")[-1]
                ref.get.side_effect = lambda transaction=None, p=path: snap(data.get(p))
                ref.collection.return_value.document.return_value = MagicMock(name=path + "/event")
                refs[path] = ref
            return refs[path]

        db = MagicMock()
        db.document.side_effect = document
        new_quote = MagicMock(name="new-quotation")
        new_quote.id = "newQuoteId1234567890"
        db.collection.return_value.document.return_value = new_quote
        db.data, db.refs, db.new_quote = data, refs, new_quote
        yield db


# --------------------------------------------------------------- parsing ----

@pytest.mark.parametrize("changes", [
    {"bookingId": "bad"},
    {"estimatedPrice": 99},
    {"estimatedPrice": 1_000_001},
    {"estimatedPrice": 2500.5},
    {"estimatedPrice": "2500"},
    {"estimatedPrice": True},
    {"estimatedPrice": None},
    {"description": "short"},
    {"description": "x" * 501},
    {"description": None},
])
def test_bad_quotations_are_refused(changes):
    data = {"bookingId": BID, "estimatedPrice": 2500,
            "description": "Replace the tap washer and fix the pipe."}
    with pytest.raises(https_fn.HttpsError) as e:
        q.parse_submit({**data, **changes})
    assert code(e) == "invalid-argument"


def test_valid_quotation_is_parsed_and_trimmed():
    result = q.parse_submit({"bookingId": BID, "estimatedPrice": 2500,
                             "description": "  Replace the tap washer.  "})
    assert result == (BID, 2500, "Replace the tap washer.")


def test_limits_are_inclusive():
    for price in (q.MIN_PRICE, q.MAX_PRICE):
        assert q.parse_submit({"bookingId": BID, "estimatedPrice": price,
                               "description": "Ten chars!!"})[1] == price


@pytest.mark.parametrize("data", [
    None, {}, {"quotationId": "", "decision": "accept"},
    {"quotationId": "a/b", "decision": "accept"},
    {"quotationId": QID, "decision": "maybe"},
    {"quotationId": QID},
    {"quotationId": QID, "decision": "reject", "reason": "x"},
    {"quotationId": QID, "decision": "reject", "reason": 5},
])
def test_bad_responses_are_refused(data):
    with pytest.raises(https_fn.HttpsError) as e:
        q.parse_response(data)
    assert code(e) == "invalid-argument"


def test_accept_ignores_a_reason():
    assert q.parse_response({"quotationId": QID, "decision": "accept",
                             "reason": "whatever"}) == (QID, "accept", None)


# ---------------------------------------------------------------- submit ----

GOOD = {"bookingId": BID, "estimatedPrice": 2500,
        "description": "Replace the tap washer and fix the pipe."}


def test_provider_sends_a_quotation(world):
    world.data[f"bookings/{BID}"] = booking()
    result = q.submit_logic(auth("prov1", "provider"), GOOD, world)
    assert result == {"quotationId": "newQuoteId1234567890", "status": "quotation_sent"}

    txn = world.transaction.return_value
    created = txn.set.call_args_list[0].args[1]
    assert created["estimatedPrice"] == 2500
    assert created["status"] == "sent"
    assert created["customerId"] == "cust1"      # taken from the booking
    assert created["providerId"] == "prov1"      # taken from the token
    update = txn.update.call_args.args[1]
    assert update["status"] == "quotation_sent"
    assert update["quotationId"] == "newQuoteId1234567890"
    assert update["quotedPrice"] == 2500
    assert update["quotationCount"] == 1
    assert txn.set.call_args_list[1].args[1]["actorId"] == "prov1"


@pytest.mark.parametrize("status", ["requested", "quotation_sent", "confirmed",
                                    "in_progress", "completed", "rejected", "cancelled"])
def test_quotation_only_for_an_accepted_booking(world, status):
    world.data[f"bookings/{BID}"] = booking(status=status)
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(auth("prov1", "provider"), GOOD, world)
    assert code(e) == "failed-precondition"
    world.transaction.return_value.set.assert_not_called()


def test_no_duplicate_quotation_while_one_is_waiting(world):
    world.data[f"bookings/{BID}"] = booking(status="quotation_sent", quotationId=QID)
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(auth("prov1", "provider"), GOOD, world)
    assert code(e) == "failed-precondition"


def test_at_most_three_quotations(world):
    world.data[f"bookings/{BID}"] = booking(quotationCount=3)
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(auth("prov1", "provider"), GOOD, world)
    assert code(e) == "resource-exhausted"


def test_a_requote_counts(world):
    world.data[f"bookings/{BID}"] = booking(quotationCount=2)
    q.submit_logic(auth("prov1", "provider"), GOOD, world)
    assert world.transaction.return_value.update.call_args.args[1]["quotationCount"] == 3


def test_another_provider_cannot_quote(world):
    world.data[f"bookings/{BID}"] = booking()
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(auth("other", "provider"), GOOD, world)
    assert code(e) == "not-found"


def test_quote_for_unknown_booking(world):
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(auth("prov1", "provider"), GOOD, world)
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["customer", "admin", None])
def test_only_providers_quote(world, role):
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(auth("prov1", role), GOOD, world)
    assert code(e) == "permission-denied"


def test_signed_out_cannot_quote(world):
    with pytest.raises(https_fn.HttpsError) as e:
        q.submit_logic(None, GOOD, world)
    assert code(e) == "unauthenticated"


# --------------------------------------------------------------- respond ----

def setup_quote(world, **booking_changes):
    world.data[f"quotations/{QID}"] = quotation()
    world.data[f"bookings/{BID}"] = booking(
        status="quotation_sent", quotationId=QID, quotedPrice=2500, **booking_changes)


def test_customer_accepts_and_the_booking_is_confirmed(world):
    setup_quote(world)
    result = q.respond_logic(auth("cust1", "customer"),
                             {"quotationId": QID, "decision": "accept"}, world)
    assert result == {"quotationId": QID, "status": "confirmed"}

    updates = world.transaction.return_value.update.call_args_list
    assert updates[0].args[0] is world.refs[f"quotations/{QID}"]
    assert updates[0].args[1]["status"] == "accepted"
    assert updates[1].args[0] is world.refs[f"bookings/{BID}"]
    assert updates[1].args[1]["status"] == "confirmed"
    assert "quotationId" not in updates[1].args[1]   # stays linked
    event = world.transaction.return_value.set.call_args.args[1]
    assert event["status"] == "confirmed" and event["actorId"] == "cust1"
    assert "2,500" in event["note"]


def test_customer_rejects_and_the_booking_goes_back_to_accepted(world):
    setup_quote(world)
    result = q.respond_logic(
        auth("cust1", "customer"),
        {"quotationId": QID, "decision": "reject", "reason": "Too expensive"}, world)
    assert result["status"] == "accepted"

    updates = world.transaction.return_value.update.call_args_list
    assert updates[0].args[1]["status"] == "rejected"
    assert updates[1].args[1]["status"] == "accepted"
    assert updates[1].args[1]["quotationId"] is None
    assert updates[1].args[1]["quotedPrice"] is None
    assert world.transaction.return_value.set.call_args.args[1]["note"] == "Too expensive"


@pytest.mark.parametrize("status", ["accepted", "rejected", "withdrawn"])
def test_an_answered_quotation_cannot_be_answered_again(world, status):
    setup_quote(world)
    world.data[f"quotations/{QID}"] = quotation(status=status)
    with pytest.raises(https_fn.HttpsError) as e:
        q.respond_logic(auth("cust1", "customer"),
                        {"quotationId": QID, "decision": "accept"}, world)
    assert code(e) == "failed-precondition"
    world.transaction.return_value.update.assert_not_called()


def test_an_old_quotation_cannot_be_accepted(world):
    setup_quote(world)
    world.data[f"bookings/{BID}"]["quotationId"] = "someOtherQuotation1234"
    with pytest.raises(https_fn.HttpsError) as e:
        q.respond_logic(auth("cust1", "customer"),
                        {"quotationId": QID, "decision": "accept"}, world)
    assert code(e) == "failed-precondition"


@pytest.mark.parametrize("status", ["accepted", "confirmed", "cancelled"])
def test_booking_must_still_be_waiting_for_the_answer(world, status):
    setup_quote(world)
    world.data[f"bookings/{BID}"]["status"] = status
    with pytest.raises(https_fn.HttpsError) as e:
        q.respond_logic(auth("cust1", "customer"),
                        {"quotationId": QID, "decision": "accept"}, world)
    assert code(e) == "failed-precondition"
    world.transaction.return_value.update.assert_not_called()


def test_another_customer_cannot_answer(world):
    setup_quote(world)
    with pytest.raises(https_fn.HttpsError) as e:
        q.respond_logic(auth("other", "customer"),
                        {"quotationId": QID, "decision": "accept"}, world)
    assert code(e) == "not-found"


def test_unknown_quotation(world):
    with pytest.raises(https_fn.HttpsError) as e:
        q.respond_logic(auth("cust1", "customer"),
                        {"quotationId": QID, "decision": "accept"}, world)
    assert code(e) == "not-found"


@pytest.mark.parametrize("role", ["provider", "admin", None])
def test_only_customers_answer(world, role):
    with pytest.raises(https_fn.HttpsError) as e:
        q.respond_logic(auth("cust1", role),
                        {"quotationId": QID, "decision": "accept"}, world)
    assert code(e) == "permission-denied"


# ---------------------------------- cancelling closes a waiting quotation ----

def test_cancelling_withdraws_the_waiting_quotation(world):
    setup_quote(world)
    result = b.cancel_logic(auth("cust1", "customer"), {"bookingId": BID}, world)
    assert result["status"] == "cancelled"
    updates = world.transaction.return_value.update.call_args_list
    assert updates[1].args[0] is world.refs[f"quotations/{QID}"]
    assert updates[1].args[1]["status"] == "withdrawn"


def test_cancelling_without_a_quotation_touches_no_quotation(world):
    world.data[f"bookings/{BID}"] = booking(status="requested")
    b.cancel_logic(auth("cust1", "customer"), {"bookingId": BID}, world)
    assert world.transaction.return_value.update.call_count == 1
