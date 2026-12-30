-- Optional sample catalogue. Run after schema.sql.
INSERT INTO public.categories (name, slug, description) VALUES
  ('Furniture', 'furniture', 'Pieces for every room'),
  ('Lighting', 'lighting', 'Lamps and shades')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.products (name, slug, description, price, category_id, images, inventory_count, is_featured)
SELECT v.name, v.slug, v.description, v.price, c.id, ARRAY['/placeholder.jpg'], v.stock, true
FROM (VALUES
  ('Oak Side Table', 'oak-side-table', 'Solid oak with a natural finish.', 89.00, 'furniture', 12),
  ('Linen Armchair', 'linen-armchair', 'Deep seat with a washable cover.', 349.00, 'furniture', 5),
  ('Ceramic Table Lamp', 'ceramic-table-lamp', 'Hand-glazed base with a cotton shade.', 64.50, 'lighting', 20)
) AS v(name, slug, description, price, category, stock)
JOIN public.categories c ON c.slug = v.category
ON CONFLICT (slug) DO NOTHING;
