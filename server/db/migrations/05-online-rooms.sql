CREATE TABLE IF NOT EXISTS online_rooms (
 id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 invite_code VARCHAR(8) NOT NULL UNIQUE,
 host_user_id BIGINT NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
 status VARCHAR(16) NOT NULL DEFAULT 'waiting',
 created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
 CONSTRAINT online_rooms_status_valid CHECK (status IN ('waiting','playing','finished'))
);
CREATE TABLE IF NOT EXISTS online_room_members (
 room_id BIGINT NOT NULL REFERENCES online_rooms(id) ON DELETE CASCADE,
 user_id BIGINT NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
 joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
 PRIMARY KEY(room_id,user_id)
);
