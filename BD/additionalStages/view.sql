SET search_path TO web_chat;

DROP VIEW IF EXISTS open_profile;


-- Представление которое показывает открытый профиль пользователя
CREATE VIEW open_profile AS
SELECT id, username, avatar_url, status, last_seen, created_at, updated_at
FROM users;





DROP VIEW IF EXISTS active_sanction;
-- Представление занимается тем, что запросом показывает кто сейчас забанен или под мутом
-- В каком чате и до какого срока
CREATE OR REPLACE VIEW active_sanction AS
SELECT
    cr.id,
    cr.chat_id,
    u.username,
    CASE WHEN c.name IS NULL THEN 'Личный чат' ELSE c.name END,
    cr.restriction_type,
    cr.reason,
    cr.created_at,
    cr.expires_at
FROM chat_restriction cr
JOIN users u ON cr.target_user_id = u.id
JOIN chat c ON cr.chat_id = c.id
WHERE cr.revoked_at IS NULL AND (cr.expires_at IS NULL OR cr.expires_at > CURRENT_TIMESTAMP);



DROP VIEW IF EXISTS user_activity;

-- Показывет в скольких чатах состоит пользователь и сколько сообщений он отправил
CREATE OR REPLACE VIEW user_activity AS
SELECT
    u.id,
    u.username,
    u.last_seen,
    (
        SELECT COUNT(*) 
        FROM chat_participant cp 
        WHERE cp.user_id = u.id AND cp.left_at IS NULL
    ),
    (
        SELECT COUNT(*)
        FROM message m 
        WHERE m.sender_id = u.id AND m.deleted_at IS NULL
    ) as count_message
FROM users u;


DROP VIEW IF EXISTS in_the_chat;

-- Представление те кто состоит в конкретном чате
CREATE VIEW in_the_chat AS
SELECT chat_id, user_id, role_id, joined_at, left_at, notifications_enabled
FROM chat_participant
WHERE left_at IS NULL
WITH CHECK OPTION;




DROP MATERIALIZED VIEW IF EXISTS chat_stat;

-- Представление хранит сводную информацию по каждому чату 
CREATE MATERIALIZED VIEW chat_stat AS
SELECT 
    c.id AS chat_id,
    CASE WHEN c.name IS NULL THEN 'Личный чат' ELSE c.name END,
    c.type,
    (
        SELECT COUNT(*)
        FROM chat_participant cp
        WHERE cp.chat_id = c.id AND cp.left_at IS NULL
    ) AS count_member,
    (
        SELECT COUNT(*)
        FROM message m
        WHERE m.chat_id = c.id AND m.deleted_at IS NULL AND m.message_type <> 'system'
    ),
    (
        SELECT round(CASE
            WHEN SUM(a.file_size) IS NULL
            THEN 0
            ELSE SUM(a.file_size) END / 1048576.0, 2
        )
        FROM message_attachment a
        JOIN message m ON m.id = a.message_id
        WHERE m.chat_id = c.id
    ),
    (
        SELECT MAX(m.created_at)
        FROM message m
        WHERE m.chat_id = c.id AND m.deleted_at IS NULL AND m.message_type <> 'system'
    )
FROM chat c;