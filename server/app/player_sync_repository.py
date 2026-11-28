"""Persistence for account-scoped profiles and completed game snapshots."""

from typing import Any

import psycopg


def upsert_profile(connection: psycopg.Connection[Any], user_id: int, profile: dict[str, Any]) -> None:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            INSERT INTO player_profiles (user_id, display_name, avatar_id, updated_at)
            VALUES (%s, %s, %s, %s)
            ON CONFLICT (user_id) DO UPDATE
            SET display_name = EXCLUDED.display_name,
                avatar_id = EXCLUDED.avatar_id,
                updated_at = EXCLUDED.updated_at
            WHERE player_profiles.updated_at < EXCLUDED.updated_at
            """,
            (user_id, profile["display_name"], profile["avatar_id"], profile["updated_at"]),
        )
    connection.commit()


def add_games(connection: psycopg.Connection[Any], user_id: int, games: list[dict[str, Any]]) -> None:
    with connection.cursor() as cursor:
        cursor.executemany(
            """
            INSERT INTO completed_games (user_id, client_game_id, payload, completed_at)
            VALUES (%s, %s, %s, %s)
            ON CONFLICT (user_id, client_game_id) DO NOTHING
            """,
            [(user_id, game["client_game_id"], game["payload"], game["completed_at"]) for game in games],
        )
    connection.commit()


def read_snapshot(connection: psycopg.Connection[Any], user_id: int) -> dict[str, Any]:
    with connection.cursor() as cursor:
        cursor.execute(
            "SELECT display_name, avatar_id, updated_at FROM player_profiles WHERE user_id = %s",
            (user_id,),
        )
        profile = cursor.fetchone()
        cursor.execute(
            """
            SELECT client_game_id, payload, completed_at
            FROM completed_games WHERE user_id = %s ORDER BY completed_at DESC
            """,
            (user_id,),
        )
        games = list(cursor.fetchall())
    return {"profile": profile, "games": games, "statistics": _statistics(games)}


def leaderboard(connection: psycopg.Connection[Any], limit: int) -> list[dict[str, Any]]:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            SELECT COALESCE(profiles.display_name, users.display_name) AS display_name,
                   COUNT(games.id) AS games_played,
                   COALESCE(SUM((SELECT COUNT(*) FROM jsonb_array_elements(games.payload->'history') item WHERE item->>'outcome' = 'guessed')), 0) AS guessed_words
            FROM app_users users
            LEFT JOIN player_profiles profiles ON profiles.user_id = users.id
            LEFT JOIN completed_games games ON games.user_id = users.id
            GROUP BY users.id, profiles.display_name
            HAVING COUNT(games.id) > 0
            ORDER BY guessed_words DESC, games_played DESC, display_name ASC
            LIMIT %s
            """,
            (limit,),
        )
        return list(cursor.fetchall())


def _statistics(games: list[dict[str, Any]]) -> dict[str, int]:
    guessed = skipped = 0
    for game in games:
        for result in game["payload"].get("history", []):
            if result.get("outcome") == "guessed":
                guessed += 1
            else:
                skipped += 1
    return {"games_played": len(games), "guessed_words": guessed, "skipped_words": skipped}
