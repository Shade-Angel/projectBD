SET search_path TO web_chat;


-- Функция проверяет есть ли у пользовтеля какое-то право
CREATE OR REPLACE FUNCTION has_permission(
    p_id UUID,
    p_user_id UUID,
    pr_permission TEXT
) 
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
AS $$
    BEGIN
        RETURN EXISTS(
            SELECT 1
            FROM chat_participant cp
            JOIN permission p ON p.role_id = cp.role_id
            WHERE cp.chat_id = p_id
                AND cp.user_id = p_user_id
                AND cp.left_at IS NULL
                AND p.permission_name = pr_permission
        );
    END;
$$;



-- Функция количетсва непрочитанных сообщений
CREATE OR REPLACE FUNCTION unread(
    u_user_id UUID,
    c_chat_id UUID
)
RETURNS INT
LANGUAGE plpgsql
STABLE
AS $$
    BEGIN
        RETURN(
            SELECT
                COUNT(m.id)::INT
                FROM message m 
                LEFT JOIN message_read mr ON m.id = mr.message_id AND mr.user_id = u_user_id
                WHERE m.chat_id = c_chat_id
                    AND m.sender_id <> u_user_id
                    AND m.deleted_at IS NULL
                    AND mr.read_at IS NULL
                    AND m.message_type <> 'system'
        );
    END;
$$;



-- Действует ли меры модерации на челевоке
CREATE OR REPLACE FUNCTION modering(
    p_chat_id UUID,
    p_user_id UUID,
    p_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS(
        SELECT 1
        FROM chat_restriction r
        WHERE r.chat_id = p_chat_id
            AND r.target_user_id = p_user_id
            AND r.created_at <= p_at
            AND (r.revoked_at IS NULL OR r.revoked_at > p_at)
            AND (r.expires_at IS NULL OR r.expires_at > p_at)
    );
$$;



-- Процедура выполняет запись и регистриреут действия администраротора
CREATE OR REPLACE PROCEDURE restrict(
    p_admin_id UUID,
    p_target_user_id UUID,
    p_chat_id UUID,
    p_restriction_type VARCHAR(20),
    p_reason TEXT DEFAULT NULL,
    p_duration_time INT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_expires_at TIMESTAMPTZ;
BEGIN
    IF NOT EXISTS (SELECT 1
            FROM chat_participant cp
            JOIN chat_role r ON r.id = cp.role_id
                WHERE cp.chat_id = p_chat_id
                    AND cp.user_id = p_target_user_id
                    AND cp.left_at IS NULL
                    AND r.role_name <> 'owner') THEN
                    RAISE EXCEPTION 'Цель не состоит в чате или является владельцем';
    END IF;
    
    IF p_duration_time IS NOT NULL THEN
        IF p_duration_time <= 0 THEN
            RAISE EXCEPTION 'Срок ограничения должен быть больше 0';
        END IF;
        v_expires_at := CURRENT_TIMESTAMP + p_duration_time * INTERVAL '1 day';
    END IF;

    
    INSERT INTO chat_restriction (
        id, chat_id, target_user_id, issued_by_user_id,
        restriction_type, reason, created_at, expires_at
    )
    VALUES (
        gen_random_uuid(), p_chat_id, p_target_user_id, p_admin_id,
        p_restriction_type, p_reason, CURRENT_TIMESTAMP, v_expires_at
    );

    INSERT INTO chat_admin_action (
        id, chat_id, actor_user_id, target_user_id,
        action_type, details, created_at
    )
    VALUES (
        gen_random_uuid(), p_chat_id, p_admin_id, p_target_user_id,
        p_restriction_type, p_reason, CURRENT_TIMESTAMP
    );
END;
$$;




-- 1. проверка права у участников чатов +
SELECT chat_id,
       user_id,
       has_permission(chat_id, user_id, 'ban_member') AS can_ban
FROM chat_participant
LIMIT 5;

-- 2. количество непрочитанных сообщений
SELECT user_id,
       chat_id,
       unread(user_id, chat_id) AS unread_cnt
FROM chat_participant
LIMIT 5;

-- 3. действует ли ограничение сейчас и на заданную дату
SELECT chat_id,
       target_user_id,
       modering(chat_id, target_user_id) AS active_now,
       modering(chat_id, target_user_id, '2026-12-03 12:00:00+00') AS active_on_date
FROM chat_restriction
LIMIT 5;

-- 4. выдать мут на 1 день 
BEGIN;
DO $$
DECLARE
    v_chat   UUID;
    v_admin  UUID;
    v_target UUID;
BEGIN
    SELECT a.chat_id, a.user_id, b.user_id
    INTO v_chat, v_admin, v_target
    FROM chat_participant a
    JOIN chat_role ra ON ra.id = a.role_id AND ra.role_name = 'owner'
    JOIN chat_participant b ON b.chat_id = a.chat_id
    JOIN chat_role rb ON rb.id = b.role_id AND rb.role_name = 'member'
    WHERE a.left_at IS NULL AND b.left_at IS NULL
    LIMIT 1;

    CALL restrict(v_admin, v_target, v_chat, 'mute', 'Флуд', 1);
END $$;


SELECT * FROM chat_restriction ORDER BY created_at DESC LIMIT 1;
SELECT * FROM chat_admin_action ORDER BY created_at DESC LIMIT 1;
ROLLBACK;