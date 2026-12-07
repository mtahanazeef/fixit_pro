"""Tests for rate limits and the App Check switch. No Firebase needed."""

from datetime import datetime, timezone
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest

import ratelimit as r

NOW = datetime(2026, 12, 6, 10, 30, 15, tzinfo=timezone.utc)


class Db:
    def __init__(self, used=0):
        self.ref = MagicMock()
        self.ref.get.return_value = SimpleNamespace(
            exists=used > 0, to_dict=lambda: {"count": used})
        self.tx = MagicMock()
        self.ids = []

    def collection(self, name):
        assert name == "rate_limits"
        col = MagicMock()

        def document(doc_id):
            self.ids.append(doc_id)
            return self.ref

        col.document.side_effect = document
        return col

    def transaction(self):
        return self.tx


@pytest.fixture(autouse=True)
def plain_transactions():
    with patch.object(r.firestore, "transactional", side_effect=lambda fn: fn):
        yield


def test_every_limit_is_sane():
    for action, (limit, seconds) in r.LIMITS.items():
        assert limit >= 1 and seconds >= 60, action


def test_window_start():
    start = r.window_start(NOW, 3600)
    assert start % 3600 == 0
    assert datetime.fromtimestamp(start, timezone.utc) == datetime(2026, 12, 6, 10, 0, tzinfo=timezone.utc)
    assert r.window_start(NOW, 60) == int(NOW.replace(second=0).timestamp())


def test_doc_id_is_per_user_action_and_window():
    assert r.limit_doc_id("u1", "send_message", 120) == "u1_send_message_120"


def test_counts_a_call_under_the_limit():
    db = Db(used=3)
    r.check(db, "u1", "create_booking", NOW)
    saved = db.tx.set.call_args[0][1]
    assert saved["count"] == 4 and saved["uid"] == "u1" and saved["action"] == "create_booking"
    assert saved["expireAt"] > NOW
    assert db.ids == [r.limit_doc_id("u1", "create_booking", r.window_start(NOW, 3600))]


def test_first_call_starts_at_one():
    db = Db(used=0)
    r.check(db, "u1", "send_message", NOW)
    assert db.tx.set.call_args[0][1]["count"] == 1


def test_the_last_allowed_call_passes_and_the_next_is_refused():
    limit = r.LIMITS["send_message"][0]
    r.check(Db(used=limit - 1), "u1", "send_message", NOW)
    db = Db(used=limit)
    with pytest.raises(Exception) as e:
        r.check(db, "u1", "send_message", NOW)
    assert e.value.code == "resource-exhausted"
    assert "too often" in e.value.message
    assert not db.tx.set.called


def test_unknown_actions_are_never_limited():
    db = Db(used=10**6)
    r.check(db, "u1", "no_such_action", NOW)
    assert db.ids == []


def test_signed_out_callers_are_left_to_the_function():
    db = Db(used=10**6)
    r.enforce(None, "create_booking", db)
    assert db.ids == []


def test_enforce_uses_the_callers_uid():
    db = Db()
    r.enforce(SimpleNamespace(uid="u9"), "file_complaint", db)
    assert db.ids[0].startswith("u9_file_complaint_")


@pytest.mark.parametrize("value, expected", [
    ("true", True), ("TRUE", True), (" True ", True),
    ("false", False), ("", False), ("1", False), ("yes", False),
])
def test_app_check_switch(value, expected):
    assert r.app_check_enforced({"ENFORCE_APP_CHECK": value}) is expected


def test_app_check_is_off_by_default():
    assert r.app_check_enforced({}) is False
