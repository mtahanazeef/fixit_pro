"""The booking status rules, in one place (Phase 7).

Requested -> Accepted -> Quotation sent -> Confirmed -> In progress -> Completed
with Rejected and Cancelled as other endings.

Every status change in the system goes through `check_transition`, and only
Cloud Functions write the status. Flutter clients can never set it.
"""

REQUESTED = "requested"
ACCEPTED = "accepted"
QUOTATION_SENT = "quotation_sent"
CONFIRMED = "confirmed"
IN_PROGRESS = "in_progress"
COMPLETED = "completed"
REJECTED = "rejected"
CANCELLED = "cancelled"

ALL_STATUSES = (
    REQUESTED, ACCEPTED, QUOTATION_SENT, CONFIRMED,
    IN_PROGRESS, COMPLETED, REJECTED, CANCELLED,
)

# (from, to) -> the one role allowed to make that change.
TRANSITIONS = {
    (REQUESTED, ACCEPTED): "provider",
    (REQUESTED, REJECTED): "provider",
    (REQUESTED, CANCELLED): "customer",
    (ACCEPTED, QUOTATION_SENT): "provider",   # done by the quotation function
    (ACCEPTED, CANCELLED): "customer",
    (QUOTATION_SENT, CONFIRMED): "customer",  # customer accepts the quotation
    (QUOTATION_SENT, ACCEPTED): "customer",   # customer rejects it; provider may re-quote
    (QUOTATION_SENT, CANCELLED): "customer",
    (CONFIRMED, IN_PROGRESS): "provider",
    (IN_PROGRESS, COMPLETED): "provider",
}


def check_transition(current, new, actor_role):
    """Return None if allowed, otherwise a short reason for the refusal."""
    allowed_role = TRANSITIONS.get((current, new))
    if allowed_role is None:
        return f"A {current} booking cannot become {new}."
    if allowed_role != actor_role:
        return "You are not allowed to make this change."
    return None


def is_final(status):
    return not any(frm == status for frm, _ in TRANSITIONS)
