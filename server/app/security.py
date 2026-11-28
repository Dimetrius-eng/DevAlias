"""Password hashing and JWT handling for DevAlias."""

import os
import secrets
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt
from jwt.exceptions import InvalidTokenError
from pwdlib import PasswordHash

_algorithm = "HS256"
_issuer = "devalias-api"
_audience = "devalias-mobile"
_token_lifetime = timedelta(minutes=30)
# A random development fallback avoids committing a usable secret. Set the
# environment variable in every deployed server so tokens survive restarts.
_secret = os.getenv("DEVALIAS_JWT_SECRET") or secrets.token_urlsafe(32)
_password_hash = PasswordHash.recommended()


def hash_password(password: str) -> str:
    return _password_hash.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    return _password_hash.verify(password, password_hash)


def create_access_token(user: dict[str, Any]) -> tuple[str, int]:
    now = datetime.now(UTC)
    expires_at = now + _token_lifetime
    token = jwt.encode(
        {
            "sub": str(user["id"]),
            "role": user["role"],
            "iat": now,
            "exp": expires_at,
            "iss": _issuer,
            "aud": _audience,
        },
        _secret,
        algorithm=_algorithm,
    )
    return token, int(_token_lifetime.total_seconds())


def decode_access_token(token: str) -> dict[str, Any] | None:
    try:
        payload = jwt.decode(
            token,
            _secret,
            algorithms=[_algorithm],
            issuer=_issuer,
            audience=_audience,
        )
    except InvalidTokenError:
        return None
    if not isinstance(payload.get("sub"), str):
        return None
    return payload
