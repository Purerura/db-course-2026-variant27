-- Задание 2
DROP TABLE IF EXISTS bookings;
DROP TABLE IF EXISTS seats;
DROP TABLE IF EXISTS events;
CREATE TABLE events (
 id INT PRIMARY KEY,
 title VARCHAR(100) NOT NULL
);
CREATE TABLE seats (
 id INT PRIMARY KEY,
 event_id INT NOT NULL,
 seat_label VARCHAR(20) NOT NULL,
 FOREIGN KEY (event_id) REFERENCES events(id)
);
CREATE TABLE bookings (
 id INT PRIMARY KEY,
 seat_id INT NOT NULL,
 price NUMERIC(10, 2) NOT NULL,
 status VARCHAR(20) NOT NULL,
 FOREIGN KEY (seat_id) REFERENCES seats(id)
);
INSERT INTO events (id, title) VALUES
 (1, 'Concert'),
 (2, 'Cinema');
INSERT INTO seats (id, event_id, seat_label) VALUES
 (1, 1, 'A1'),
 (2, 1, 'A2'),
 (3, 2, 'B1');
INSERT INTO bookings (id, seat_id, price, status) VALUES
 (1, 1, 1500.00, 'paid'),
 (2, 2, 2000.00, 'paid'),
 (3, 3, 700.00, 'cancelled');
WITH event_sales AS (
 SELECT
 e.id AS event_id,
 e.title,
 s.id AS seat_id,
 s.seat_label,
 b.price
 FROM bookings b
 JOIN seats s ON s.id = b.seat_id
 JOIN events e ON e.id = s.event_id
 WHERE b.status = 'paid'
)
SELECT
 event_id,
 title,
 seat_label,
 price,
 SUM(price) OVER (PARTITION BY event_id) AS event_total,
 DENSE_RANK() OVER (PARTITION BY event_id ORDER BY price DESC) AS price_rank
FROM event_sales
ORDER BY event_id, price_rank, seat_label;
