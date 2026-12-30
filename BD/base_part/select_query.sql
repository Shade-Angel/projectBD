SET search_path TO web_chat;


-- Запрос находит 10 самых активных пользователей в течение 30 дней(считает он по сообщениям только!!)
SELECT u.username,
    COUNT(*) AS messages,
    COUNT(DISTINCT m.chat_id) AS chats
FROM users u
JOIN message m On m.sender_id = u.id
WHERE m.created_at >= TIMESTAMPTZ '2026-12-03 12:00:00+00' - INTERVAL '30 days'
    AND m.created_at <= TIMESTAMPTZ '2026-12-03 12:00:00+00'
    AND m.deleted_at IS NULL
    AND m.message_type <> 'system'
GROUP BY u.id, u.username
ORDER BY messages DESC
LIMIT 10;



-- Запрос ищет 10 последних активных чатов пользователя 'anna_smirnova', в которых
-- этот пользователь сейчас находится вместе с данными
-- в данном случае используется именно 'anna_smirnova' для демонстрации работы запроса
-- можно заменить легко на  WHERE username = $1, 'anna_smirnova' была выбрана, так как идет первой в users.csv
WITH me AS (SELECT id FROM users WHERE username = 'anna_smirnova'),
last_msg AS (
    SELECT m.chat_id, m.content, m.message_type, m.created_at,
        ROW_NUMBER() OVER (PARTITION BY m.chat_id 
                            ORDER BY m.created_at DESC) AS rn 
    FROM message m
    WHERE m.deleted_at IS NULL
        AND m.chat_id IN (SELECT cp.chat_id
                        FROM chat_participant cp
                        WHERE cp.user_id = (SELECT id FROM me)
                          AND cp.left_at IS NULL)
)
SELECT COALESCE(c.name, 'Личный чат') AS chat_title,
    c.type,
    lm.content AS last_message,
    lm.created_at
FROM last_msg lm
JOIN chat c ON c.id = lm.chat_id
WHERE lm.rn = 1
ORDER BY lm.created_at DESC
LIMIT 10;



-- Этот запрос подсчитывает количество напрочитанных сообщений для пользователя 'anna_smirnova'
-- в каждом чате и сортирует по убыванию
SELECT COALESCE(c.name, 'Личный чат') AS chat_title,
    COUNT(*) AS unread
FROM chat_participant cp
JOIN chat c ON c.id = cp.chat_id
JOIN message m ON m.chat_id = cp.chat_id
WHERE cp.user_id = (SELECT id FROM users WHERE username = 'anna_smirnova')
    AND cp.left_at IS NULL
    AND m.sender_id <> cp.user_id
    AND m.deleted_at IS NULL
    AND m.message_type <> 'system'
    AND m.created_at >= cp.joined_at
    AND NOT EXISTS (SELECT 1
                    FROM message_read mr
                    WHERE mr.message_id = m.id
                    AND mr.user_id = cp.user_id)
GROUP BY c.id, c.name
ORDER BY unread DESC, chat_title;



-- Запрос подсчитывает в каждом чате количество мутов и банов, а также общее число участников
SELECT c.name,
    COUNT(*) FILTER (WHERE r.restriction_type = 'mute') AS muted,
    COUNT(*) FILTER (WHERE r.restriction_type = 'ban') AS banned,
    (SELECT COUNT(*) FROM chat_participant cp
        WHERE cp.chat_id = c.id AND cp.left_at IS NULL) AS members
FROM chat_restriction r 
JOIN chat c On c.id = r.chat_id
WHERE r.revoked_at IS NULL
    AND (r.expires_at IS NULL OR r.expires_at > TIMESTAMPTZ '2026-12-03 12:00:00+00')
GROUP BY c.id, c.name 
ORDER BY COUNT(*) FILTER (WHERE r.restriction_type IN ('mute', 'ban')) DESC;



-- Получает полсдении 40 действий администраторов в самом активном модерируемом чате
SELECT c.name AS chat,
    a.created_at,
    actor.username AS actor,
    a.action_type,
    target.username AS target_user
