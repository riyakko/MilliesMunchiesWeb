# Millie — Millie's Munchies (Flutter + Supabase)

Migration of the PHP/MySQL site to Flutter (Android, iOS, Web) on Supabase.

## Layout
```
supabase/migrations/20261130000000_init.sql   schema, RLS, functions, storage buckets
supabase/migrations/20261204000000_roles_operations.sql   role-based access and order operations
supabase/migrations/20261204100000_checkout_stock_analytics.sql   scheduled checkout, stock controls, analytics
supabase/seed.sql                              categories, BYO options, time slots, 24 products
supabase/product_images/                       menu photos (upload to the product-images bucket)
assets/images/                                 logo, favicon, hero + placeholder (bundled in the app)
lib/{config,models,services,providers,router,screens,widgets,theme,utils}
```

## 1. Database
You already ran `supabase login`, `supabase init` and `supabase link --project-ref ksmoesukwmalkhnzxtpw`.
Copy `migrations/`, `seed.sql` and `product_images/` into that `supabase/` folder (keep your `config.toml`), then:

```bash
supabase db push          # applies the migration to the linked project
```
Seed data: open the dashboard → SQL Editor → paste `supabase/seed.sql` → Run (once only).

Menu photos: dashboard → Storage → `product-images` → drag in everything from `supabase/product_images/`.
(File names already match `products.image_path` in the seed.)

## 2. Auth settings (dashboard → Authentication)
- Email provider: minimum password length **10**, require lowercase + uppercase + digits
  (matches `passwordMeetsPolicy()` in helpers.php).
- Optional while developing: turn off "Confirm email" so new accounts can log in immediately.
- Later (Phase 4, password reset deep link): add your site/app URLs under URL Configuration.

## 3. Roles and operations
Sign up in the app first, then run in the SQL Editor (replaces install.php's default admin,
which is intentionally gone):
```sql
update public.profiles set role = 'admin'
where id = (select id from auth.users where email = 'YOUR_EMAIL');
```

New signups receive the `customer` role from the database trigger. To authorize a staff
account, change that user's profile role to `staff` in the SQL Editor. Never accept role
changes from client profile updates. Apply the migrations with `supabase db push`.

- **Customers** can schedule checkout, update their own profile, and view their own orders.
- **Staff** can view active incoming orders, update operational order statuses, and edit
  product stock quantities/availability. Staff cannot create, delete, or change catalog
  details; RLS and a database trigger enforce this restriction.
- **Admins** can view business analytics, manage all orders, and perform full menu CRUD.
- A `NULL` `products.stock_quantity` means inventory is untracked. Setting it to a number
  enables checkout stock validation; an item reaching zero is marked unavailable.
- E-Wallet, Cash, and Card are persisted as order payment modes. A payment gateway is not
  integrated; Card/E-Wallet processing must be arranged separately.

## 4. Flutter
```bash
flutter create --platforms=android,ios,web --project-name millies_munchies .
flutter pub get
flutter pub upgrade --tighten        # pins the resolved versions in pubspec.yaml
flutter run -d chrome
```
The storefront preview runs without Supabase credentials. When enabling Supabase-backed features,
pass the anon/publishable key with `--dart-define=SUPABASE_ANON_KEY=<key from Project Settings → API>`.
The anon/publishable key is safe in the client (RLS protects the data). Never use the `service_role` key in the app.
The menu falls back to local preview products when Supabase is not configured; checkout,
profile settings, order management, stock, and analytics require Supabase.
