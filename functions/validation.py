"""Validation for public registration requests.

Kept free of any Firebase imports so it can be tested on its own.
"""

import re
from dataclasses import dataclass
from typing import Any

_EMAIL = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$")
_PHONE = re.compile(r"^\+?[0-9]{10,15}$")

# Only these roles can be created through public sign-up. Admin accounts are
# created by a trusted backend process, never by users.
PUBLIC_ROLES = ("customer", "provider")


class ValidationError(Exception):
    """The request is malformed. The message is safe to show to the user."""


@dataclass(frozen=True)
class RegistrationInput:
    email: str
    password: str
    full_name: str
    phone: str
    role: str


def _text(body: dict[str, Any], key: str) -> str:
    value = body.get(key)
    return value if isinstance(value, str) else ""


def parse_registration(data: Any) -> RegistrationInput:
    """Validate and normalise a registration request.

    Raises ValidationError with a user-friendly message on any problem.
    """
    if not isinstance(data, dict):
        raise ValidationError("Invalid request.")

    role = _text(data, "role")
    if role not in PUBLIC_ROLES:
        raise ValidationError("Role must be customer or provider.")

    full_name = re.sub(r"\s+", " ", _text(data, "fullName").strip())
    if not 2 <= len(full_name) <= 60:
        raise ValidationError("Full name must be 2 to 60 characters.")

    email = _text(data, "email").strip().lower()
    if len(email) > 254 or not _EMAIL.match(email):
        raise ValidationError("Enter a valid email address.")

    phone = re.sub(r"[\s-]", "", _text(data, "phone"))
    if not _PHONE.match(phone):
        raise ValidationError("Enter a valid phone number.")

    password = _text(data, "password")
    if (
        len(password) < 8
        or len(password) > 128
        or not re.search(r"[A-Za-z]", password)
        or not re.search(r"[0-9]", password)
    ):
        raise ValidationError(
            "Password must be 8+ characters with a letter and a number."
        )

    return RegistrationInput(
        email=email,
        password=password,
        full_name=full_name,
        phone=phone,
        role=role,
    )
