from datetime import datetime
from enum import Enum
import re
from typing import Annotated

from fastapi import Depends, FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field, field_validator, model_validator
from psycopg.errors import UniqueViolation

from app.database import open_database
from app.auth_repository import create_user, get_user_by_email, get_user_by_id
from app.dictionary_repository import (
    category_exists,
    create_word,
    get_word,
    list_categories,
    list_published_words,
    list_words_for_moderation,
    random_word,
    set_word_approval,
    update_word,
)
from app.security import create_access_token, decode_access_token, hash_password, verify_password
from app.player_sync_repository import add_games, leaderboard, read_snapshot, upsert_profile
from app.room_repository import create_room, is_room_member, join_room


class HealthResponse(BaseModel):
    """The small response returned when a client checks the API."""

    service: str
    status: str


class Difficulty(str, Enum):
    easy = "easy"
    medium = "medium"
    hard = "hard"


class CategoryResponse(BaseModel):
    slug: str
    display_name_uk: str
    word_count: int


class WordResponse(BaseModel):
    source_id: str
    term: str
    difficulty: Difficulty
    categories: list[str]


class ModerationWordResponse(WordResponse):
    is_approved: bool


class WordCreateRequest(BaseModel):
    source_id: str = Field(min_length=1, max_length=100, pattern=r"^[a-z0-9][a-z0-9_-]*$")
    term: str = Field(min_length=1, max_length=200)
    difficulty: Difficulty
    categories: list[str] = Field(min_length=1, max_length=4)

    @field_validator("term")
    @classmethod
    def strip_term(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("Term cannot be blank.")
        return value

    @field_validator("categories")
    @classmethod
    def validate_categories(cls, values: list[str]) -> list[str]:
        cleaned_values = [value.strip() for value in values]
        if any(not value for value in cleaned_values):
            raise ValueError("Category cannot be blank.")
        if len(set(cleaned_values)) != len(cleaned_values):
            raise ValueError("Categories cannot repeat.")
        return cleaned_values


class WordUpdateRequest(BaseModel):
    term: str | None = Field(default=None, min_length=1, max_length=200)
    difficulty: Difficulty | None = None
    categories: list[str] | None = Field(default=None, min_length=1, max_length=4)

    @field_validator("term")
    @classmethod
    def strip_optional_term(cls, value: str | None) -> str | None:
        return value.strip() if value is not None else None

    @field_validator("categories")
    @classmethod
    def validate_optional_categories(cls, values: list[str] | None) -> list[str] | None:
        return WordCreateRequest.validate_categories(values) if values is not None else None

    @model_validator(mode="after")
    def require_at_least_one_change(self) -> "WordUpdateRequest":
        if not self.model_fields_set:
            raise ValueError("Provide at least one field to update.")
        if self.term == "":
            raise ValueError("Term cannot be blank.")
        return self


class ModerationRequest(BaseModel):
    approved: bool


class UserResponse(BaseModel):
    id: int
    email: str
    display_name: str
    role: str


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int
    user: UserResponse


class PlayerProfileRequest(BaseModel):
    display_name: str = Field(min_length=1, max_length=24)
    avatar_id: str = Field(min_length=1, max_length=32)
    updated_at: datetime


class SyncedGameRequest(BaseModel):
    client_game_id: str = Field(min_length=1, max_length=100)
    payload: dict
    completed_at: datetime


class GamesUploadRequest(BaseModel):
    games: list[SyncedGameRequest] = Field(max_length=500)


class LeaderboardEntry(BaseModel):
    display_name: str
    games_played: int
    guessed_words: int

class RoomResponse(BaseModel):
    invite_code: str
    status: str

class JoinRoomRequest(BaseModel):
    invite_code: str = Field(min_length=6, max_length=8)


class RegisterRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    display_name: str = Field(min_length=1, max_length=24)
    password: str = Field(min_length=8, max_length=128)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        email = value.strip().lower()
        if not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
            raise ValueError("Enter a valid email address.")
        return email

    @field_validator("display_name")
    @classmethod
    def normalize_display_name(cls, value: str) -> str:
        name = value.strip()
        if not name:
            raise ValueError("Display name cannot be blank.")
        return name

    @field_validator("password")
    @classmethod
    def validate_password(cls, value: str) -> str:
        if not any(character.isalpha() for character in value) or not any(
            character.isdigit() for character in value
        ):
            raise ValueError("Password must contain a letter and a number.")
        return value


class LoginRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return RegisterRequest.normalize_email(value)


bearer_scheme = HTTPBearer(auto_error=False)


def _credentials_error() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials.",
        headers={"WWW-Authenticate": "Bearer"},
    )


def _user_response(user: dict) -> UserResponse:
    return UserResponse(
        id=user["id"],
        email=user["email"],
        display_name=user["display_name"],
        role=user["role"],
    )


def _auth_response(user: dict) -> AuthResponse:
    token, expires_in = create_access_token(user)
    return AuthResponse(
        access_token=token,
        expires_in=expires_in,
        user=_user_response(user),
    )