FROM chat_admin_action a 
JOIN chat c On c.id = a.chat_id
JOIN users actor ON actor.id = a.actor_user_id
LEFT JOIN users target ON target.id = a.target_user_id
WHERE a.chat_id = (SELECT chat_id
                   FROM chat_admin_action
                   GROUP BY chat_id
                   ORDER BY COUNT(*) DESC
                   LIMIT 1)
ORDER BY a.created_at DESC
LIMIT 40;



-- Запрос подсчитывает количество неудаленных соощений за 14 дней по дате и вычисляет накопительный итог по дням
-- ! тут ещё есть нюанс с огруглением часового пояса с помощью функции date_trunc
SELECT date_trunc('day', created_at) AS day,
       COUNT(*) AS messages_cnt,
       SUM(COUNT(*)) OVER (ORDER BY date_trunc('day', created_at)) AS running_total
FROM message
WHERE created_at BETWEEN '2026-12-03 12:00:00+00'::timestamptz - INTERVAL '14 days'
                    AND '2026-12-03 12:00:00+00'::timestamptz
    AND deleted_at IS NULL
GROUP BY date_trunc('day', created_at)
ORDER BY day;



-- Запрос вычисляет, что общее количество чат имеет как минимум 3 ответа на собщение и 
-- вычисляет среднее время реакции
SELECT 
    CASE 
        WHEN c.name IS NULL 
            THEN 'Личный чат' 
            ELSE c.name 
        END AS chat,
    COUNT(*) AS replies_cnt,
    AVG(r.created_at - p.created_at) AS avg_reply_time
FROM message r
JOIN message p ON p.id = r.reply_to_message_id
JOIN chat c    ON c.id = r.chat_id
GROUP BY c.id, c.name
HAVING COUNT(*) >= 3
ORDER BY avg_reply_time, chat;


-- Запрос проверяет, что пользователь имеет 2 и более блокировки, считает их количество и выводит их
SELECT bd.username AS blocked_user,
    COUNT(*) AS blocked_by_cnt,
    STRING_AGG(bl.username, ', ' ORDER BY bl.username) AS blockers
FROM user_block ub 
JOIN users bd ON bd.id = ub.blocked_id 
JOIN users bl ON bl.id = ub.blocker_id
GROUP BY bd.id, bd.username 
HAVING COUNT(*) >= 2
ORDER BY blocked_by_cnt DESC, bd.username;



-- Запрос ищеет людей, что никогда не писали "свои" сообщения и счтиает сколько дней они состоят в чате
-- в данном случае можно это интерпретировать как людей, присоединевшихся и забывших, что у них есть чат
SELECT c.name AS chat,
       u.username,
       r.role_name,
       DATE '2026-12-03' - cp.joined_at::date AS days_in_chat
FROM chat_participant cp
JOIN chat c ON c.id = cp.chat_id
JOIN users u ON u.id = cp.user_id
JOIN chat_role r ON r.id = cp.role_id
WHERE c.type = 'group'
    AND cp.left_at IS NULL
    AND NOT EXISTS (SELECT 1
                    FROM message m
                    WHERE m.chat_id = cp.chat_id
                    AND m.sender_id = cp.user_id
                    AND m.message_type <> 'system')
ORDER BY days_in_chat DESC, c.name, u.username;



-- Получаем все роли учтастников в чатах с правами и количетсвом активных людей
SELECT r.role_name,
    STRING_AGG(p.permission_name, ', ' ORDER BY p.permission_name) AS permission,
    (SELECT COUNT(*)
    FROM chat_participant cp
    WHERE cp.role_id = r.id AND cp.left_at IS NULL) AS members
FROM chat_role r
LEFT JOIN permission p ON p.role_id = r.id
GROUP BY r.id, r.role_name
ORDER BY members DESC;



