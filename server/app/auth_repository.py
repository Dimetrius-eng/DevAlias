"""SQL queries for DevAlias user accounts. Password hashes never leave this module."""

from typing import Any

import psycopg


def create_user(
    connection: psycopg.Connection[Any],
    *,
    email: str,
    display_name: str,
    password_hash: str,
) -> dict[str, Any]:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            INSERT INTO app_users (email, display_name, password_hash)
            VALUES (%s, %s, %s)
            RETURNING id, email, display_name, role, created_at
            """,
            (email, display_name, password_hash),
        )
        user = cursor.fetchone()
    connection.commit()
    return user


def get_user_by_email(
    connection: psycopg.Connection[Any], email: str
) -> dict[str, Any] | None:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            SELECT id, email, display_name, password_hash, role, created_at
            FROM app_users
            WHERE email = %s
            """,
            (email,),
        )
        return cursor.fetchone()


def get_user_by_id(connection: psycopg.Connection[Any], user_id: int) -> dict[str, Any] | None:
    with connection.cursor() as cursor:
        cursor.execute(
            """
            SELECT id, email, display_name, password_hash, role, created_at
            FROM app_users
            WHERE id = %s
            """,
            (user_id,),
        )
        return cursor.fetchone()
