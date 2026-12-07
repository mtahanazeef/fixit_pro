"""Tests for notifications and push, with Firebase and FCM replaced by mocks."""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from firebase_admin import messaging
from firebase_functions import https_fn

import notifications as n

BID = "booking_abcdefgh12345"
BASE = {"customerId": "cust1", "providerId": "prov1", "customerName": "Ali Khan",
        "providerName": "Sara Ahmed", "categoryName": "Plumbing"}


def booking(status, **extra):
    return {**BASE, "status": status, **extra}


def note(before, after):
    return n.booking_notification(BID, before, after)


# ------------------------------------------------------ booking changes

def test_new_request_tells_the_provider():
    result = note(None, booking("requested"))
    assert result["recipientId"] == "prov1"
    assert result["title"] == "New booking request"
    assert "Ali Khan" in result["body"] and "Plumbing" in result["body"]
    assert result["bookingId"] == BID and result["type"] == "booking"


@pytest.mark.parametrize("before,after,recipient,title", [
    ("requested", "accepted", "cust1", "Request accepted"),
    ("quotation_sent", "accepted", "prov1", "Quotation rejected"),
    ("accepted", "quotation_sent", "cust1", "New quotation"),
    ("quotation_sent", "confirmed", "prov1", "Quotation accepted"),
    ("confirmed", "in_progress", "cust1", "Job started"),
    ("in_progress", "completed", "cust1", "Job completed"),
    ("requested", "rejected", "cust1", "Request declined"),
    ("requested", "cancelled", "prov1", "Booking cancelled"),
    ("quotation_sent", "cancelled", "prov1", "Booking cancelled"),
])
def test_each_status_change_goes_to_the_right_person(before, after, recipient, title):
    result = note(booking(before), booking(after))
    assert result["recipientId"] == recipient
    assert result["title"] == title


def test_quotation_message_includes_the_price():
    result = note(booking("accepted"), booking("quotation_sent", quotedPrice=2500))
    assert "Rs 2,500" in result["body"]


def test_no_notification_when_the_status_did_not_change():
    assert note(booking("accepted"), booking("accepted", quotedPrice=5)) is None


def test_no_notification_when_the_booking_is_deleted():
    assert note(booking("accepted"), None) is None


def test_missing_names_do_not_break_the_text():
    result = note(None, {"customerId": "c", "providerId": "p", "status": "requested"})
    assert result["recipientId"] == "p"
    assert "A customer" in result["body"]


# ----------------------------------------------------------- chat messages

CHAT = {"customerId": "cust1", "providerId": "prov1"}


def test_message_goes_to_the_other_person():
    result = n.message_notification(BID, CHAT, {"senderId": "cust1", "text": "Hi"})
    assert result["recipientId"] == "prov1" and result["type"] == "chat"
    result = n.message_notification(BID, CHAT, {"senderId": "prov1", "text": "Hello"})
    assert result["recipientId"] == "cust1"
    assert result["title"] == "New message" and result["body"] == "Hello"


def test_long_messages_are_shortened():
    result = n.message_notification(BID, CHAT, {"senderId": "cust1", "text": "z" * 500})
    assert len(result["body"]) == 120 and result["body"].endswith("…")


def test_unknown_sender_or_chat_gives_nothing():
    assert n.message_notification(BID, CHAT, {"senderId": "x", "text": "hi"}) is None
    assert n.message_notification(BID, {}, {"senderId": "x", "text": "hi"}) is None


# ------------------------------------------------------------ store + push

def push_db(tokens):
    db = MagicMock()
    docs = [SimpleNamespace(id=f"t{i}", to_dict=(lambda t=t: {"token": t}),
                            reference=MagicMock()) for i, t in enumerate(tokens)]
    (db.collection.return_value.document.return_value.collection.return_value
     .stream.return_value) = docs
    return db, docs


