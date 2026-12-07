import pytest

import booking_state as s


def test_the_happy_path_is_allowed_in_order():
    path = [
        (s.REQUESTED, s.ACCEPTED, "provider"),
        (s.ACCEPTED, s.QUOTATION_SENT, "provider"),
        (s.QUOTATION_SENT, s.CONFIRMED, "customer"),
        (s.CONFIRMED, s.IN_PROGRESS, "provider"),
        (s.IN_PROGRESS, s.COMPLETED, "provider"),
    ]
    for current, new, role in path:
        assert s.check_transition(current, new, role) is None


def test_other_endings():
    assert s.check_transition(s.REQUESTED, s.REJECTED, "provider") is None
    assert s.check_transition(s.REQUESTED, s.CANCELLED, "customer") is None
    assert s.check_transition(s.QUOTATION_SENT, s.ACCEPTED, "customer") is None


@pytest.mark.parametrize("current,new", [
    (s.REQUESTED, s.CONFIRMED),
    (s.REQUESTED, s.COMPLETED),
    (s.ACCEPTED, s.CONFIRMED),
    (s.CONFIRMED, s.COMPLETED),
    (s.IN_PROGRESS, s.CANCELLED),
    (s.COMPLETED, s.CANCELLED),
    (s.COMPLETED, s.REQUESTED),
    (s.CANCELLED, s.REQUESTED),
    (s.REJECTED, s.ACCEPTED),
    (s.REQUESTED, s.REQUESTED),
    ("banana", s.ACCEPTED),
])
def test_skipping_or_reversing_steps_is_refused(current, new):
    for role in ("customer", "provider", "admin"):
        assert s.check_transition(current, new, role)


def test_only_the_right_role_may_make_each_change():
    assert s.check_transition(s.REQUESTED, s.ACCEPTED, "customer")
    assert s.check_transition(s.REQUESTED, s.CANCELLED, "provider")
    assert s.check_transition(s.QUOTATION_SENT, s.CONFIRMED, "provider")
    assert s.check_transition(s.CONFIRMED, s.IN_PROGRESS, "customer")
    assert s.check_transition(s.IN_PROGRESS, s.COMPLETED, "admin")


def test_final_statuses():
    for status in (s.COMPLETED, s.REJECTED, s.CANCELLED):
        assert s.is_final(status)
    for status in (s.REQUESTED, s.ACCEPTED, s.CONFIRMED, s.IN_PROGRESS):
        assert not s.is_final(status)


def test_every_transition_uses_known_statuses():
    for frm, to in s.TRANSITIONS:
        assert frm in s.ALL_STATUSES and to in s.ALL_STATUSES
