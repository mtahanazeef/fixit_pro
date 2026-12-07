"""Tests for reviews and complaints with Firebase replaced by mocks."""

from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from google.api_core.exceptions import AlreadyExists

import feedback as f

BID = "booking_1234567890abcd"
CID = f"{BID}_c1"


_DEFAULT = object()


def auth(uid="c1", role="customer"):
    return SimpleNamespace(uid=uid, token={"role": role} if role else {})


def code(e):
    return e.value.code


def snap(data):
    return SimpleNamespace(exists=data is not None, to_dict=lambda: data)


@pytest.fixture(autouse=True)
def patched():
    with patch.object(f.firestore, "transactional", side_effect=lambda fn: fn), \
         patch.object(f.firestore, "SERVER_TIMESTAMP", "TS"), \
         patch.object(f.notifications, "deliver") as deliver:
        f.deliver = deliver
        yield


BOOKING = {"customerId": "c1", "providerId": "p1", "customerName": "Ali Khan",
           "categoryName": "Plumbing", "status": "completed"}
PROVIDER = {"averageRating": 4.0, "reviewCount": 4}


class Db:
    """document(path) returns a per-path mock so each can be inspected."""

    def __init__(self, booking=BOOKING, review=None, provider=PROVIDER,
                 complaint=None):
        self.refs = {}
        self.data = {
            f"bookings/{BID}": booking,
            f"reviews/{BID}": review,
            "providers/p1": provider,
            f"complaints/{CID}": complaint,
        }
        self.audit = MagicMock()
        self.tx = MagicMock()

    def document(self, path):
        if path not in self.refs:
            ref = MagicMock()
            ref.get.return_value = snap(self.data.get(path))
            ref.id = path.split("/")[-1]
            self.refs[path] = ref
        return self.refs[path]

    def collection(self, name):
        col = MagicMock()
        col.document.return_value = self.audit
        return col

    def transaction(self):
        return self.tx


def review(db=None, who=_DEFAULT, **over):
    data = {"bookingId": BID, "rating": 5, "comment": "Great work", **over}
    db = db or Db()
    return f.submit_review_logic(auth() if who is _DEFAULT else who, data, db), db


# ------------------------------------------------------- review parsing ----

@pytest.mark.parametrize("rating", [0, 6, -1, 4.5, "5", None, True])
def test_bad_ratings(rating):
    with pytest.raises(Exception) as e:
        f.parse_review({"bookingId": BID, "rating": rating})
    assert code(e) == "invalid-argument"


def test_bad_review_input():
    for data in [None, [], {"rating": 5}, {"bookingId": "x", "rating": 5},
                 {"bookingId": BID, "rating": 5, "comment": 7},
                 {"bookingId": BID, "rating": 5, "comment": "x" * 501}]:
        with pytest.raises(Exception) as e:
            f.parse_review(data)
        assert code(e) == "invalid-argument"


def test_comment_is_optional_and_trimmed():
    assert f.parse_review({"bookingId": BID, "rating": 3}) == (BID, 3, None)
    assert f.parse_review({"bookingId": BID, "rating": 3, "comment": "  "}) == (BID, 3, None)
    assert f.parse_review({"bookingId": BID, "rating": 3, "comment": " ok "})[2] == "ok"


@pytest.mark.parametrize("avg, count, rating, expected", [
    (0, 0, 5, 5.0), (4.0, 4, 5, 4.2), (4.5, 2, 1, 3.33), (None, None, 4, 4.0),
    (3, -1, 2, 2.0), (5, 1, 4, 4.5),
])
def test_new_average(avg, count, rating, expected):
    assert f.new_average(avg, count, rating) == expected


# ---------------------------------------------------------- submit review ----

def test_customer_reviews_a_completed_job():
    result, db = review()
    assert result == {"bookingId": BID, "rating": 5}
    saved = db.document(f"reviews/{BID}")
    saved_data = db.tx.set.call_args[0][1]
    assert saved_data["rating"] == 5
    assert saved_data["customerName"] == "Ali"           # first name only
    assert saved_data["providerId"] == "p1"
    update = db.tx.update.call_args[0][1]
    assert update["averageRating"] == 4.2 and update["reviewCount"] == 5
    assert saved is db.refs[f"reviews/{BID}"]


def test_provider_is_told():
    review()
    note = f.deliver.call_args[0][1]
    assert note["recipientId"] == "p1" and note["type"] == "review"


def test_a_notification_failure_does_not_undo_the_review():
    f.deliver.side_effect = RuntimeError("push down")
    result, _ = review()
    assert result["rating"] == 5


@pytest.mark.parametrize("who", [None, auth(role="provider"), auth(role="admin"), auth(role=None)])
def test_only_customers_review(who):
    with pytest.raises(Exception) as e:
        f.submit_review_logic(who, {"bookingId": BID, "rating": 5}, Db())
    assert code(e) in ("unauthenticated", "permission-denied")


def test_someone_elses_or_missing_booking_looks_missing():
    for db, who in [(Db(), auth("intruder")), (Db(booking=None), auth())]:
        with pytest.raises(Exception) as e:
            review(db, who)
        assert code(e) == "not-found"
        assert not db.tx.set.called


@pytest.mark.parametrize("status", ["requested", "accepted", "confirmed", "in_progress",
                                    "cancelled", "rejected"])
def test_only_completed_jobs_can_be_reviewed(status):
    db = Db(booking={**BOOKING, "status": status})
    with pytest.raises(Exception) as e:
        review(db)
    assert code(e) == "failed-precondition"
    assert not db.tx.set.called


