-- Orders taken since then.
INSERT INTO orders (customer, product, total_cents, created_at) VALUES
    ('jonas@example.com',  'Oolong 50 g',       990, datetime('now', '-19 days')),
    ('sofia@example.com',  'Teapot, glass',    3100, datetime('now', '-16 days')),
    ('leila@example.com',  'Gift box',         2600, datetime('now', '-12 days')),
    ('karim@example.com',  'Black tea 250 g',  1400, datetime('now', '-9 days')),
    ('nadia@example.com',  'Strainer',          650, datetime('now', '-6 days')),
    ('tomas@example.com',  'Green tea 100 g',   850, datetime('now', '-4 days')),
    ('karim@example.com',  'Teapot, glass',    3100, datetime('now', '-3 days')),
    ('sofia@example.com',  'Oolong 50 g',       990, datetime('now', '-2 days')),
    ('amira@example.com',  'Gift box',         2600, datetime('now', '-1 days')),
    ('pavel@example.com',  'Teapot, cast iron', 4200, datetime('now', '-1 days'));

-- Order 14 is the one that was deleted by mistake yesterday.
DELETE FROM orders WHERE id = 14 AND customer = 'karim@example.com';
