-- The shop's order history: 800,000 orders from about 400,000 customers.
-- Most customers ordered once or twice; 250 regulars order again and again.
CREATE TABLE orders (
    id          bigserial PRIMARY KEY,
    customer    text        NOT NULL,
    product     text        NOT NULL,
    total_cents integer     NOT NULL,
    created_at  timestamptz NOT NULL
);

INSERT INTO orders (customer, product, total_cents, created_at)
SELECT 'customer'
           || CASE WHEN n % 40 = 0 THEN n / 40 % 250 ELSE n * 7919 % 400000 END
           || '@example.com',
       (ARRAY['Green tea 100 g', 'Black tea 250 g', 'Oolong 50 g',
              'Teapot, cast iron', 'Strainer', 'Gift box'])[1 + (n % 6)::int],
       (500 + n * 104729 % 9000)::int,
       now() - n * interval '40 seconds'
  FROM generate_series(1::bigint, 800000) AS n;

CREATE INDEX orders_created_at ON orders (created_at);
ANALYZE orders;