def test_one_review_per_booking():
    db = Db(review={"rating": 5})
    with pytest.raises(Exception) as e:
        review(db)
    assert code(e) == "already-exists"
    assert not db.tx.set.called and not db.tx.update.called


def test_missing_provider_changes_nothing():
    db = Db(provider=None)
    with pytest.raises(Exception) as e:
        review(db)
    assert code(e) == "not-found"
    assert not db.tx.set.called


def test_first_ever_review_sets_the_average():
    db = Db(provider={})
    review(db, rating=3)
    update = db.tx.update.call_args[0][1]
    assert update["averageRating"] == 3.0 and update["reviewCount"] == 1


def test_stored_comment_may_be_empty():
    _, db = review(comment=None)
    assert db.tx.set.call_args[0][1]["comment"] is None


# ------------------------------------------------------------ complaints ----

def complain(db=None, who=_DEFAULT, **over):
    data = {"bookingId": BID, "reason": "poor_quality",
            "description": "The leak is still there.", **over}
    db = db or Db()
    return f.file_complaint_logic(auth() if who is _DEFAULT else who, data, db), db


@pytest.mark.parametrize("data", [
    None, {"reason": "other", "description": "long enough text"},
    {"bookingId": BID, "reason": "hate", "description": "long enough text"},
    {"bookingId": BID, "reason": "other", "description": "short"},
    {"bookingId": BID, "reason": "other", "description": "x" * 501},
    {"bookingId": BID, "reason": "other"},
])
def test_bad_complaints(data):
    with pytest.raises(Exception) as e:
        f.parse_complaint(data)
    assert code(e) == "invalid-argument"


def test_customer_files_a_complaint():
    result, db = complain()
    assert result == {"complaintId": CID}
    saved = db.document(f"complaints/{CID}").create.call_args[0][0]
    assert saved["reporterId"] == "c1" and saved["reporterRole"] == "customer"
    assert saved["againstId"] == "p1" and saved["status"] == "open"
    assert saved["reason"] == "poor_quality"


def test_provider_files_a_complaint():
    db = Db()
    db.data[f"complaints/{BID}_p1"] = None
    result, db = complain(db, auth("p1", "provider"), reason="no_show")
    saved = db.document(f"complaints/{BID}_p1").create.call_args[0][0]
    assert (saved["reporterRole"], saved["againstId"]) == ("provider", "c1")


def test_strangers_and_admins_cannot_file():
    for who, expected in [(auth("other"), "not-found"), (auth("other", "provider"), "not-found"),
                          (auth(role="admin"), "permission-denied"), (None, "unauthenticated")]:
        with pytest.raises(Exception) as e:
            complain(who=who)
        assert code(e) == expected


def test_a_customer_cannot_file_as_the_provider_of_the_booking():
    with pytest.raises(Exception) as e:
        complain(who=auth("c1", "provider"))
    assert code(e) == "not-found"


@pytest.mark.parametrize("status", ["requested", "rejected"])
def test_no_complaints_before_acceptance(status):
    with pytest.raises(Exception) as e:
        complain(Db(booking={**BOOKING, "status": status}))
    assert code(e) == "failed-precondition"


@pytest.mark.parametrize("status", ["accepted", "quotation_sent", "confirmed",
                                    "in_progress", "completed", "cancelled"])
def test_complaints_allowed_afterwards(status):
    assert complain(Db(booking={**BOOKING, "status": status}))[0]["complaintId"] == CID


def test_second_complaint_for_the_same_booking_is_refused():
    db = Db()
    db.document(f"complaints/{CID}").create.side_effect = AlreadyExists("x")
    with pytest.raises(Exception) as e:
        complain(db)
    assert code(e) == "already-exists"


# ----------------------------------------------------------- resolution ----

OPEN = {"status": "open", "reporterId": "c1", "bookingId": BID}


def resolve(complaint=OPEN, who=_DEFAULT, **over):
    db = Db(complaint=complaint)
    data = {"complaintId": CID, "status": "resolved",
            "resolution": "We spoke with the provider.", **over}
    return f.resolve_complaint_logic(auth("root", "admin") if who is _DEFAULT else who, data, db), db


def test_admin_resolves_and_it_is_logged():
    result, db = resolve()
    assert result == {"complaintId": CID, "status": "resolved"}
    update = db.document(f"complaints/{CID}").update.call_args[0][0]
    assert update["status"] == "resolved" and update["resolvedBy"] == "root"
    audit = db.audit.set.call_args[0][0]
    assert audit["action"] == "complaint_resolved" and audit["targetId"] == CID
    assert f.deliver.call_args[0][1]["recipientId"] == "c1"


def test_admin_can_dismiss():
    result, db = resolve(status="dismissed")
    assert db.audit.set.call_args[0][0]["action"] == "complaint_dismissed"


@pytest.mark.parametrize("who", [None, auth(role="customer"), auth("p1", "provider")])
def test_only_admins_resolve(who):
    with pytest.raises(Exception) as e:
        resolve(who=who)
    assert code(e) in ("unauthenticated", "permission-denied")


@pytest.mark.parametrize("over", [
    {"status": "open"}, {"status": "x"}, {"resolution": "short"},
    {"resolution": "x" * 501}, {"complaintId": "no"}, {"complaintId": 5},
])
def test_bad_resolutions(over):
    with pytest.raises(Exception) as e:
        resolve(**over)
    assert code(e) == "invalid-argument"


def test_unknown_or_closed_complaints():
    with pytest.raises(Exception) as e:
        resolve(complaint=None)
    assert code(e) == "not-found"
    with pytest.raises(Exception) as e:
        resolve(complaint={**OPEN, "status": "resolved"})
    assert code(e) == "failed-precondition"
