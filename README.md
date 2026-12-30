# Haven: online store with Next.js and Supabase

A home-goods store with a customer storefront and an admin dashboard. Built with Next.js 16, TypeScript, Tailwind CSS and Supabase (PostgreSQL and Auth).

## Features

- **Customers** browse and filter products, keep a cart, register, check out, follow their orders and cancel one that is still pending
- **Administrators** manage products, categories and order status, and see revenue and low-stock items

## How it is protected

- Row-level security: customers read only their own orders, and only admins change the catalogue
- Checkout runs in the database function `place_order`. It takes prices and stock from the database, so a changed browser request cannot alter the price
- Cancelling an order, by the customer or an admin, puts its items back in stock
- Admin pages and admin actions both check the user's role on the server

## Run it

1. Create a Supabase project. In its SQL Editor, run these files from `supabase/` in order: `schema-auth.sql`, `schema.sql`, then `seed.sql` for sample products.
2. Copy `.env.example` to `.env` and fill in the keys.
3. Start the site and open <http://localhost:3000>:

```
npm install
npm run dev
```

To make yourself an administrator, register in the store, then run this in the SQL Editor:

```sql
UPDATE public.profiles SET role = 'admin' WHERE id = 'YOUR-USER-ID';
```

## Not included yet

Card payments, shipping integration and confirmation emails. Orders are recorded without payment.
