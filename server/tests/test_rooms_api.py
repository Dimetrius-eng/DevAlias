from contextlib import contextmanager

from fastapi.testclient import TestClient

import app.main as api


@contextmanager
def _fake_database():
    yield object()


def test_authenticated_player_can_create_and_join_a_waiting_room(monkeypatch) -> None:
    monkeypatch.setattr(api, "open_database", _fake_database)
    monkeypatch.setattr(
        api,
        "create_room",
        lambda connection, user_id: {"invite_code": "ABC123", "status": "waiting"},
    )
    monkeypatch.setattr(
        api,
        "join_room",
        lambda connection, code, user_id: {"invite_code": code, "status": "waiting"},
    )
    api.app.dependency_overrides[api.get_current_user] = lambda: {"id": 1}
    client = TestClient(api.app)
    try:
        created = client.post("/rooms")
        joined = client.post("/rooms/join", json={"invite_code": "abc123"})
    finally:
        api.app.dependency_overrides.clear()

    assert created.status_code == 201
    assert created.json()["invite_code"] == "ABC123"
    assert joined.status_code == 200
    assert joined.json()["invite_code"] == "ABC123"


def test_join_missing_room_returns_not_found(monkeypatch) -> None:
    monkeypatch.setattr(api, "open_database", _fake_database)
    monkeypatch.setattr(api, "join_room", lambda connection, code, user_id: None)
    api.app.dependency_overrides[api.get_current_user] = lambda: {"id": 1}
    client = TestClient(api.app)
    try:
        response = client.post("/rooms/join", json={"invite_code": "MISSING"})
    finally:
        api.app.dependency_overrides.clear()

    assert response.status_code == 404
