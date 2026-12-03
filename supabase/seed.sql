-- ════════════════════════════════════════════════════════════════════════════
-- Millie's Munchies — seed data
-- Port of ensureSeedProducts() and the hard-coded lists in index.php/checkout.php.
-- Safe to run once on an empty project (SQL Editor, or `supabase db reset` locally).
-- image_path values are file names in the `product-images` storage bucket —
-- upload the files from supabase/product_images/ there (see README.md).
-- ════════════════════════════════════════════════════════════════════════════

-- Categories (order, icons and per-category text that index.php hard-coded in JS)
insert into public.categories (name, label, icon, sort_order, default_allergy_info, default_heating_tip, default_shelf_life) values
  ('Cookies', 'Cookies', '🍪', 1,
   'Contains wheat, eggs, dairy, and chocolate. May contain nuts.',
   'Microwave 10–15 sec for a warm, gooey texture. Best at room temp.',
   'Best within 3 days at room temperature in an airtight container. Refrigerate for up to 1 week.'),
  ('Red Velvet Selection', 'Red Velvet Selection', '🥪', 2,
   'Contains wheat, eggs, and dairy. Please ask about specific allergens.',
   'Enjoy at room temperature or microwave for 10–15 seconds.',
   'Best within 3 days at room temperature in an airtight container. Refrigerate for up to 1 week.'),
  ('Cinnamon Rolls', 'Cinnamon Rolls', '🍩', 3,
   'Contains wheat, eggs, butter, and cream cheese.',
   'Warm at 160°C for 5 mins or microwave 20–30 seconds.',
   'Best within 3 days at room temperature in an airtight container. Refrigerate for up to 1 week.'),
  ('Muffins', 'Muffins', '🧁', 4,
   'Contains wheat, eggs, and dairy. Ube variant contains food coloring.',
   'Microwave 15–20 seconds or warm in oven at 160°C for 5 mins.',
   'Best within 3 days at room temperature in an airtight container. Refrigerate for up to 1 week.'),
  ('Cookie Box Specials', 'Cookie Box Specials', '🎁', 5,
   'Contains wheat, eggs, dairy, and chocolate. May contain nuts.',
   'Microwave 10–15 sec for a warm, gooey texture. Best at room temp.',
   'Best within 3 days at room temperature in an airtight container. Refrigerate for up to 1 week.'),
  ('Cheesecake', 'Burnt Basque Cheesecake', '🍰', 6,
   'Contains wheat, eggs, and dairy (cream cheese). Gluten present.',
   'Best served chilled straight from the fridge. No heating needed.',
   'Keep refrigerated. Consume within 5 days.');

-- Build-Your-Own cookie box
insert into public.box_sizes (pieces, price, badge) values (5, 239, null), (6, 299, 'Popular');
insert into public.cookie_flavors (name, sort_order) values
  ('Double Chocolate', 1), ('Chocolate Chip', 2), ('S''mores', 3),
  ('Red Velvet w/ Cream Cheese', 4), ('Biscoff', 5);

-- Checkout time slots
insert into public.delivery_slots (label, sort_order) values
  ('9:00 AM', 1), ('10:00 AM', 2), ('11:00 AM', 3), ('12:00 PM', 4), ('1:00 PM', 5),
  ('2:00 PM', 6), ('3:00 PM', 7), ('4:00 PM', 8), ('5:00 PM', 9);

