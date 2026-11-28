from contextlib import contextmanager

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

import app.main as api
from app.security import decode_access_token, hash_password


@contextmanager
def _fake_database():
    yield object()


def test_registration_hashes_password_and_returns_a_bearer_token(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    captured: dict[str, str] = {}

    def fake_create_user(connection, *, email, display_name, password_hash):
        captured.update(email=email, display_name=display_name, password_hash=password_hash)
        return {
            "id": 7,
            "email": email,
            "display_name": display_name,
            "role": "player",
        }

    monkeypatch.setattr(api, "open_database", _fake_database)
    monkeypatch.setattr(api, "create_user", fake_create_user)

    response = api.register_account(
        api.RegisterRequest(
            email=" PLAYER@EXAMPLE.COM ",
            display_name="  Dima  ",
            password="safe-pass-42",
        )
    )

    assert captured["email"] == "player@example.com"
    assert captured["display_name"] == "Dima"
    assert captured["password_hash"].startswith("$argon2")
    assert "safe-pass-42" not in response.model_dump_json()
    assert decode_access_token(response.access_token)["sub"] == "7"


def test_login_rejects_an_unknown_email_with_the_same_safe_message(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(api, "open_database", _fake_database)
    monkeypatch.setattr(api, "get_user_by_email", lambda connection, email: None)

    with pytest.raises(HTTPException, match="Incorrect email or password") as error:
        api.login_account(api.LoginRequest(email="missing@example.com", password="anything"))

    assert error.value.status_code == 401


def test_login_issues_token_only_for_the_correct_password(monkeypatch: pytest.MonkeyPatch) -> None:
    user = {
        "id": 8,
        "email": "player@example.com",
        "display_name": "Player",
        "password_hash": hash_password("safe-pass-42"),
        "role": "player",
    }
    monkeypatch.setattr(api, "open_database", _fake_database)
    monkeypatch.setattr(api, "get_user_by_email", lambda connection, email: user)

    response = api.login_account(
        api.LoginRequest(email="player@example.com", password="safe-pass-42")
    )

    assert response.token_type == "bearer"
    assert response.expires_in == 1800
    assert decode_access_token(response.access_token)["sub"] == "8"


def test_player_is_forbidden_from_a_moderation_route(monkeypatch: pytest.MonkeyPatch) -> None:
    app_client = TestClient(api.app)
    api.app.dependency_overrides[api.get_current_user] = lambda: {
        "id": 9,
        "email": "player@example.com",
        "display_name": "Player",
        "role": "player",
    }
    try:
        response = app_client.get("/moderation/words")
    finally:
        api.app.dependency_overrides.clear()

    assert response.status_code == 403
