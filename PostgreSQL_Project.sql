-- Use the default public schema
-- DROP old objects 
DROP TABLE IF EXISTS purchases CASCADE;
DROP TABLE IF EXISTS movies_revenues CASCADE;
DROP TABLE IF EXISTS movies CASCADE;
DROP TABLE IF EXISTS directors CASCADE;
DROP TABLE IF EXISTS customers CASCADE;

-- Core tables
CREATE TABLE directors (
  director_id   SERIAL PRIMARY KEY,
  first_name    TEXT NOT NULL,
  last_name     TEXT NOT NULL,
  country       TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE movies (
  movie_id      SERIAL PRIMARY KEY,
  title         TEXT NOT NULL,
  release_year  INT  CHECK (release_year >= 1888),
  director_id   INT  NOT NULL REFERENCES directors(director_id) ON DELETE CASCADE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE movies_revenues (
  movie_id                INT PRIMARY KEY REFERENCES movies(movie_id) ON DELETE CASCADE,
  revenues_domestic       NUMERIC(14,2),
  revenues_international  NUMERIC(14,2),
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE customers (
  customer_id   SERIAL PRIMARY KEY,
  full_name     TEXT NOT NULL,
  email         TEXT UNIQUE,
  city          TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE purchases (
  purchase_id   SERIAL PRIMARY KEY,
  customer_id   INT NOT NULL REFERENCES customers(customer_id),
  movie_id      INT NOT NULL REFERENCES movies(movie_id),
  price         NUMERIC(10,2) NOT NULL CHECK (price >= 0),
  purchased_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Directors
INSERT INTO directors (first_name, last_name, country) VALUES
('Diju','Sharon','India'),
('Christopher','Nolan','UK'),
('Quentin','Tarantino','USA'),
('Greta','Gerwig','USA');

-- Movies
INSERT INTO movies (title, release_year, director_id) VALUES
('Studies', 2011, 1),
('Inceptional antisemantic', 2010, 1),
('Inter', 2014, 1),
('Dunkirk 2', 2017, 1),
('Pulp Fictional', 1994, 2),
('Once Upon a Time in Hollywood', 2019, 2),
('Barbie', 2023, 3);

--Revenues
INSERT INTO movies_revenues (movie_id, revenues_domestic, revenues_international) VALUES
(1, 292580000, 532950000),
(2, 188000000, 489000000),
(3, 190000000, 337000000),
(4, 107900000, 120900000),
(5, 142500000, 239800000),
(6, 636200000, 813300000),
(7, 123404000, 765700000);

--Customers
INSERT INTO customers (full_name, email, city) VALUES
('Diju Sharon', 'diju.sharon123@example.com', 'Chennai'),
('Asha Varma','asha@example.com','Chennai'),
('Rahul Menon','rahul@example.com','Bengaluru'),
('Fatima','meera@example.com','Dubai');


--Purchases
INSERT INTO purchases (customer_id, movie_id, price, purchased_at) VALUES
(1, 1, 9.99, now() - interval '10 days'),
(1, 6, 14.99, now() - interval '12 days'),
(2, 4, 7.99,  now() - interval '15 days'),
(3, 2, 8.99,  now() - interval '11 day');

--Read
SELECT * FROM movies WHERE release_year >= 2010 ORDER BY release_year;

--Create
INSERT INTO movies (title, release_year, director_id) VALUES ('Tenet', 2020, 1) RETURNING *;

--Update
UPDATE movies SET title = 'Tenet (2020)' WHERE title = 'Tenet' RETURNING *;

--Delete
DELETE FROM movies WHERE title = 'Tenet (2020)' RETURNING *;

--Movie and Director
SELECT m.title, m.release_year, d.first_name || ' ' || d.last_name AS director
FROM movies m
JOIN directors d ON d.director_id = m.director_id
ORDER BY m.release_year;

-- Customer purchases with movie & director
SELECT p.purchase_id, p.purchased_at, c.full_name, m.title, d.last_name AS director, p.price
FROM purchases p
JOIN customers c ON c.customer_id = p.customer_id
JOIN movies m    ON m.movie_id = p.movie_id
JOIN directors d ON d.director_id = m.director_id
ORDER BY p.purchased_at DESC;

--Total revenue per director
WITH cte AS (
  SELECT d.director_id,
         SUM(COALESCE(r.revenues_domestic,0) + COALESCE(r.revenues_international,0)) AS total_revenues
  FROM directors d
  JOIN movies m ON m.director_id = d.director_id
  JOIN movies_revenues r ON r.movie_id = m.movie_id
  GROUP BY d.director_id
)
SELECT d.director_id, d.first_name, d.last_name, cte.total_revenues
FROM cte
JOIN directors d ON d.director_id = cte.director_id
ORDER BY total_revenues DESC;

--Subtotals & grand total by country
SELECT d.country,
       d.last_name AS director,
       SUM(COALESCE(r.revenues_domestic,0) + COALESCE(r.revenues_international,0)) AS total_rev
FROM directors d
JOIN movies m ON m.director_id = d.director_id
JOIN movies_revenues r ON r.movie_id = m.movie_id
GROUP BY ROLLUP (d.country, d.last_name)
ORDER BY d.country NULLS LAST, director NULLS LAST;

-- Window: rank directors by worldwide revenue
SELECT d.first_name || ' ' || d.last_name AS director,
       SUM(COALESCE(r.revenues_domestic,0) + COALESCE(r.revenues_international,0)) AS ww_rev,
       RANK() OVER (ORDER BY SUM(COALESCE(r.revenues_domestic,0)+COALESCE(r.revenues_international,0)) DESC) AS rev_rank
FROM directors d
JOIN movies m ON m.director_id = d.director_id
JOIN movies_revenues r ON r.movie_id = m.movie_id
GROUP BY 1
ORDER BY rev_rank;


-- View: customer lifetime spend
DROP VIEW IF EXISTS v_customer_spend;
CREATE VIEW v_customer_spend AS
SELECT c.customer_id, c.full_name, SUM(p.price) AS total_spend, COUNT(*) AS purchases
FROM customers c
LEFT JOIN purchases p ON p.customer_id = c.customer_id
GROUP BY c.customer_id, c.full_name;

SELECT * FROM v_customer_spend ORDER BY total_spend DESC;

-- Materialized view: expensive to compute dashboards 
DROP MATERIALIZED VIEW IF EXISTS mv_director_worldwide_revenue;
CREATE MATERIALIZED VIEW mv_director_worldwide_revenue AS
SELECT d.director_id, d.first_name, d.last_name,
       SUM(COALESCE(r.revenues_domestic,0) + COALESCE(r.revenues_international,0)) AS ww_rev
FROM directors d
JOIN movies m ON m.director_id = d.director_id
JOIN movies_revenues r ON r.movie_id = m.movie_id
GROUP BY d.director_id, d.first_name, d.last_name;

-- Use it
SELECT * FROM mv_director_worldwide_revenue ORDER BY ww_rev DESC;

--checking indexes

CREATE INDEX IF NOT EXISTS idx_movies_director ON movies(director_id);
CREATE INDEX IF NOT EXISTS idx_purchases_customer ON purchases(customer_id);

--Function to upsert revenue for a movie
DROP FUNCTION IF EXISTS upsert_movie_revenue(int, numeric, numeric);
CREATE OR REPLACE FUNCTION upsert_movie_revenue(p_movie_id INT, p_dom NUMERIC, p_int NUMERIC)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO movies_revenues (movie_id, revenues_domestic, revenues_international)
  VALUES (p_movie_id, p_dom, p_int)
  ON CONFLICT (movie_id)
  DO UPDATE SET revenues_domestic = EXCLUDED.revenues_domestic,
                revenues_international = EXCLUDED.revenues_international,
                updated_at = now();
END;
$$;

SELECT upsert_movie_revenue(1, 300000000, 540000000);

--Stored Procedure
CREATE OR REPLACE PROCEDURE add_revenue(p_movie_id INT, p_dom NUMERIC, p_int NUMERIC)
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO movies_revenues (movie_id, revenues_domestic, revenues_international)
  VALUES (p_movie_id, p_dom, p_int)
  ON CONFLICT (movie_id)
  DO UPDATE
  SET revenues_domestic      = EXCLUDED.revenues_domestic,
      revenues_international = EXCLUDED.revenues_international,
      updated_at             = now();
END;
$$;

CALL add_revenue(1, 300000000, 540000000);

--Procedure showing subtransaction control via EXCEPTION block
CREATE OR REPLACE PROCEDURE demo_customer_insert()
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO customers(full_name, email, city)
  VALUES ('User1', 'user1@example.com', 'Chennai');

  BEGIN
    INSERT INTO customers(full_name, email, city)
    VALUES ('User2', 'user1@example.com', 'Delhi');
  EXCEPTION
    WHEN unique_violation THEN
      RAISE NOTICE 'Duplicate email.Continue.';
  END;
END;
$$;

CALL demo_customer_insert();

--Admin procedure to refresh MV and analyze
CREATE OR REPLACE PROCEDURE refresh_mv_and_analyze()
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE NOTICE 'Refreshing mv_director_worldwide_revenue...';
  REFRESH MATERIALIZED VIEW CONCURRENTLY mv_director_worldwide_revenue; 
  RAISE NOTICE 'Analyzing schema public...';
  ANALYZE;
END;
$$;

CALL refresh_mv_and_analyze();

-- Trigger function to keep updated_at current
DROP FUNCTION IF EXISTS set_updated_at() CASCADE;
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

-- Attach to tables that have updated_at column
DROP TRIGGER IF EXISTS trg_directors_updated_at ON directors;
CREATE TRIGGER trg_directors_updated_at
BEFORE UPDATE ON directors
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

DROP TRIGGER IF EXISTS trg_movies_updated_at ON movies;
CREATE TRIGGER trg_movies_updated_at
BEFORE UPDATE ON movies
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

DROP TRIGGER IF EXISTS trg_movies_rev_updated_at ON movies_revenues;
CREATE TRIGGER trg_movies_rev_updated_at
BEFORE UPDATE ON movies_revenues
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

DROP TRIGGER IF EXISTS trg_customers_updated_at ON customers;
CREATE TRIGGER trg_customers_updated_at
BEFORE UPDATE ON customers
FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- Keep stats fresh
ANALYZE;

--See stats the planner uses
SELECT tablename, attname, n_distinct, null_frac, correlation
FROM pg_stats
WHERE schemaname = 'public';

--Inspect a plan
EXPLAIN ANALYZE
SELECT *
FROM purchases p
JOIN customers c ON c.customer_id = p.customer_id
WHERE c.city = 'Chennai';

COMMIT;



