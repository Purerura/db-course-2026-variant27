-- Вариант 27 Мастерская по ремонту обуви
-- Задание 2 Расширенная схема
-- СУБД: PostgreSQL 15+

CREATE SCHEMA IF NOT EXISTS n2_shoe_repair;
SET search_path TO n2_shoe_repair, public;

-- 1. Справочники и участники процесса
CREATE TABLE clients (
    client_id    BIGSERIAL PRIMARY KEY,
    fio          VARCHAR(150) NOT NULL,
    phone        VARCHAR(32)  NOT NULL UNIQUE,
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE TABLE masters (
    master_id    BIGSERIAL PRIMARY KEY,
    fio          VARCHAR(150) NOT NULL,
    phone        VARCHAR(32)  UNIQUE,
    is_active    BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE TABLE shoe_categories (
    category_id  BIGSERIAL PRIMARY KEY,
    name         VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE suppliers (
    supplier_id  BIGSERIAL PRIMARY KEY,
    name         VARCHAR(150) NOT NULL UNIQUE,
    phone        VARCHAR(32)
);

CREATE TABLE order_statuses (
    status_id    SMALLSERIAL PRIMARY KEY,
    code         VARCHAR(40)  NOT NULL UNIQUE,
    name         VARCHAR(100) NOT NULL UNIQUE,
    is_final     BOOLEAN      NOT NULL DEFAULT FALSE
);

CREATE TABLE discounts (
    discount_id  BIGSERIAL PRIMARY KEY,
    name         VARCHAR(100) NOT NULL UNIQUE,
    percent_off  NUMERIC(5,2) NOT NULL CHECK (percent_off >= 0 AND percent_off <= 100),
    is_active    BOOLEAN      NOT NULL DEFAULT TRUE
);

CREATE TABLE works (
    work_id      BIGSERIAL PRIMARY KEY,
    name         VARCHAR(150)  NOT NULL UNIQUE,
    base_price   NUMERIC(12,2) NOT NULL CHECK (base_price >= 0)
);

CREATE TABLE materials (
    material_id  BIGSERIAL PRIMARY KEY,
    name         VARCHAR(150)  NOT NULL UNIQUE,
    unit         VARCHAR(20)   NOT NULL DEFAULT 'шт'
);

-- 2. Склад материалов и поставки
CREATE TABLE stock_batches (
    batch_id       BIGSERIAL PRIMARY KEY,
    material_id    BIGINT        NOT NULL REFERENCES materials(material_id),
    supplier_id    BIGINT        NOT NULL REFERENCES suppliers(supplier_id),
    received_at    TIMESTAMPTZ   NOT NULL DEFAULT now(),
    unit_cost      NUMERIC(12,2) NOT NULL CHECK (unit_cost >= 0),
    qty_received   NUMERIC(12,3) NOT NULL CHECK (qty_received > 0),
    qty_remaining  NUMERIC(12,3) NOT NULL CHECK (qty_remaining >= 0 AND qty_remaining <= qty_received)
);

-- 3. Заявки, позиции, история статусов, оплаты и гарантии
CREATE TABLE orders (
    order_id          BIGSERIAL PRIMARY KEY,
    client_id         BIGINT        NOT NULL REFERENCES clients(client_id),
    master_id         BIGINT        NOT NULL REFERENCES masters(master_id),
    category_id       BIGINT        NOT NULL REFERENCES shoe_categories(category_id),
    status_id         SMALLINT      NOT NULL REFERENCES order_statuses(status_id),
    discount_id       BIGINT        REFERENCES discounts(discount_id),
    shoe_desc         VARCHAR(200)  NOT NULL,
    defect_desc       TEXT          NOT NULL,
    internal_comment  TEXT,
    received_at       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    issued_at         TIMESTAMPTZ,
    CHECK (issued_at IS NULL OR issued_at >= received_at)
);

CREATE TABLE order_works (
    order_id       BIGINT        NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    work_id        BIGINT        NOT NULL REFERENCES works(work_id),
    applied_price  NUMERIC(12,2) NOT NULL CHECK (applied_price >= 0),
    PRIMARY KEY (order_id, work_id)
);

CREATE TABLE order_materials (
    order_id       BIGINT        NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    material_id    BIGINT        NOT NULL REFERENCES materials(material_id),
    batch_id       BIGINT        REFERENCES stock_batches(batch_id),
    qty_used       NUMERIC(12,3) NOT NULL CHECK (qty_used > 0),
    stock_deducted BOOLEAN       NOT NULL DEFAULT FALSE,
    PRIMARY KEY (order_id, material_id)
);

CREATE TABLE order_status_history (
    history_id   BIGSERIAL PRIMARY KEY,
    order_id     BIGINT      NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    old_status_id SMALLINT   REFERENCES order_statuses(status_id),
    new_status_id SMALLINT   NOT NULL REFERENCES order_statuses(status_id),
    changed_by   VARCHAR(100) NOT NULL DEFAULT current_user,
    changed_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    note         TEXT
);

CREATE TABLE payments (
    payment_id   BIGSERIAL PRIMARY KEY,
    order_id     BIGINT        NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    amount       NUMERIC(12,2) NOT NULL CHECK (amount > 0),
    method       VARCHAR(30)   NOT NULL CHECK (method IN ('cash', 'card', 'transfer')),
    paid_at      TIMESTAMPTZ   NOT NULL DEFAULT now()
);

CREATE TABLE warranties (
    warranty_id  BIGSERIAL PRIMARY KEY,
    order_id     BIGINT      NOT NULL UNIQUE REFERENCES orders(order_id) ON DELETE CASCADE,
    valid_until  DATE        NOT NULL,
    terms_note   TEXT
);

-- 4. Индексы под FK и частые выборки
CREATE INDEX idx_orders_client_id ON orders(client_id);
CREATE INDEX idx_orders_master_id ON orders(master_id);
CREATE INDEX idx_orders_status_id ON orders(status_id);
CREATE INDEX idx_orders_received_at ON orders(received_at);
CREATE INDEX idx_stock_batches_material_id ON stock_batches(material_id);
CREATE INDEX idx_stock_batches_supplier_id ON stock_batches(supplier_id);
CREATE INDEX idx_order_works_work_id ON order_works(work_id);
CREATE INDEX idx_order_materials_material_id ON order_materials(material_id);
CREATE INDEX idx_order_status_history_order_id ON order_status_history(order_id);
CREATE INDEX idx_payments_order_id ON payments(order_id);