-- Самые часто редактируемые сообщения за всё время с автором, текстом,
-- количеством правок и временем посленднего изменения
SELECT u.username AS author,
       m.content AS current_text,
       COUNT(*) AS edits_cnt,
       MAX(h.edited_at) AS last_edit
FROM message_edit_history h
JOIN message m ON m.id = h.message_id
JOIN users u ON u.id = m.sender_id
GROUP BY m.id, u.username, m.content
ORDER BY edits_cnt DESC, last_edit DESC
LIMIT 10;



-- Запрсо находит самых активных чатов по количеству сообщений за 30 дней, 
-- выводит название, тип сообщения, число участников и количество сообщений за 30 дней
SELECT c.name, 
    c.type,
    (SELECT COUNT(*) FROM chat_participant cp
    WHERE cp.chat_id = c.id AND cp.left_at IS NULL) AS members,
    (SELECT COUNT(*) FROM message m
    WHERE m.chat_id = c.id
    AND m.created_at >= TIMESTAMPTZ '2026-12-03 12:00:00+00' - INTERVAL '30 days'
    AND m.message_type <> 'system') AS mess
FROM chat c
WHERE c.type <> 'private'
ORDER BY mess DESC
LIMIT 15;



-- Рекурсивное нахождение самых глубоких цепочек ответов на сообщения и вывод 
-- на последнего ответа с названием чата, автора, текста и длинны цепочки ответов
WITH RECURSIVE thread AS (
    SELECT id, chat_id, sender_id, content, 1 AS depth
    FROM message
    WHERE reply_to_message_id IS NULL
    UNION ALL
    SELECT m.id, m.chat_id, m.sender_id, m.content, t.depth + 1
    FROM message m
    JOIN thread t ON m.reply_to_message_id = t.id
)
SELECT CASE WHEN c.name IS NULL THEN 'Личный чат' ELSE c.name END AS chat,
       u.username AS author,
       t.depth,
       t.content
FROM thread t
JOIN chat c  ON c.id = t.chat_id
JOIN users u ON u.id = t.sender_id
WHERE t.depth = (SELECT MAX(depth) FROM thread)
ORDER BY chat, u.username;


-- Запрос выполняет поиск 10 чатов с самым большим количество загруженных в чат файлов
-- выводит количество загружек, считает количество имформации в мегабайтах и долю от общего количества чатов
SELECT c.name,
    COUNT(*) AS files_cnt,
    round(SUM(a.file_size) / 1048576.0, 2) AS total_mb,
    round(100.0 * SUM(a.file_size) / SUM(SUM(a.file_size)) OVER (), 1) AS share_pct
FROM message_attachment a
JOIN message m ON m.id = a.message_id
JOIN chat c ON c.id = m.chat_id
WHERE c.type <> 'private'
GROUP BY c.id, c.name
ORDER BY total_mb DESC
LIMIT 10;



-- Этот запрос находит пары пользователей, где пользователь заблокировал другого, но оба находятся
-- в обном общем чате и сколько в заблокированый пользователь отправил в чат сообщений после блокировки
-- ! тут дело в том что у нас в таблицах есть связи  blocker blocked и тут чаты отличаются
SELECT bl.username AS blocker,
    bd.username AS blocked,
    c.name      AS shared_chat,
    (SELECT COUNT(*)
    FROM message m
    WHERE m.chat_id = c.id
        AND m.sender_id = ub.blocked_id
        AND m.created_at > ub.blocked_at) AS messages_after_block
FROM user_block ub
JOIN chat_participant pa ON pa.user_id = ub.blocker_id AND pa.left_at IS NULL
JOIN chat_participant pb ON pb.chat_id = pa.chat_id
                        AND pb.user_id = ub.blocked_id
                        AND pb.left_at IS NULL
JOIN chat c   ON c.id = pa.chat_id
JOIN users bl ON bl.id = ub.blocker_id
JOIN users bd ON bd.id = ub.blocked_id
WHERE c.type <> 'private'
ORDER BY messages_after_block DESC, blocker, blocked, shared_chat;