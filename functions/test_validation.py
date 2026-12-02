import pytest

from validation import ValidationError, parse_registration

VALID = {
    "email": "Ali@Example.com ",
    "password": "Secret123",
    "fullName": "  Ali   Khan ",
    "phone": "0300 123-4567",
    "role": "customer",
}


def test_accepts_valid_customer_and_normalises_values():
    result = parse_registration(VALID)
    assert result.email == "ali@example.com"
    assert result.full_name == "Ali Khan"
    assert result.phone == "03001234567"
    assert result.role == "customer"


def test_accepts_valid_provider():
    assert parse_registration({**VALID, "role": "provider"}).role == "provider"


def test_rejects_admin_role():
    with pytest.raises(ValidationError):
        parse_registration({**VALID, "role": "admin"})


@pytest.mark.parametrize("role", [None, ["admin"], 5, ""])
def test_rejects_missing_or_non_string_role(role):
    with pytest.raises(ValidationError):
        parse_registration({**VALID, "role": role})


@pytest.mark.parametrize("data", [None, "customer", 42, []])
def test_rejects_non_object_input(data):
    with pytest.raises(ValidationError):
        parse_registration(data)


@pytest.mark.parametrize("password", ["short1", "onlyletters", "12345678", ""])
def test_rejects_weak_passwords(password):
    with pytest.raises(ValidationError):
        parse_registration({**VALID, "password": password})


@pytest.mark.parametrize(
    "field, value",
    [("email", "nope"), ("phone", "abc"), ("fullName", "A")],
)
def test_rejects_invalid_email_phone_and_name(field, value):
    with pytest.raises(ValidationError):
        parse_registration({**VALID, field: value})
