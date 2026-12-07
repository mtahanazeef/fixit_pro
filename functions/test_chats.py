"""Tests for the booking chat with Firebase replaced by mocks."""

from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from firebase_functions import https_fn

import chats as c

BID = "booking_abcdefgh12345"
NOW = datetime(2026, 12, 5, 10, 0, tzinfo=timezone.utc)


def auth(uid="cust1", role="customer"):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def doc(data, doc_id="x"):
    return SimpleNamespace(exists=data is not None, to_dict=lambda: data, id=doc_id)


def code(excinfo):
    return excinfo.value.code


@pytest.fixture
def txdb():
    """A db whose transaction runs the function directly."""
    db = MagicMock()
    with patch.object(c.firestore, "transactional", side_effect=lambda fn: fn), \
         patch.object(c.firestore, "Increment", side_effect=lambda n: ("inc", n)):
        yield db


def setup(db, booking_status="confirmed", chat=None):
    booking = {"customerId": "cust1", "providerId": "prov1", "status": booking_status}
    booking_ref = MagicMock(id=BID)
    booking_ref.get.return_value = doc(booking)
    chat_ref = MagicMock()
    chat_ref.get.return_value = doc(chat)
    message_ref = MagicMock(id="msg1")
    chat_ref.collection.return_value.document.return_value = message_ref
    db.collection.side_effect = lambda name: MagicMock(
        document=MagicMock(return_value={"bookings": booking_ref,
                                         "chats": chat_ref}[name]))
    return booking_ref, chat_ref, message_ref


# ------------------------------------------------------------- validation

@pytest.mark.parametrize("data", [
    None, {}, {"bookingId": BID}, {"bookingId": BID, "text": "   "},
    {"bookingId": BID, "text": 5}, {"bookingId": "bad", "text": "hi"},
    {"bookingId": BID, "text": "x" * 1001},
])
def test_parse_send_rejects_bad_input(data):
    with pytest.raises(https_fn.HttpsError) as e:
        c.parse_send(data)
    assert code(e) == "invalid-argument"


def test_parse_send_trims_and_accepts_the_limit():
    assert c.parse_send({"bookingId": BID, "text": "  hello "}) == (BID, "hello")
    assert c.parse_send({"bookingId": BID, "text": "x" * 1000})[1] == "x" * 1000


# ------------------------------------------------------------------ send

def test_customer_sends_a_message(txdb):
    _, chat_ref, message_ref = setup(txdb)
    result = c.send_logic(auth(), {"bookingId": BID, "text": " Hello "}, txdb, NOW)
    assert result == {"messageId": "msg1"}
    txn = txdb.transaction.return_value
    msg = txn.set.call_args_list[0].args[1]
    assert msg["senderId"] == "cust1" and msg["senderRole"] == "customer"
    assert msg["text"] == "Hello"
    chat = txn.set.call_args_list[1].args[1]
    assert chat["lastMessage"] == "Hello"
    assert chat["providerUnread"] == ("inc", 1)
    assert "customerUnread" not in chat
    assert chat["customerId"] == "cust1" and chat["providerId"] == "prov1"
    assert txn.set.call_args_list[1].kwargs == {"merge": True}


def test_provider_sends_and_the_customer_gets_the_unread(txdb):
    setup(txdb)
    c.send_logic(auth("prov1", "provider"), {"bookingId": BID, "text": "On my way"},
                 txdb, NOW)
    chat = txdb.transaction.return_value.set.call_args_list[1].args[1]
    assert chat["customerUnread"] == ("inc", 1)


def test_long_messages_are_previewed_short(txdb):
    setup(txdb)
    c.send_logic(auth(), {"bookingId": BID, "text": "y" * 500}, txdb, NOW)
    chat = txdb.transaction.return_value.set.call_args_list[1].args[1]
    assert len(chat["lastMessage"]) == 100


@pytest.mark.parametrize("status", ["accepted", "quotation_sent", "confirmed",
                                    "in_progress", "completed"])
def test_chat_is_open_in_working_statuses(txdb, status):
    setup(txdb, status)
    assert c.send_logic(auth(), {"bookingId": BID, "text": "hi"}, txdb, NOW)


