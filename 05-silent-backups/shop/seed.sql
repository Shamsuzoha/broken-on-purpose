-- The shop database as it was three weeks ago.
CREATE TABLE orders (
    id          INTEGER PRIMARY KEY,
    customer    TEXT NOT NULL,
    product     TEXT NOT NULL,
    total_cents INTEGER NOT NULL,
    created_at  TEXT NOT NULL
);

INSERT INTO orders (customer, product, total_cents, created_at) VALUES
    ('amira@example.com',  'Green tea 100 g',  850, datetime('now', '-40 days')),
    ('jonas@example.com',  'Teapot, cast iron', 4200, datetime('now', '-37 days')),
    ('leila@example.com',  'Oolong 50 g',       990, datetime('now', '-33 days')),
    ('tomas@example.com',  'Gift box',         2600, datetime('now', '-29 days')),
    ('amira@example.com',  'Strainer',          650, datetime('now', '-26 days')),
    ('nadia@example.com',  'Black tea 250 g',  1400, datetime('now', '-23 days')),
    ('pavel@example.com',  'Green tea 100 g',   850, datetime('now', '-22 days'));