def test_store_writes_an_unread_notification():
    db = MagicMock()
    ref = (db.collection.return_value.document.return_value.collection.return_value
           .document.return_value)
    ref.id = "n1"
    with patch.object(n.firestore, "SERVER_TIMESTAMP", "TS"):
        result = n.store_notification(db, note(None, booking("requested")))
    assert result == "n1"
    saved = ref.set.call_args.args[0]
    assert saved["isRead"] is False and saved["createdAt"] == "TS"
    assert saved["title"] == "New booking request"
    assert "recipientId" not in saved
    db.collection.assert_called_with("notifications")
    db.collection.return_value.document.assert_called_with("prov1")


def test_push_goes_to_every_device():
    db, _ = push_db(["tok-aaaaaaaaaaaaaaaaaaaa", "tok-bbbbbbbbbbbbbbbbbbbb"])
    result = SimpleNamespace(success_count=2, responses=[
        SimpleNamespace(success=True, exception=None)] * 2)
    with patch.object(n.messaging, "send_each_for_multicast",
                      return_value=result) as send:
        assert n.send_push(db, note(None, booking("requested"))) == 2
    message = send.call_args.args[0]
    assert message.tokens == ["tok-aaaaaaaaaaaaaaaaaaaa", "tok-bbbbbbbbbbbbbbbbbbbb"]
    assert message.notification.title == "New booking request"
    assert message.data == {"type": "booking", "bookingId": BID}


def test_no_devices_means_no_push():
    db, _ = push_db([])
    with patch.object(n.messaging, "send_each_for_multicast") as send:
        assert n.send_push(db, note(None, booking("requested"))) == 0
    send.assert_not_called()


def test_dead_tokens_are_removed():
    db, docs = push_db(["tok-aaaaaaaaaaaaaaaaaaaa", "tok-bbbbbbbbbbbbbbbbbbbb"])
    dead = messaging.UnregisteredError("gone")
    result = SimpleNamespace(success_count=1, responses=[
        SimpleNamespace(success=True, exception=None),
        SimpleNamespace(success=False, exception=dead)])
    with patch.object(n.messaging, "send_each_for_multicast", return_value=result):
        n.send_push(db, note(None, booking("requested")))
    docs[0].reference.delete.assert_not_called()
    docs[1].reference.delete.assert_called_once()


def test_a_push_failure_never_raises():
    db, _ = push_db(["tok-aaaaaaaaaaaaaaaaaaaa"])
    with patch.object(n.messaging, "send_each_for_multicast",
                      side_effect=RuntimeError("fcm down")):
        assert n.send_push(db, note(None, booking("requested"))) == 0


def test_deliver_stores_then_pushes_and_skips_empty():
    db = MagicMock()
    with patch.object(n, "store_notification", return_value="n1") as store, \
         patch.object(n, "send_push") as push:
        assert n.deliver(db, note(None, booking("requested"))) == "n1"
        store.assert_called_once()
        push.assert_called_once()
        assert n.deliver(db, None) is None
        assert n.deliver(db, {"recipientId": None}) is None
        assert store.call_count == 1


# ---------------------------------------------------------- device tokens

TOKEN = "t" * 40
USER = SimpleNamespace(uid="u1", token={"role": "customer"})


def token_db(existing=0, owner=None):
    """`owner` is the uid that registered this token before, if any."""
    db = MagicMock()
    docs = [SimpleNamespace(id=f"old{i}", to_dict=(lambda i=i: {"updatedAt": i}),
                            reference=MagicMock()) for i in range(existing)]
    tokens = MagicMock()
    tokens.stream.return_value = docs
    user_doc = MagicMock()
    user_doc.collection.return_value = tokens
    owner_ref = MagicMock()
    owner_ref.get.return_value = SimpleNamespace(
        exists=owner is not None, to_dict=lambda: {"uid": owner})
    db.owner_ref = owner_ref
    db.user_doc = user_doc

    def collection(name):
        col = MagicMock()
        col.document.side_effect = (
            lambda _id: owner_ref if name == "device_owners" else user_doc)
        return col

    db.collection.side_effect = collection
    return db, tokens, docs


