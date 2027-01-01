-- The shop database before today's deploy.
CREATE TABLE orders (
    id          bigserial PRIMARY KEY,
    customer    text        NOT NULL,
    product     text        NOT NULL,
    total_cents integer     NOT NULL,
    created_at  timestamptz NOT NULL
);

INSERT INTO orders (customer, product, total_cents, created_at)
SELECT 'customer' || (n * 31 % 900) || '@example.com',
       (ARRAY['Green tea 100 g', 'Black tea 250 g', 'Oolong 50 g',
              'Teapot, cast iron', 'Strainer', 'Gift box'])[1 + n % 6],
       500 + (n * 977 % 9000),
       now() - n * interval '7 minutes'
  FROM generate_series(1, 5000) AS n;

-- One row for every weekly report that reached the accounting system.
CREATE TABLE report_runs (
    id          bigserial PRIMARY KEY,
    sent_orders integer     NOT NULL,
    sent_at     timestamptz NOT NULL DEFAULT now()
);

-- Which migrations this database has seen.
CREATE TABLE schema_migrations (
    version    text PRIMARY KEY,
    applied_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO schema_migrations (version) VALUES ('001_orders');
