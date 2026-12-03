\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS lab;
CREATE TABLE IF NOT EXISTS lab.nf_6_seller (
 seller_id text PRIMARY KEY, seller_city text NOT NULL
);
CREATE TABLE IF NOT EXISTS lab.nf_6_shipment (
 shipment_id text PRIMARY KEY, order_id text NOT NULL,
 seller_id text NOT NULL REFERENCES lab.nf_6_seller(seller_id)
);
CREATE TABLE IF NOT EXISTS lab.nf_6_event (
 event_code text PRIMARY KEY, event_name text NOT NULL
);
CREATE TABLE IF NOT EXISTS lab.nf_6_attempt (
 shipment_id text REFERENCES lab.nf_6_shipment(shipment_id),
 attempt_no integer CHECK (attempt_no > 0), attempt_time timestamp NOT NULL,
 PRIMARY KEY (shipment_id, attempt_no)
);
CREATE TABLE IF NOT EXISTS lab.nf_6_attempt_event (
 shipment_id text, attempt_no integer,
 event_code text REFERENCES lab.nf_6_event(event_code),
 PRIMARY KEY (shipment_id, attempt_no, event_code),
 FOREIGN KEY (shipment_id, attempt_no) REFERENCES lab.nf_6_attempt(shipment_id, attempt_no)
);
-- Учебные данные: пять строк исходного отношения.
INSERT INTO lab.nf_6_seller VALUES ('demo_s1','Florianopolis'),('demo_s2','Joinville') ON CONFLICT DO NOTHING;
INSERT INTO lab.nf_6_shipment VALUES ('demo_sh1','demo_o1','demo_s1'),('demo_sh2','demo_o2','demo_s1'),('demo_sh3','demo_o3','demo_s2') ON CONFLICT DO NOTHING;
INSERT INTO lab.nf_6_event VALUES ('demo_sent','Sent'),('demo_done','Delivered') ON CONFLICT DO NOTHING;
INSERT INTO lab.nf_6_attempt VALUES ('demo_sh1',1,'2026-01-01 10:00'),('demo_sh1',2,'2026-01-02 10:00'),('demo_sh2',1,'2026-01-03 10:00'),('demo_sh3',1,'2026-01-04 10:00') ON CONFLICT DO NOTHING;
INSERT INTO lab.nf_6_attempt_event VALUES ('demo_sh1',1,'demo_sent'),('demo_sh1',1,'demo_done'),('demo_sh1',2,'demo_done'),('demo_sh2',1,'demo_sent'),('demo_sh3',1,'demo_done') ON CONFLICT DO NOTHING;
-- Восстановление исходного отношения соединением без потерь.
SELECT a.shipment_id,s.order_id,s.seller_id,v.seller_city,a.attempt_no,a.attempt_time,e.event_code,e.event_name
FROM lab.nf_6_attempt_event x JOIN lab.nf_6_attempt a USING(shipment_id,attempt_no)
JOIN lab.nf_6_shipment s USING(shipment_id) JOIN lab.nf_6_seller v USING(seller_id)
JOIN lab.nf_6_event e USING(event_code)
WHERE a.shipment_id IN ('demo_sh1','demo_sh2','demo_sh3') ORDER BY a.shipment_id,a.attempt_no,e.event_code;
-- Справочные значения хранятся один раз (PK обеспечивает уникальность).
SELECT v.seller_id,v.seller_city,count(*) AS shipments
FROM lab.nf_6_seller v JOIN lab.nf_6_shipment s USING(seller_id)
WHERE v.seller_id IN ('demo_s1','demo_s2') GROUP BY v.seller_id,v.seller_city ORDER BY v.seller_id;
SELECT e.event_code,e.event_name,count(*) AS uses FROM lab.nf_6_event e JOIN lab.nf_6_attempt_event x USING(event_code)
WHERE x.shipment_id IN ('demo_sh1','demo_sh2','demo_sh3') GROUP BY e.event_code,e.event_name ORDER BY e.event_code;
COMMIT;