@pytest.mark.parametrize("status", ["requested", "rejected", "cancelled"])
def test_chat_is_closed_otherwise(txdb, status):
    setup(txdb, status)
    with pytest.raises(https_fn.HttpsError) as e:
        c.send_logic(auth(), {"bookingId": BID, "text": "hi"}, txdb, NOW)
    assert code(e) == "failed-precondition"
    txdb.transaction.return_value.set.assert_not_called()


@pytest.mark.parametrize("who", [auth("other", "customer"), auth("other", "provider"),
                                 auth("admin1", "admin"), auth("cust1", None),
                                 auth("prov1", "customer")])
def test_outsiders_see_not_found(txdb, who):
    setup(txdb)
    with pytest.raises(https_fn.HttpsError) as e:
        c.send_logic(who, {"bookingId": BID, "text": "hi"}, txdb, NOW)
    assert code(e) == "not-found"
    txdb.transaction.return_value.set.assert_not_called()


def test_signed_out_is_refused(txdb):
    setup(txdb)
    with pytest.raises(https_fn.HttpsError) as e:
        c.send_logic(None, {"bookingId": BID, "text": "hi"}, txdb, NOW)
    assert code(e) == "unauthenticated"


def test_missing_booking(txdb):
    booking_ref, _, _ = setup(txdb)
    booking_ref.get.return_value = doc(None)
    with pytest.raises(https_fn.HttpsError) as e:
        c.send_logic(auth(), {"bookingId": BID, "text": "hi"}, txdb, NOW)
    assert code(e) == "not-found"


def test_sending_too_fast_is_refused(txdb):
    setup(txdb, chat={"lastSenderId": "cust1",
                      "lastMessageAt": NOW - timedelta(milliseconds=300)})
    with pytest.raises(https_fn.HttpsError) as e:
        c.send_logic(auth(), {"bookingId": BID, "text": "hi"}, txdb, NOW)
    assert code(e) == "resource-exhausted"


def test_the_other_person_can_reply_immediately(txdb):
    setup(txdb, chat={"lastSenderId": "cust1",
                      "lastMessageAt": NOW - timedelta(milliseconds=100)})
    assert c.send_logic(auth("prov1", "provider"), {"bookingId": BID, "text": "ok"},
                        txdb, NOW)


def test_waiting_a_second_is_fine(txdb):
    setup(txdb, chat={"lastSenderId": "cust1",
                      "lastMessageAt": NOW - timedelta(seconds=2)})
    assert c.send_logic(auth(), {"bookingId": BID, "text": "hi"}, txdb, NOW)


# ------------------------------------------------------------- mark read

def read_db(chat_exists=True):
    db = MagicMock()
    booking_ref = MagicMock()
    booking_ref.get.return_value = doc(
        {"customerId": "cust1", "providerId": "prov1", "status": "confirmed"})
    chat_ref = MagicMock()
    chat_ref.get.return_value = SimpleNamespace(exists=chat_exists)
    db.collection.side_effect = lambda name: MagicMock(
        document=MagicMock(return_value={"bookings": booking_ref,
                                         "chats": chat_ref}[name]))
    return db, chat_ref


def test_mark_read_resets_the_callers_counter():
    db, chat_ref = read_db()
    c.mark_read_logic(auth(), {"bookingId": BID}, db)
    chat_ref.update.assert_called_once_with({"customerUnread": 0})
    db, chat_ref = read_db()
    c.mark_read_logic(auth("prov1", "provider"), {"bookingId": BID}, db)
    chat_ref.update.assert_called_once_with({"providerUnread": 0})


def test_mark_read_without_a_chat_does_nothing():
    db, chat_ref = read_db(chat_exists=False)
    assert c.mark_read_logic(auth(), {"bookingId": BID}, db) == {"bookingId": BID}
    chat_ref.update.assert_not_called()


def test_mark_read_hides_other_peoples_chats():
    db, chat_ref = read_db()
    with pytest.raises(https_fn.HttpsError) as e:
        c.mark_read_logic(auth("other", "customer"), {"bookingId": BID}, db)
    assert code(e) == "not-found"
    chat_ref.update.assert_not_called()


def test_mark_read_validates_input():
    db, _ = read_db()
    for data in (None, {}, {"bookingId": "bad"}):
        with pytest.raises(https_fn.HttpsError) as e:
            c.mark_read_logic(auth(), data, db)
        assert code(e) == "invalid-argument"
