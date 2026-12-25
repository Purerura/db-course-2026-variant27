-- Вариант 27 Мастерская по ремонту обуви
-- Задание 3 Триггеры, аудит и представления
-- СУБД: PostgreSQL 15+

SET search_path TO n2_shoe_repair, public;

-- 1. Списание материалов при выдаче заявки
CREATE OR REPLACE FUNCTION fn_deduct_order_materials()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_rec   RECORD;
    v_batch RECORD;
    v_need  NUMERIC(12,3);
    v_take  NUMERIC(12,3);
BEGIN
    IF NOT (OLD.issued_at IS NULL AND NEW.issued_at IS NOT NULL) THEN
        RETURN NEW;
    END IF;

    FOR v_rec IN
        SELECT om.order_id, om.material_id, om.batch_id, om.qty_used, m.name AS material_name
          FROM order_materials om
          JOIN materials m ON m.material_id = om.material_id
         WHERE om.order_id = NEW.order_id
           AND om.stock_deducted = FALSE
         FOR UPDATE OF om
    LOOP
        v_need := v_rec.qty_used;

        IF v_rec.batch_id IS NOT NULL THEN
            SELECT batch_id, qty_remaining INTO v_batch
              FROM stock_batches
             WHERE batch_id = v_rec.batch_id
               AND material_id = v_rec.material_id
             FOR UPDATE;

            IF NOT FOUND OR v_batch.qty_remaining < v_need THEN
                RAISE EXCEPTION 'Недостаточно остатка в партии % для материала "%" (нужно %, доступно %)',
                    v_rec.batch_id, v_rec.material_name, v_need,
                    COALESCE(v_batch.qty_remaining, 0);
            END IF;

            UPDATE stock_batches
               SET qty_remaining = qty_remaining - v_need
             WHERE batch_id = v_rec.batch_id;
        ELSE
            FOR v_batch IN
                SELECT batch_id, qty_remaining
                  FROM stock_batches
                 WHERE material_id = v_rec.material_id
                   AND qty_remaining > 0
                 ORDER BY received_at ASC, batch_id ASC
                 FOR UPDATE
            LOOP
                EXIT WHEN v_need <= 0;
                v_take := LEAST(v_batch.qty_remaining, v_need);

                UPDATE stock_batches
                   SET qty_remaining = qty_remaining - v_take
                 WHERE batch_id = v_batch.batch_id;

                v_need := v_need - v_take;
            END LOOP;

            IF v_need > 0 THEN
                RAISE EXCEPTION 'Недостаточно остатков на складе для материала "%" (не хватает %)',
                    v_rec.material_name, v_need;
            END IF;
        END IF;

        UPDATE order_materials
           SET stock_deducted = TRUE
         WHERE order_id = v_rec.order_id
           AND material_id = v_rec.material_id;
    END LOOP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_deduct_materials ON orders;

CREATE TRIGGER trg_orders_deduct_materials
AFTER UPDATE OF issued_at ON orders
FOR EACH ROW
EXECUTE FUNCTION fn_deduct_order_materials();

-- 2. Аудит смены статусов заявки
CREATE OR REPLACE FUNCTION fn_log_order_status()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status_id IS DISTINCT FROM OLD.status_id THEN
        INSERT INTO order_status_history (order_id, old_status_id, new_status_id, changed_by, changed_at)
        VALUES (NEW.order_id, OLD.status_id, NEW.status_id, current_user, now());
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_log_status ON orders;

CREATE TRIGGER trg_orders_log_status
AFTER UPDATE OF status_id ON orders
FOR EACH ROW
EXECUTE FUNCTION fn_log_order_status();

-- 3. Отчёт по выручке мастеров (с учётом скидки)
CREATE OR REPLACE VIEW v_report_master_revenue AS
WITH order_sums AS (
    SELECT o.order_id,
           o.master_id,
           COALESCE(SUM(ow.applied_price), 0) AS works_sum,
           COALESCE(d.percent_off, 0) AS discount_percent
      FROM orders o
      LEFT JOIN order_works ow ON ow.order_id = o.order_id
      LEFT JOIN discounts d ON d.discount_id = o.discount_id
     GROUP BY o.order_id, o.master_id, d.percent_off
),
order_paid AS (
    SELECT order_id, COALESCE(SUM(amount), 0) AS paid_sum
      FROM payments
     GROUP BY order_id
)
SELECT m.master_id,
       m.fio AS master_fio,
       COUNT(os.order_id) AS orders_count,
       COALESCE(SUM(os.works_sum), 0)::NUMERIC(12,2) AS works_revenue,
       COALESCE(SUM(ROUND(os.works_sum * (1 - os.discount_percent / 100.0), 2)), 0)::NUMERIC(12,2) AS discounted_revenue,
       COALESCE(SUM(op.paid_sum), 0)::NUMERIC(12,2) AS paid_revenue
  FROM masters m
  LEFT JOIN order_sums os ON os.master_id = m.master_id
  LEFT JOIN order_paid op ON op.order_id = os.order_id
 GROUP BY m.master_id, m.fio
 ORDER BY paid_revenue DESC, master_fio;

-- 4. Отчёт по выручке по видам работ
CREATE OR REPLACE VIEW v_report_work_revenue AS
SELECT w.work_id,
       w.name AS work_name,
       COUNT(ow.order_id) AS orders_count,
       COALESCE(SUM(ow.applied_price), 0)::NUMERIC(12,2) AS revenue
  FROM works w
  LEFT JOIN order_works ow ON ow.work_id = w.work_id
 GROUP BY w.work_id, w.name
 ORDER BY revenue DESC, work_name;

-- 5. Клиентская карточка: статус, список работ и сроки, без внутренних комментариев
CREATE OR REPLACE VIEW v_client_order_card AS
SELECT o.order_id,
       os.name AS status_name,
       o.received_at,
       o.issued_at,
       w.valid_until AS warranty_valid_until,
       (SELECT string_agg(wk.name, ', ' ORDER BY wk.name)
          FROM order_works ow
          JOIN works wk ON wk.work_id = ow.work_id
         WHERE ow.order_id = o.order_id) AS works_list
  FROM orders o
  JOIN order_statuses os ON os.status_id = o.status_id
  LEFT JOIN warranties w ON w.order_id = o.order_id;