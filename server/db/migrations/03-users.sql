-- Lesson 33: user accounts and role-based authorization.
-- This migration is safe to run once against an existing local database.

CREATE TABLE IF NOT EXISTS app_users (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email VARCHAR(254) NOT NULL UNIQUE,
    display_name VARCHAR(24) NOT NULL,
    password_hash TEXT NOT NULL,
    role VARCHAR(16) NOT NULL DEFAULT 'player',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT app_users_email_normalized CHECK (email = LOWER(BTRIM(email))),
    CONSTRAINT app_users_display_name_not_blank CHECK (LENGTH(BTRIM(display_name)) > 0),
    CONSTRAINT app_users_role_valid CHECK (role IN ('player', 'moderator'))
);