def test_register_stores_the_token_under_a_hash():
    db, tokens, _ = token_db()
    with patch.object(n.firestore, "SERVER_TIMESTAMP", "TS"):
        n.register_token_logic(USER, {"token": TOKEN, "platform": "android"}, db)
    tokens.document.assert_called_with(n.token_id(TOKEN))
    saved = tokens.document.return_value.set.call_args.args[0]
    assert saved == {"token": TOKEN, "platform": "android", "updatedAt": "TS"}
    assert len(n.token_id(TOKEN)) == 40 and TOKEN not in n.token_id(TOKEN)


def test_register_keeps_at_most_ten_devices():
    db, tokens, docs = token_db(existing=10)
    n.register_token_logic(USER, {"token": TOKEN, "platform": "ios"}, db)
    deleted = [d for d in docs if d.reference.delete.called]
    assert len(deleted) == 1 and deleted[0].id == "old0"  # the oldest


def test_register_the_same_token_again_deletes_nothing():
    db, tokens, docs = token_db(existing=3)
    n.register_token_logic(USER, {"token": TOKEN, "platform": "web"}, db)
    assert not any(d.reference.delete.called for d in docs)


@pytest.mark.parametrize("data", [None, {}, {"token": "short", "platform": "android"},
                                  {"token": TOKEN}, {"token": TOKEN, "platform": "tv"},
                                  {"token": 5, "platform": "android"},
                                  {"token": "t" * 5000, "platform": "android"}])
def test_register_rejects_bad_input(data):
    db, _, _ = token_db()
    with pytest.raises(https_fn.HttpsError) as e:
        n.register_token_logic(USER, data, db)
    assert e.value.code == "invalid-argument"


def test_tokens_need_a_signed_in_user():
    db, _, _ = token_db()
    with pytest.raises(https_fn.HttpsError) as e:
        n.register_token_logic(None, {"token": TOKEN, "platform": "web"}, db)
    assert e.value.code == "unauthenticated"
    with pytest.raises(https_fn.HttpsError):
        n.unregister_token_logic(None, {"token": TOKEN}, db)


def test_register_records_the_owner_of_the_phone():
    db, _, _ = token_db()
    n.register_token_logic(USER, {"token": TOKEN, "platform": "android"}, db)
    assert db.owner_ref.set.call_args.args[0]["uid"] == "u1"
    db.owner_ref.delete.assert_not_called()


def test_a_phone_moves_to_the_new_account():
    """Ali logged out, Bilal logs in on the same phone: Ali stops getting pushes."""
    db, tokens, _ = token_db(owner="ali")
    n.register_token_logic(USER, {"token": TOKEN, "platform": "android"}, db)
    names = [c.args[0] for c in db.collection.call_args_list]
    assert "device_tokens" in names
    # the old owner's copy of the token was deleted
    db.user_doc.collection.return_value.document.assert_any_call(n.token_id(TOKEN))
    db.user_doc.collection.return_value.document.return_value.delete.assert_called()
    assert db.owner_ref.set.call_args.args[0]["uid"] == "u1"


def test_the_same_owner_registering_again_deletes_nothing():
    db, tokens, _ = token_db(owner="u1")
    n.register_token_logic(USER, {"token": TOKEN, "platform": "android"}, db)
    tokens.document.return_value.delete.assert_not_called()


def test_unregister_deletes_only_the_callers_token():
    db, tokens, _ = token_db(owner="u1")
    n.unregister_token_logic(USER, {"token": TOKEN}, db)
    tokens.document.assert_called_with(n.token_id(TOKEN))
    tokens.document.return_value.delete.assert_called_once()
    db.owner_ref.delete.assert_called_once()


def test_unregister_does_not_touch_a_phone_owned_by_someone_else():
    db, tokens, _ = token_db(owner="someone-else")
    n.unregister_token_logic(USER, {"token": TOKEN}, db)
    db.owner_ref.delete.assert_not_called()
