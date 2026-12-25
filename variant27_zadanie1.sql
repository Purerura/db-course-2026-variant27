-- Вариант 27 Мастерская по ремонту обуви
-- Задание 1 Нормализация (1НФ -> 2НФ -> 3НФ -> BCNF)
-- СУБД: PostgreSQL 15+

-- 1. ИСХОДНАЯ ПЛОСКАЯ ТАБЛИЦА
-- По заданию варианта 27:
-- Клиент; Телефон; Обувь; Дефект; Материал; Работа; Цена; Мастер; Дата приёма
-- В исходной выгрузке "Материалы" и "Работы" могут содержать несколько значений

-- 2. ФУНКЦИОНАЛЬНЫЕ ЗАВИСИМОСТИ
-- client_id -> fio, phone
-- master_id -> fio
-- work_id -> name, base_price
-- material_id -> name
-- order_id -> client_id, shoe_desc, defect_desc, master_id, received_at
-- (order_id, work_id) -> applied_price
-- (order_id, material_id) -> qty_used

-- 3. ШАГИ НОРМАЛИЗАЦИИ
-- 1НФ: убираем повторяющиеся значения в полях "Материал" и "Работа"
-- (если в заявке несколько позиций), разбивая их на отдельные строки с ключом
-- заявки и позиции

-- 2НФ: убираем частичные зависимости от составного ключа — атрибуты заявки
-- выносим в orders, а работы и материалы — в таблицы order_works и
-- order_materials с составными ключами (order_id, work_id) и (order_id, material_id)

-- 3НФ: убираем транзитивные зависимости - данные клиента выносим в clients,
-- мастера в masters, а справочники работ и материалов в works и materials

-- BCNF: для каждой нетривиальной ФЗ детерминант является ключом (или кандидатом
--       в ключи)

-- 4. ДОПУЩЕНИЯ
-- - Для идентификации заявок добавлен ключ order_id
-- - У клиента один основной контактный телефон (уникальный)
-- - Заявка закрепляется за одним мастером и имеет одну дату приёма
-- - В одной заявке может быть несколько работ и материалов без дублирования позиций
-- - Цена работы фиксируется в заявке на момент оформления (applied_price)
-- - Для материалов учитывается расход (qty_used); названия работ и материалов уникальны
-- - Обувь хранится текстовым описанием в заявке (shoe_desc)

CREATE SCHEMA IF NOT EXISTS n1_shoe_repair;
SET search_path TO n1_shoe_repair, public;

CREATE TABLE clients (
    client_id  BIGSERIAL PRIMARY KEY,
    fio        VARCHAR(150) NOT NULL,
    phone      VARCHAR(32)  NOT NULL UNIQUE
);

COMMENT ON TABLE clients IS 'Клиенты мастерской';

CREATE TABLE masters (
    master_id  BIGSERIAL PRIMARY KEY,
    fio        VARCHAR(150) NOT NULL
);

COMMENT ON TABLE masters IS 'Мастера по ремонту обуви';

CREATE TABLE works (
    work_id    BIGSERIAL PRIMARY KEY,
    name       VARCHAR(150) NOT NULL UNIQUE,
    base_price NUMERIC(12,2) NOT NULL CHECK (base_price >= 0)
);

COMMENT ON TABLE works IS 'Виды работ и базовая стоимость';

CREATE TABLE materials (
    material_id BIGSERIAL PRIMARY KEY,
    name        VARCHAR(150) NOT NULL UNIQUE
);

COMMENT ON TABLE materials IS 'Материалы для ремонта';

CREATE TABLE orders (
    order_id    BIGSERIAL PRIMARY KEY,
    client_id   BIGINT NOT NULL REFERENCES clients(client_id),
    master_id   BIGINT NOT NULL REFERENCES masters(master_id),
    shoe_desc   VARCHAR(200) NOT NULL,
    defect_desc TEXT NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

COMMENT ON TABLE orders IS 'Заявки на ремонт';

CREATE TABLE order_works (
    order_id      BIGINT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    work_id       BIGINT NOT NULL REFERENCES works(work_id),
    applied_price NUMERIC(12,2) NOT NULL CHECK (applied_price >= 0),
    PRIMARY KEY (order_id, work_id)
);

COMMENT ON TABLE order_works IS 'Связь многие-ко-многим: работы в заявке и зафиксированная цена';

CREATE TABLE order_materials (
    order_id    BIGINT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    material_id BIGINT NOT NULL REFERENCES materials(material_id),
    qty_used    NUMERIC(12,3) NOT NULL CHECK (qty_used > 0),
    PRIMARY KEY (order_id, material_id)
);

COMMENT ON TABLE order_materials IS 'Связь многие-ко-многим: материалы, использованные в заявке';