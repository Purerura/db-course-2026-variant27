-- Вариант 27. Задание 4. Миграция n2_shoe_repair: учёт износа инструмента
-- СУБД: PostgreSQL 15+

-- DIFF «БЫЛО»: выполнить отдельно ДО миграции
SELECT 'table' AS kind, table_name::text AS name, NULL::text AS details
  FROM information_schema.tables
 WHERE table_schema = 'n2_shoe_repair' AND table_name IN ('tools', 'order_tool_wear')
UNION ALL
SELECT 'column', column_name::text, data_type::text || ', nullable=' || is_nullable::text
  FROM information_schema.columns
 WHERE table_schema = 'n2_shoe_repair' AND table_name = 'order_works' AND column_name = 'requires_tool'
UNION ALL
SELECT 'column', column_name::text, 'nullable=' || is_nullable::text
  FROM information_schema.columns
 WHERE table_schema = 'n2_shoe_repair' AND table_name = 'order_tool_wear' AND column_name = 'work_id'
UNION ALL
SELECT 'trigger', trigger_name::text, event_object_table::text
  FROM information_schema.triggers
 WHERE trigger_schema = 'n2_shoe_repair' AND trigger_name = 'trg_order_tool_wear_insert'
UNION ALL
SELECT 'view', table_name::text, NULL::text
  FROM information_schema.views
 WHERE table_schema = 'n2_shoe_repair' AND table_name = 'v_tool_wear_report';

BEGIN;

SET LOCAL search_path TO n2_shoe_repair, public;

-- 1. ALTER TABLE над существующей таблицей задания 2
ALTER TABLE order_works
    ADD COLUMN IF NOT EXISTS requires_tool BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. Справочник инструментов
CREATE TABLE IF NOT EXISTS tools (
    tool_id            BIGSERIAL PRIMARY KEY,
    code               VARCHAR(40)   NOT NULL UNIQUE,
    name               VARCHAR(150)  NOT NULL,
    service_life_units NUMERIC(12,3) NOT NULL CHECK (service_life_units > 0),
    wear_units         NUMERIC(12,3) NOT NULL DEFAULT 0 CHECK (wear_units >= 0),
    alert_threshold    NUMERIC(5,2)  NOT NULL DEFAULT 85.00
                       CHECK (alert_threshold > 0 AND alert_threshold <= 100),
    status             VARCHAR(24)   NOT NULL DEFAULT 'active'
                       CHECK (status IN ('active', 'maintenance', 'retired')),
    last_serviced_at   TIMESTAMPTZ,
    created_at         TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);

-- 3. Журнал износа
CREATE TABLE IF NOT EXISTS order_tool_wear (
    wear_id     BIGSERIAL PRIMARY KEY,
    order_id    BIGINT        NOT NULL,
    work_id     BIGINT        NOT NULL,
    tool_id     BIGINT        NOT NULL REFERENCES tools(tool_id),
    used_units  NUMERIC(12,3) NOT NULL CHECK (used_units > 0),
    recorded_at TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    notes       TEXT,
    FOREIGN KEY (order_id, work_id)
        REFERENCES order_works(order_id, work_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_order_tool_wear_tool_id  ON order_tool_wear (tool_id);
CREATE INDEX IF NOT EXISTS idx_order_tool_wear_order_id ON order_tool_wear (order_id);

-- 4. Триггер начисления износа (только для работ с requires_tool = TRUE)
CREATE OR REPLACE FUNCTION fn_apply_tool_wear()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = n2_shoe_repair, public
AS $$
DECLARE
    v_requires BOOLEAN;
BEGIN
    SELECT requires_tool INTO v_requires
      FROM order_works
     WHERE order_id = NEW.order_id AND work_id = NEW.work_id;

    IF NOT FOUND OR v_requires IS NOT TRUE THEN
        RAISE EXCEPTION 'Для этой работы учёт инструмента не требуется (requires_tool = FALSE)';
    END IF;

    UPDATE tools
       SET wear_units = wear_units + NEW.used_units,
           status = CASE
               WHEN status = 'retired' THEN status
               WHEN ((wear_units + NEW.used_units) / NULLIF(service_life_units, 0)) * 100.0 >= alert_threshold
                   THEN 'maintenance'
               ELSE status
           END
     WHERE tool_id = NEW.tool_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Инструмент % не найден', NEW.tool_id;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_order_tool_wear_insert ON order_tool_wear;

CREATE TRIGGER trg_order_tool_wear_insert
AFTER INSERT ON order_tool_wear
FOR EACH ROW
EXECUTE FUNCTION fn_apply_tool_wear();

-- 5. Отчёт по износу инструментов
CREATE OR REPLACE VIEW v_tool_wear_report AS
SELECT t.tool_id,
       t.code,
       t.name AS tool_name,
       t.status,
       t.service_life_units,
       t.wear_units,
       ROUND((t.wear_units / NULLIF(t.service_life_units, 0)) * 100.0, 2)::NUMERIC(6,2) AS wear_percent,
       t.alert_threshold,
       GREATEST(t.service_life_units - t.wear_units, 0)::NUMERIC(12,3) AS remaining_units,
       (((t.wear_units / NULLIF(t.service_life_units, 0)) * 100.0 >= t.alert_threshold)
        OR t.status <> 'active') AS requires_attention,
       t.last_serviced_at
  FROM tools t
 ORDER BY wear_percent DESC NULLS LAST, t.name ASC;

COMMIT;

-- DIFF «СТАЛО»: выполнить отдельно ПОСЛЕ COMMIT (тот же запрос, что и блок «БЫЛО»)
SELECT 'table' AS kind, table_name::text AS name, NULL::text AS details
  FROM information_schema.tables
 WHERE table_schema = 'n2_shoe_repair' AND table_name IN ('tools', 'order_tool_wear')
UNION ALL
SELECT 'column', column_name::text, data_type::text || ', nullable=' || is_nullable::text
  FROM information_schema.columns
 WHERE table_schema = 'n2_shoe_repair' AND table_name = 'order_works' AND column_name = 'requires_tool'
UNION ALL
SELECT 'column', column_name::text, 'nullable=' || is_nullable::text
  FROM information_schema.columns
 WHERE table_schema = 'n2_shoe_repair' AND table_name = 'order_tool_wear' AND column_name = 'work_id'
UNION ALL
SELECT 'trigger', trigger_name::text, event_object_table::text
  FROM information_schema.triggers
 WHERE trigger_schema = 'n2_shoe_repair' AND trigger_name = 'trg_order_tool_wear_insert'
UNION ALL
SELECT 'view', table_name::text, NULL::text
  FROM information_schema.views
 WHERE table_schema = 'n2_shoe_repair' AND table_name = 'v_tool_wear_report';