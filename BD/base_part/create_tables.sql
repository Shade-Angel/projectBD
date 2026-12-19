SET client_encoding TO 'UTF8';
DROP SCHEMA IF EXISTS web_chat CASCADE;
CREATE SCHEMA web_chat;
SET search_path TO web_chat;


CREATE TABLE users (
    id            UUID         NOT NULL,
    username      VARCHAR(50)  NOT NULL,
    email         VARCHAR(255) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    avatar_url    TEXT,
    status        VARCHAR(20)  NOT NULL DEFAULT 'offline',
    last_seen     TIMESTAMPTZ,
    created_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_users PRIMARY KEY (id),
    CONSTRAINT uq_users_username UNIQUE (username),
    CONSTRAINT uq_users_email    UNIQUE (email),
    CONSTRAINT chk_users_username_len CHECK (char_length(username) >= 3),
    CONSTRAINT chk_users_email CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
    CONSTRAINT chk_users_status CHECK (status IN ('online','offline','away','busy')),
    CONSTRAINT chk_users_last_seen CHECK (last_seen IS NULL OR last_seen >= created_at),
    CONSTRAINT chk_users_dates CHECK (updated_at >= created_at)
);



CREATE TABLE chat (
    id          UUID         NOT NULL,
    type        VARCHAR(20)  NOT NULL,
    name        VARCHAR(100),
    description TEXT,
    avatar_url  TEXT,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_chat PRIMARY KEY (id),
    CONSTRAINT chk_chat_type CHECK (type IN ('private','group','channel')),
    CONSTRAINT chk_chat_name CHECK (type = 'private' OR name IS NOT NULL),
    CONSTRAINT chk_chat_dates CHECK (updated_at >= created_at)
);



CREATE TABLE chat_role (
    id        UUID        NOT NULL,
    role_name VARCHAR(50) NOT NULL,
    CONSTRAINT pk_chat_role PRIMARY KEY (id),
    CONSTRAINT uq_chat_role_name UNIQUE (role_name)
);




CREATE TABLE permission (
    id              UUID        NOT NULL,
    role_id         UUID        NOT NULL,
    permission_name VARCHAR(50) NOT NULL,
    CONSTRAINT pk_permission PRIMARY KEY (id),
    CONSTRAINT fk_permission_role FOREIGN KEY (role_id)
        REFERENCES chat_role (id) ON DELETE CASCADE,
    CONSTRAINT uq_permission_role_name UNIQUE (role_id, permission_name),
    CONSTRAINT chk_permission_name CHECK (permission_name IN
        ('mute_member','ban_member','grant_admin'))
);



CREATE TABLE chat_participant (
    chat_id               UUID        NOT NULL,
    user_id               UUID        NOT NULL,
    role_id               UUID        NOT NULL,
    joined_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    left_at               TIMESTAMPTZ,
    notifications_enabled BOOLEAN     NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_chat_participant PRIMARY KEY (chat_id, user_id),
    CONSTRAINT fk_participant_chat FOREIGN KEY (chat_id)
        REFERENCES chat (id) ON DELETE CASCADE,
    CONSTRAINT fk_participant_user FOREIGN KEY (user_id)
        REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_participant_role FOREIGN KEY (role_id)
        REFERENCES chat_role (id) ON DELETE RESTRICT,
    CONSTRAINT chk_participant_dates CHECK (left_at IS NULL OR left_at >= joined_at)
);



CREATE TABLE chat_restriction (
    id                UUID        NOT NULL,
    chat_id           UUID        NOT NULL,
    target_user_id    UUID        NOT NULL,
    issued_by_user_id UUID        NOT NULL,
    restriction_type  VARCHAR(20) NOT NULL,
    reason            TEXT,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at        TIMESTAMPTZ,
    revoked_at        TIMESTAMPTZ,
    CONSTRAINT pk_chat_restriction PRIMARY KEY (id),
    CONSTRAINT fk_restriction_target FOREIGN KEY (chat_id, target_user_id)
        REFERENCES chat_participant (chat_id, user_id) ON DELETE CASCADE,
    CONSTRAINT fk_restriction_issuer FOREIGN KEY (chat_id, issued_by_user_id)
        REFERENCES chat_participant (chat_id, user_id) ON DELETE CASCADE,
    CONSTRAINT chk_restriction_type CHECK (restriction_type IN ('mute','ban')),
    CONSTRAINT chk_restriction_not_self CHECK (issued_by_user_id <> target_user_id),
    CONSTRAINT chk_restriction_expires CHECK (expires_at IS NULL OR expires_at > created_at),
    CONSTRAINT chk_restriction_revoked CHECK (revoked_at IS NULL OR revoked_at >= created_at)
);