-- Products (24)
insert into public.products (name, description, price, category, image_path) values
  -- Cookies
  ('Double Chocolate (per piece)', 'A bold, fudgy cookie packed with dark chocolate chunks.', 45, 'Cookies', 'dc-cookie.jpg'),
  ('Double Chocolate (box of 6)', 'Six pieces of our bold, fudgy Double Chocolate cookie.', 259, 'Cookies', 'dc-cookie.jpg'),
  ('Chocolate Chip (per piece)', 'Soft, chewy, and loaded with premium chocolate chips.', 45, 'Cookies', 'classic-choco-chip.jpg'),
  ('Chocolate Chip (box of 6)', 'Six pieces of our classic soft Chocolate Chip cookies.', 259, 'Cookies', 'classic-choco-chip.jpg'),
  ('S''mores (per piece)', 'Premium cookie with toasted marshmallow and dark chocolate.', 55, 'Cookies', 'smores-cookie.jpg'),
  ('S''mores (box of 6)', 'Six pieces of our fan-favorite S''mores cookies.', 319, 'Cookies', 'smores-cookies.jpg'),
  ('Red Velvet w/ Cream Cheese (per piece)', 'Velvety-red cookie with a swirl of cream cheese.', 60, 'Cookies', 'red-velvet-cookie.jpg'),
  ('Red Velvet w/ Cream Cheese (box of 6)', 'Six pieces of our premium Red Velvet Cream Cheese cookies.', 349, 'Cookies', 'red-velvet-cookie.jpg'),
  ('Biscoff Cookie (per piece)', 'Caramelized Biscoff spread in every irresistible bite.', 60, 'Cookies', 'biscoff-cookie.jpg'),
  ('Biscoff Cookie (box of 6)', 'Six pieces of our indulgent Biscoff cookies.', 349, 'Cookies', 'biscoff-cookie.jpg'),
  -- Red Velvet Selection
  ('Red Velvet Crinkle Sandwiches (4 pcs)', 'Chewy red velvet crinkles sandwiched with silky filling.', 179, 'Red Velvet Selection', 'red-velvet-crinkle-sandwich.jpg'),
  ('Red Velvet Crinkle Sandwiches (6 pcs)', 'Six chewy red velvet crinkles sandwiched with silky filling.', 259, 'Red Velvet Selection', 'red-velvet-crinkle-sandwich.jpg'),
  ('Red Velvet Crinkle Cupcakes (6 pcs)', 'Fluffy red velvet crinkle cupcakes, light and decadent.', 169, 'Red Velvet Selection', 'red-velvet-crinkle-cupcake.jpg'),
  -- Cinnamon Rolls
  ('Cinnamon Rolls – Assorted (9 pcs)', 'Blueberry, Cream Cheese & Biscoff — all in one box.', 359, 'Cinnamon Rolls', 'assorted-cinnamon.jpg'),
  ('Cinnamon Rolls – Cream Cheese (9 pcs)', 'Classic soft rolls topped with luscious cream cheese glaze.', 329, 'Cinnamon Rolls', 'creamcheese-cinnamon.jpg'),
  -- Muffins
  ('Apple Pie Muffin (box of 6)', 'Warm spiced apple filling in a tender, fluffy muffin.', 299, 'Muffins', 'apple-muffin.jpg'),
  ('Ube Cheese Muffin (box of 6)', 'Vibrant ube muffin with a creamy cheese surprise center.', 299, 'Muffins', 'ube-muffin.jpg'),
  ('Chocolate Fudge Muffin (box of 6)', 'Rich, moist, and deeply chocolatey — an absolute must.', 299, 'Muffins', 'choco-muffin.jpg'),
  -- Cookie Box Specials
  ('Sampler Cookie Box (5 pcs)', 'Mix of our best-selling cookie flavors — try them all.', 239, 'Cookie Box Specials', 'cookies-5-pcs-sampler.jpg'),
  ('Sampler Cookie Box (6 pcs)', 'Six pieces of our curated best-selling cookie mix.', 299, 'Cookie Box Specials', 'cookie-6-pcs-sampler-box.jpg'),
  ('Assorted Cookies Box (2 Flavors)', 'Choose any two flavors — a delightful cookie duo per box.', 299, 'Cookie Box Specials', 'cookie-6-pcs-sampler-box.jpg'),
  -- Burnt Basque Cheesecake
  ('Burnt Basque Cheesecake – Classic', 'Creamy, cloud-like interior with a beautifully caramelized top.', 180, 'Cheesecake', 'class-burnt-basque.jpg'),
  ('Burnt Basque Cheesecake – Blueberry', 'Classic basque cheesecake elevated with blueberry compote.', 220, 'Cheesecake', 'blueberry-cheesecake.jpg'),
  ('Burnt Basque Cheesecake – Biscoff', 'The ultimate indulgence: Basque cheesecake meets Biscoff.', 250, 'Cheesecake', 'biscoff-cheesecake.jpg');
