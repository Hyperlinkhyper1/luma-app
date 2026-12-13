ALTER TABLE products
  ADD COLUMN pack_amount DECIMAL(10,4) NULL AFTER unit,
  ADD COLUMN pack_unit VARCHAR(2) NULL AFTER pack_amount;
