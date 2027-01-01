-- Customers can add a note to an order that is a gift.
ALTER TABLE orders ADD COLUMN gift_note text;
