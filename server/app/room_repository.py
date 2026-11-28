import secrets
from typing import Any
import psycopg

def create_room(connection: psycopg.Connection[Any], user_id: int) -> dict[str, Any]:
    code = secrets.token_urlsafe(5).upper().replace('_', '').replace('-', '')[:6]
    with connection.cursor() as cursor:
        cursor.execute(
            'INSERT INTO online_rooms(invite_code,host_user_id) VALUES(%s,%s) RETURNING id,invite_code,status',
            (code, user_id),
        )
        room = cursor.fetchone()
        cursor.execute('INSERT INTO online_room_members(room_id,user_id) VALUES(%s,%s)', (room['id'], user_id))
    connection.commit()
    return room

def join_room(connection: psycopg.Connection[Any], code: str, user_id: int) -> dict[str, Any] | None:
    with connection.cursor() as cursor:
        cursor.execute("SELECT id,invite_code,status FROM online_rooms WHERE invite_code=%s AND status='waiting'", (code,))
        room = cursor.fetchone()
        if room:
            cursor.execute('INSERT INTO online_room_members(room_id,user_id) VALUES(%s,%s) ON CONFLICT DO NOTHING', (room['id'], user_id))
    connection.commit()
    return room