CREATE TABLE chat_admin_action (
    id             UUID        NOT NULL,
    chat_id        UUID        NOT NULL,
    actor_user_id  UUID        NOT NULL,
    target_user_id UUID,
    action_type    VARCHAR(50) NOT NULL,
    details        TEXT,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_chat_admin_action PRIMARY KEY (id),
    CONSTRAINT fk_action_actor FOREIGN KEY (chat_id, actor_user_id)
        REFERENCES chat_participant (chat_id, user_id) ON DELETE CASCADE,
    CONSTRAINT fk_action_target FOREIGN KEY (chat_id, target_user_id)
        REFERENCES chat_participant (chat_id, user_id) ON DELETE CASCADE,
    CONSTRAINT chk_action_type CHECK (action_type IN
        ('mute','unmute','ban','unban','grant_role','revoke_role',
         'delete_message','change_permissions'))
);



CREATE TABLE notification (
    id             UUID         NOT NULL,
    user_id        UUID         NOT NULL,
    restriction_id UUID,
    type           VARCHAR(50)  NOT NULL,
    title          VARCHAR(255) NOT NULL,
    body           TEXT         NOT NULL,
    data           JSONB,
    is_read        BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at     TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_notification PRIMARY KEY (id),
    CONSTRAINT fk_notification_user FOREIGN KEY (user_id)
        REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_notification_restriction FOREIGN KEY (restriction_id)
        REFERENCES chat_restriction (id) ON DELETE SET NULL,
    CONSTRAINT chk_notification_type CHECK (type IN
        ('new_message','mention','restriction','system')),
    CONSTRAINT chk_notification_restriction CHECK (restriction_id IS NULL OR type = 'restriction')
);



CREATE TABLE message (
    id                  UUID        NOT NULL,
    chat_id             UUID        NOT NULL,
    sender_id           UUID        NOT NULL,
    content             TEXT,
    message_type        VARCHAR(20) NOT NULL DEFAULT 'text',
    reply_to_message_id UUID,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at          TIMESTAMPTZ,
    CONSTRAINT pk_message PRIMARY KEY (id),
    CONSTRAINT fk_message_chat FOREIGN KEY (chat_id)
        REFERENCES chat (id) ON DELETE CASCADE,
    CONSTRAINT fk_message_sender FOREIGN KEY (sender_id)
        REFERENCES users (id) ON DELETE RESTRICT,
    CONSTRAINT fk_message_reply FOREIGN KEY (reply_to_message_id)
        REFERENCES message (id) ON DELETE SET NULL,
    CONSTRAINT chk_message_type CHECK (message_type IN ('text','image','file','system')),
    CONSTRAINT chk_message_text_content CHECK (message_type <> 'text' OR content IS NOT NULL),
    CONSTRAINT chk_message_not_self_reply CHECK (reply_to_message_id <> id),
    CONSTRAINT chk_message_deleted CHECK (deleted_at IS NULL OR deleted_at >= created_at)
);



CREATE TABLE message_read (
    message_id UUID        NOT NULL,
    user_id    UUID        NOT NULL,
    read_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_message_read PRIMARY KEY (message_id, user_id),
    CONSTRAINT fk_read_message FOREIGN KEY (message_id)
        REFERENCES message (id) ON DELETE CASCADE,
    CONSTRAINT fk_read_user FOREIGN KEY (user_id)
        REFERENCES users (id) ON DELETE CASCADE
);



CREATE TABLE message_edit_history (
    id          UUID        NOT NULL,
    message_id  UUID        NOT NULL,
    old_content TEXT        NOT NULL,
    edited_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_message_edit_history PRIMARY KEY (id),
    CONSTRAINT fk_edit_history_message FOREIGN KEY (message_id)
        REFERENCES message (id) ON DELETE CASCADE
);


CREATE TABLE message_attachment (
    id         UUID        NOT NULL,
    message_id UUID        NOT NULL,
    file_url   TEXT        NOT NULL,
    file_type  VARCHAR(100),
    file_size  BIGINT,
    width      INT,
    height     INT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_message_attachment PRIMARY KEY (id),
    CONSTRAINT fk_attachment_message FOREIGN KEY (message_id)
        REFERENCES message (id) ON DELETE CASCADE,
    CONSTRAINT chk_attachment_size CHECK (file_size > 0),
    CONSTRAINT chk_attachment_width CHECK (width > 0),
    CONSTRAINT chk_attachment_height CHECK (height > 0),
    CONSTRAINT chk_attachment_dims CHECK ((width IS NULL) = (height IS NULL))
);



CREATE TABLE user_block (
    blocker_id UUID        NOT NULL,
    blocked_id UUID        NOT NULL,
    blocked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT pk_user_block PRIMARY KEY (blocker_id, blocked_id),
    CONSTRAINT fk_block_blocker FOREIGN KEY (blocker_id)
        REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_block_blocked FOREIGN KEY (blocked_id)
        REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT chk_block_not_self CHECK (blocker_id <> blocked_id)
);


COMMENT ON COLUMN message_attachment.file_size IS 'Размер файла, байты';
COMMENT ON COLUMN message_attachment.width     IS 'Ширина изображения, пиксели';
COMMENT ON COLUMN message_attachment.height    IS 'Высота изображения, пиксели';