\set ON_ERROR_STOP on
BEGIN;
CREATE SCHEMA IF NOT EXISTS lab;
-- Одна строка на заказ, включая заказы без позиций.
CREATE OR REPLACE VIEW lab.v_order_summary AS
SELECT o.order_id,o.order_purchase_timestamp,c.customer_state,
 count(i.order_id) AS item_count,coalesce(sum(i.price+i.freight_value),0) AS total_amount
FROM olist.orders o JOIN olist.customers c USING(customer_id)
LEFT JOIN olist.order_items i USING(order_id)
GROUP BY o.order_id,o.order_purchase_timestamp,c.customer_state;
SELECT count(*) AS summary_rows FROM lab.v_order_summary;
CREATE MATERIALIZED VIEW IF NOT EXISTS lab.mv_monthly_state_sales AS
SELECT date_trunc('month',order_purchase_timestamp)::date AS month,customer_state,
 count(*) AS order_count,sum(total_amount) AS total_amount
FROM lab.v_order_summary GROUP BY 1,2;
REFRESH MATERIALIZED VIEW lab.mv_monthly_state_sales;
SELECT * FROM lab.mv_monthly_state_sales WHERE customer_state='SC' ORDER BY month LIMIT 5;
-- Аналитика: доля SC в месячном обороте всех штатов, три CTE.
WITH monthly AS (
 SELECT month,customer_state,total_amount FROM lab.mv_monthly_state_sales
), national AS (
 SELECT month,sum(total_amount) AS national_amount FROM monthly GROUP BY month
), shares AS (
 SELECT m.month,m.customer_state,m.total_amount,
 round((100*m.total_amount/nullif(n.national_amount,0))::numeric,2) AS share_pct
 FROM monthly m JOIN national n USING(month)
)
SELECT * FROM shares WHERE customer_state='SC' ORDER BY month LIMIT 5;
-- Иерархия BR -> штат -> до 20 наиболее популярных городов.
CREATE TABLE IF NOT EXISTS lab.geo_tree (
 node_id text PRIMARY KEY,parent_id text REFERENCES lab.geo_tree(node_id),
 node_type text NOT NULL CHECK(node_type IN ('country','state','city')),node_name text NOT NULL
);
INSERT INTO lab.geo_tree VALUES ('BR',NULL,'country','Brazil') ON CONFLICT DO NOTHING;
INSERT INTO lab.geo_tree
SELECT 'ST:'||customer_state,'BR','state',customer_state FROM olist.customers
WHERE customer_state IS NOT NULL GROUP BY customer_state ON CONFLICT DO NOTHING;
WITH ranked AS (
 SELECT customer_state,customer_city,row_number() OVER(PARTITION BY customer_state ORDER BY count(*) DESC,customer_city) AS rn
 FROM olist.customers WHERE customer_state IS NOT NULL AND customer_city IS NOT NULL GROUP BY customer_state,customer_city
)
INSERT INTO lab.geo_tree
SELECT 'CT:'||customer_state||':'||customer_city,'ST:'||customer_state,'city',customer_city FROM ranked WHERE rn<=20
ON CONFLICT DO NOTHING;
SELECT node_type,count(*) AS nodes FROM lab.geo_tree GROUP BY node_type ORDER BY node_type;
-- Поддерево SC. Массив хранит путь обхода.
WITH RECURSIVE tree AS (
 SELECT 0 AS depth,node_id,parent_id,node_name,ARRAY[node_id] AS path FROM lab.geo_tree WHERE node_id='ST:SC'
 UNION ALL
 SELECT t.depth+1,g.node_id,g.parent_id,g.node_name,t.path||g.node_id
 FROM tree t JOIN lab.geo_tree g ON g.parent_id=t.node_id
)
SELECT depth,node_id,array_to_string(path,' -> ') AS path,node_name FROM tree ORDER BY depth,node_id;
-- Обратный обход: выбираем первый по имени город SC.
WITH RECURSIVE chosen AS (
 SELECT * FROM lab.geo_tree WHERE parent_id='ST:SC' AND node_type='city' ORDER BY node_name,node_id LIMIT 1
), ancestors AS (
 SELECT 0 AS depth,node_id,parent_id,node_name,ARRAY[node_id] AS path FROM chosen
 UNION ALL
 SELECT a.depth+1,g.node_id,g.parent_id,g.node_name,a.path||g.node_id
 FROM ancestors a JOIN lab.geo_tree g ON g.node_id=a.parent_id
)
SELECT depth,node_id,array_to_string(path,' -> ') AS path,node_name FROM ancestors ORDER BY depth;
-- Число потомков каждого штата, не считая самого штата.
WITH RECURSIVE descendants AS (
 SELECT node_id AS state_id,node_id,0 AS depth,ARRAY[node_id] AS path FROM lab.geo_tree WHERE node_type='state'
 UNION ALL
 SELECT d.state_id,g.node_id,d.depth+1,d.path||g.node_id FROM descendants d JOIN lab.geo_tree g ON g.parent_id=d.node_id
)
SELECT state_id,count(*) FILTER(WHERE depth>0) AS descendant_count FROM descendants GROUP BY state_id ORDER BY state_id;
COMMIT;