def get_current_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer_scheme)],
) -> dict:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise _credentials_error()
    payload = decode_access_token(credentials.credentials)
    if payload is None:
        raise _credentials_error()
    try:
        user_id = int(payload["sub"])
    except (KeyError, TypeError, ValueError) as error:
        raise _credentials_error() from error
    with open_database() as connection:
        user = get_user_by_id(connection, user_id)
    if user is None:
        raise _credentials_error()
    return user


def require_moderator(
    current_user: Annotated[dict, Depends(get_current_user)],
) -> dict:
    if current_user["role"] != "moderator":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Moderator role is required.")
    return current_user


app = FastAPI(
    title="DevAlias API",
    version="0.1.0",
    description="The future server API for the DevAlias IT terminology game.",
)

_room_connections: dict[str, set[WebSocket]] = {}


async def _broadcast(room_code: str, message: dict, sender: WebSocket | None = None) -> None:
    for connection in list(_room_connections.get(room_code, set())):
        if connection is not sender:
            await connection.send_json(message)


@app.get("/", tags=["service"])
def read_root() -> dict[str, str]:
    """Return a friendly response for a browser opening the server URL."""
    return {
        "service": "DevAlias API",
        "message": "Server is running. Open /docs to explore the API.",
    }


@app.get("/health", response_model=HealthResponse, tags=["service"])
def read_health() -> HealthResponse:
    """Return an inexpensive status response for people and future clients."""
    return HealthResponse(service="DevAlias API", status="ok")


@app.post(
    "/auth/register",
    response_model=AuthResponse,
    status_code=status.HTTP_201_CREATED,
    tags=["authentication"],
)
def register_account(payload: RegisterRequest) -> AuthResponse:
    """Create a player account and immediately issue a short-lived token."""
    try:
        with open_database() as connection:
            user = create_user(
                connection,
                email=payload.email,
                display_name=payload.display_name,
                password_hash=hash_password(payload.password),
            )
    except UniqueViolation as error:
        raise HTTPException(status_code=409, detail="An account with this email already exists.") from error
    return _auth_response(user)


@app.post("/auth/login", response_model=AuthResponse, tags=["authentication"])
def login_account(payload: LoginRequest) -> AuthResponse:
    """Verify credentials and issue a new short-lived bearer token."""
    with open_database() as connection:
        user = get_user_by_email(connection, payload.email)
    if user is None or not verify_password(payload.password, user["password_hash"]):
        # A single message avoids revealing whether this email is registered.
        raise HTTPException(status_code=401, detail="Incorrect email or password.")
    return _auth_response(user)


@app.get("/auth/me", response_model=UserResponse, tags=["authentication"])
def read_current_account(
    current_user: Annotated[dict, Depends(get_current_user)],
) -> UserResponse:
    """Return the account represented by the supplied bearer token."""
    return _user_response(current_user)


@app.put("/me/profile", status_code=status.HTTP_204_NO_CONTENT, tags=["sync"])
def sync_profile(
    payload: PlayerProfileRequest,
    current_user: Annotated[dict, Depends(get_current_user)],
) -> None:
    with open_database() as connection:
        upsert_profile(connection, current_user["id"], payload.model_dump())


@app.post("/me/games", status_code=status.HTTP_204_NO_CONTENT, tags=["sync"])
def upload_completed_games(
    payload: GamesUploadRequest,
    current_user: Annotated[dict, Depends(get_current_user)],
) -> None:
    with open_database() as connection:
        add_games(
            connection,
            current_user["id"],
            [game.model_dump() for game in payload.games],
        )


@app.get("/me/sync", tags=["sync"])
def read_sync_snapshot(
    current_user: Annotated[dict, Depends(get_current_user)],
) -> dict:
    with open_database() as connection:
        return read_snapshot(connection, current_user["id"])


@app.get("/leaderboard", response_model=list[LeaderboardEntry], tags=["leaderboard"])
def read_leaderboard(limit: Annotated[int, Query(ge=1, le=100)] = 20) -> list[LeaderboardEntry]:
    with open_database() as connection:
        return [LeaderboardEntry(**entry) for entry in leaderboard(connection, limit)]

@app.post('/rooms', response_model=RoomResponse, status_code=201, tags=['rooms'])
def create_online_room(current_user: Annotated[dict, Depends(get_current_user)]) -> RoomResponse:
    with open_database() as connection: return RoomResponse(**create_room(connection,current_user['id']))

@app.post('/rooms/join', response_model=RoomResponse, tags=['rooms'])
def join_online_room(payload: JoinRoomRequest, current_user: Annotated[dict, Depends(get_current_user)]) -> RoomResponse:
    with open_database() as connection: room=join_room(connection,payload.invite_code.upper(),current_user['id'])
    if room is None: raise HTTPException(status_code=404, detail='Waiting room was not found.')
    return RoomResponse(**room)


