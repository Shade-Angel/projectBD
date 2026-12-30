SET search_path TO web_chat;


DROP TRIGGER IF EXISTS tr_check_message ON message;
-- Триггер провреяет перед отправкой сообщение если оно соответсвует критериям
CREATE OR REPLACE FUNCTION check_message()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE 
    h_joinded TIMESTAMPTZ;
    h_left TIMESTAMPTZ;
    h_reply_chat UUID;
BEGIN
    IF NEW.message_type <> 'system' THEN
        SELECT cp.joined_at, cp.left_at INTO h_joinded, h_left
        FROM chat_participant cp
        WHERE cp.chat_id = NEW.chat_id
            AND cp.user_id = NEW.sender_id;

        IF h_joinded IS NULL THEN
            RAISE EXCEPTION 'Пользоветеля нет в чате';
        ELSIF NEW.created_at < h_joinded OR (h_left IS NOT NULL) THEN
            RAISE EXCEPTION 'Пользователя ещё не было в чате или он вышел';
        END IF;

        IF modering(NEW.chat_id, NEW.sender_id, NEW.created_at) THEN
            RAISE EXCEPTION 'У пользователя нет прав';
        END IF;
    END IF;

    IF NEW.reply_to_message_id IS NOT NULL THEN
        SELECT m.chat_id INTO h_reply_chat
        FROM message m 
        WHERE m.id = NEW.reply_to_message_id;

        if h_reply_chat IS DISTINCT FROM NEW.chat_id THEN
            RAISE EXCEPTION 'Сообщение находится в другом чате';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER tr_check_message
BEFORE INSERT
ON message
FOR EACH ROW
EXECUTE FUNCTION check_message();



DROP TRIGGER IF EXISTS tr_update_history ON message;

-- Триггер сохраняет старую версую при иззменнеие собщения
CREATE OR REPLACE FUNCTION history()
RETURNS TRIGGER 
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.content IS DISTINCT FROM OLD.content THEN
        INSERT INTO message_edit_history (id, message_id, old_content, edited_at)
        VALUES (gen_random_uuid(), OLD.id, OLD.content, CURRENT_TIMESTAMP);
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER tr_update_history
AFTER UPDATE ON message
FOR EACH ROW
EXECUTE FUNCTION history();





-- Триггер запрещает изменять сообщения стареу 7 дней 
DROP TRIGGER IF EXISTS tr_no_edit_message ON message;

CREATE OR REPLACE FUNCTION no_edit_message()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.created_at < CURRENT_TIMESTAMP - INTERVAL '7 days' THEN
        RAISE EXCEPTION 'Нельзя редактировать сообщения после 7 дней %', OLD.id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER tr_no_edit_message
BEFORE UPDATE ON message
FOR EACH ROW
EXECUTE FUNCTION no_edit_message();



-- Пример 1: пишет пользователь, которого нет в чате (случайный UUID).
-- Ожидается ошибка: Пользоветеля нет в чате
BEGIN;
INSERT INTO message (id, chat_id, sender_id, content)
SELECT gen_random_uuid(), chat_id, gen_random_uuid(), 'Привет'
FROM chat_participant
LIMIT 1;
ROLLBACK;


-- Пример 2: создаём сообщение и меняем его текст.
-- Ожидается: в истории появился «Старый текст»
BEGIN;
INSERT INTO message (id, chat_id, sender_id, content)
SELECT '11111111-1111-1111-1111-111111111111', chat_id, user_id, 'Старый текст'
FROM chat_participant
WHERE left_at IS NULL AND joined_at <= NOW()
  AND NOT modering(chat_id, user_id, NOW())
LIMIT 1;

UPDATE message SET content = 'Новый текст'
WHERE id = '11111111-1111-1111-1111-111111111111';

SELECT old_content FROM message_edit_history
WHERE message_id = '11111111-1111-1111-1111-111111111111';
ROLLBACK;


-- Пример 3: меняем сообщение старше 7 дней.
-- Ожидается ошибка: Нельзя редактировать сообщения после 7 дней 
BEGIN;
UPDATE message SET content = 'Новый текст'
WHERE id = (SELECT id FROM message
            WHERE created_at < NOW() - INTERVAL '7 days'
            LIMIT 1);
ROLLBACK;