@app.websocket('/ws/rooms/{invite_code}')
async def room_socket(websocket: WebSocket, invite_code: str, token: str) -> None:
    payload = decode_access_token(token)
    if payload is None:
        await websocket.close(code=1008)
        return
    try:
        user_id = int(payload['sub'])
    except (KeyError, TypeError, ValueError):
        await websocket.close(code=1008)
        return
    with open_database() as connection:
        allowed = is_room_member(connection, invite_code.upper(), user_id)
    if not allowed:
        await websocket.close(code=1008)
        return
    room_code = invite_code.upper()
    await websocket.accept()
    _room_connections.setdefault(room_code, set()).add(websocket)
    await _broadcast(room_code, {'type': 'player_joined', 'user_id': user_id}, websocket)
    try:
        while True:
            event = await websocket.receive_json()
            if isinstance(event, dict) and event.get('type') in {'game_state', 'round_started', 'round_finished'}:
                await _broadcast(room_code, event, websocket)
    except WebSocketDisconnect:
        pass
    finally:
        _room_connections.get(room_code, set()).discard(websocket)
        await _broadcast(room_code, {'type': 'player_left', 'user_id': user_id})


@app.get("/categories", response_model=list[CategoryResponse], tags=["dictionary"])
def read_categories() -> list[CategoryResponse]:
    """Return every published word category and its available word count."""
    with open_database() as connection:
        return [CategoryResponse(**category) for category in list_categories(connection)]


@app.get("/words/random", response_model=WordResponse, tags=["dictionary"])
def read_random_word(
    difficulty: Difficulty | None = None,
    category: str | None = Query(default=None, min_length=1, max_length=64),
) -> WordResponse:
    """Return one random approved word, optionally filtered for a game setup."""
    with open_database() as connection:
        if category is not None and not category_exists(connection, category):
            raise HTTPException(status_code=404, detail="Category was not found.")
        word = random_word(
            connection,
            difficulty=difficulty.value if difficulty is not None else None,
            category=category,
        )
    if word is None:
        raise HTTPException(status_code=404, detail="No word matches these filters.")
    return WordResponse(**word)


@app.get("/words", response_model=list[WordResponse], tags=["dictionary"])
def read_dictionary_words() -> list[WordResponse]:
    """Return the complete approved dictionary for an offline client cache."""
    with open_database() as connection:
        words = list_published_words(connection)
    return [WordResponse(**word) for word in words]


@app.post(
    "/words",
    response_model=ModerationWordResponse,
    status_code=status.HTTP_201_CREATED,
    tags=["moderation"],
)
def create_dictionary_word(
    payload: WordCreateRequest,
    _: Annotated[dict, Depends(require_moderator)] = None,
) -> ModerationWordResponse:
    """Create a new word in the pending moderation state."""
    try:
        with open_database() as connection:
            word = create_word(
                connection,
                source_id=payload.source_id,
                term=payload.term,
                difficulty=payload.difficulty.value,
                categories=payload.categories,
            )
    except UniqueViolation as error:
        raise HTTPException(status_code=409, detail="source_id already exists.") from error
    except ValueError as error:
        raise HTTPException(status_code=422, detail=str(error)) from error
    return ModerationWordResponse(**word)


@app.patch("/words/{source_id}", response_model=ModerationWordResponse, tags=["moderation"])
def edit_dictionary_word(
    source_id: str,
    payload: WordUpdateRequest,
    _: Annotated[dict, Depends(require_moderator)] = None,
) -> ModerationWordResponse:
    """Edit a pending or approved word without changing its moderation state."""
    changes = payload.model_dump(exclude_unset=True)
    if "difficulty" in changes:
        changes["difficulty"] = changes["difficulty"].value
    try:
        with open_database() as connection:
            word = update_word(connection, source_id=source_id, changes=changes)
    except ValueError as error:
        raise HTTPException(status_code=422, detail=str(error)) from error
    if word is None:
        raise HTTPException(status_code=404, detail="Word was not found.")
    return ModerationWordResponse(**word)


@app.patch(
    "/words/{source_id}/moderation",
    response_model=ModerationWordResponse,
    tags=["moderation"],
)
def moderate_dictionary_word(
    source_id: str,
    payload: ModerationRequest,
    _: Annotated[dict, Depends(require_moderator)] = None,
) -> ModerationWordResponse:
    """Publish or unpublish a word as a moderator."""
    with open_database() as connection:
        word = set_word_approval(connection, source_id=source_id, approved=payload.approved)
    if word is None:
        raise HTTPException(status_code=404, detail="Word was not found.")
    return ModerationWordResponse(**word)


@app.get("/moderation/words", response_model=list[ModerationWordResponse], tags=["moderation"])
def read_words_for_moderation(
    approved: bool = False,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    _: Annotated[dict, Depends(require_moderator)] = None,
) -> list[ModerationWordResponse]:
    """List pending words by default so a local moderator can review them."""
    with open_database() as connection:
        words = list_words_for_moderation(connection, approved=approved, limit=limit)
    return [ModerationWordResponse(**word) for word in words]
