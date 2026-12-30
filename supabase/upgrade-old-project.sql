-- One-time upgrade for the first Haven database. Keeps every product and order.
-- The old rules let any visitor read all orders. This removes them, then adds the current rules and checkout.
BEGIN;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS user_id UUID REFERENCES auth.users (id) ON DELETE SET NULL;

DO $$
DECLARE p RECORD;
BEGIN
  FOR p IN SELECT tablename, policyname FROM pg_policies
    WHERE schemaname = 'public' AND tablename IN ('categories', 'products', 'orders', 'order_items', 'profiles')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END $$;
REVOKE ALL ON public.categories, public.products, public.orders, public.order_items FROM anon, authenticated;

-- =============================================================================
-- Run this in Supabase: SQL Editor → New query → Paste → Run
-- =============================================================================
--
-- ALSO configure the Dashboard (no SQL):
-- Authentication → Providers → Email: ON
-- Authentication → Email templates: optional
-- Authentication → URL configuration:
--   Site URL: http://localhost:3000  (production: https://your-domain.com)
--   Redirect URLs: add http://localhost:3000/auth/callback
--                     and production https://your-domain.com/auth/callback
--
-- For local dev without email confirmation:
-- Authentication → Providers → Email → disable "Confirm email" (optional)
--
-- PROMOTE ADMIN (after user signs up; copy user id from Authentication → Users):
--   UPDATE public.profiles SET role = 'admin' WHERE id = 'PASTE-USER-UUID';
--
-- =============================================================================

-- Profiles: one row per auth user (role drives /admin vs store)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'customer' CHECK (role IN ('customer', 'admin')),
  created_at TIMESTAMPTZ DEFAULT NOW() NOT NULL,
  updated_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
);

CREATE INDEX IF NOT EXISTS profiles_role_idx ON public.profiles (role);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Explicit, because newer Supabase projects do not grant table access by default
GRANT SELECT ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;

DROP POLICY IF EXISTS "profiles_select_own" ON public.profiles;
CREATE POLICY "profiles_select_own"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (auth.uid() = id);

-- No INSERT/UPDATE for normal users → only trigger + service role can change roles
DROP POLICY IF EXISTS "profiles_service_all" ON public.profiles;

-- Trigger: auto-create profile on signup (defaults to customer)
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, role)
  VALUES (NEW.id, 'customer')
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();

-- Backfill existing auth users missing a profile (run once after creating table)
INSERT INTO public.profiles (id, role)
SELECT id, 'customer' FROM auth.users
ON CONFLICT (id) DO NOTHING;
-- Store tables, row-level security and checkout. Run AFTER schema-auth.sql in a new Supabase project.
-- Rebuilt from lib/types.ts: the original table definitions were not in the repository.

CREATE TABLE IF NOT EXISTS public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  description TEXT,
  image_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  description TEXT,
  price NUMERIC(10, 2) NOT NULL CHECK (price >= 0),
  compare_at_price NUMERIC(10, 2) CHECK (compare_at_price >= 0),
  category_id UUID REFERENCES public.categories (id) ON DELETE SET NULL,
  images TEXT[] NOT NULL DEFAULT '{}',
  inventory_count INTEGER NOT NULL DEFAULT 0 CHECK (inventory_count >= 0),
  is_featured BOOLEAN NOT NULL DEFAULT false,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS products_category_idx ON public.products (category_id);

CREATE TABLE IF NOT EXISTS public.orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users (id) ON DELETE SET NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'processing', 'shipped', 'delivered', 'cancelled')),
  customer_email TEXT NOT NULL,
  customer_name TEXT NOT NULL,
  shipping_address JSONB NOT NULL,
  subtotal NUMERIC(10, 2) NOT NULL,
  shipping_cost NUMERIC(10, 2) NOT NULL,
  tax NUMERIC(10, 2) NOT NULL,
  total NUMERIC(10, 2) NOT NULL,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS orders_user_idx ON public.orders (user_id);

CREATE TABLE IF NOT EXISTS public.order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES public.orders (id) ON DELETE CASCADE,
  product_id UUID REFERENCES public.products (id) ON DELETE SET NULL,
  product_name TEXT NOT NULL,
  product_price NUMERIC(10, 2) NOT NULL,
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS order_items_order_idx ON public.order_items (order_id);

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin');
$$;

ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.categories, public.products TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.categories, public.products TO authenticated;
GRANT SELECT, UPDATE ON public.orders TO authenticated;
GRANT SELECT ON public.order_items TO authenticated;

DROP POLICY IF EXISTS "categories_read" ON public.categories;
CREATE POLICY "categories_read" ON public.categories FOR SELECT USING (true);
DROP POLICY IF EXISTS "categories_admin" ON public.categories;
CREATE POLICY "categories_admin" ON public.categories FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "products_read" ON public.products;
CREATE POLICY "products_read" ON public.products FOR SELECT USING (is_active);
DROP POLICY IF EXISTS "products_admin" ON public.products;
CREATE POLICY "products_admin" ON public.products FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

-- Customers read their own orders. There is no INSERT policy: orders are created only by place_order().
DROP POLICY IF EXISTS "orders_read" ON public.orders;
CREATE POLICY "orders_read" ON public.orders FOR SELECT TO authenticated USING (user_id = auth.uid() OR public.is_admin());
DROP POLICY IF EXISTS "orders_admin_update" ON public.orders;
CREATE POLICY "orders_admin_update" ON public.orders FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
DROP POLICY IF EXISTS "order_items_read" ON public.order_items;
CREATE POLICY "order_items_read" ON public.order_items FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.orders o WHERE o.id = order_id AND (o.user_id = auth.uid() OR public.is_admin())));

-- Creates an order in one transaction. Prices, totals and stock come from the database, never from the
-- browser. p_items is [{"product_id": "...", "quantity": 1}]. Shipping and tax match components/store/checkout-form.tsx.
CREATE OR REPLACE FUNCTION public.place_order(p_email TEXT, p_name TEXT, p_address JSONB, p_items JSONB)
RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_order UUID;
  v_subtotal NUMERIC(10, 2) := 0;
  v_shipping NUMERIC(10, 2);
  v_tax NUMERIC(10, 2);
  v_product public.products%ROWTYPE;
  v_item RECORD;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to place an order';
  END IF;
  IF jsonb_typeof(p_items) IS DISTINCT FROM 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'The cart is empty';
  END IF;

  INSERT INTO public.orders (user_id, customer_email, customer_name, shipping_address, subtotal, shipping_cost, tax, total)
  VALUES (auth.uid(), p_email, p_name, p_address, 0, 0, 0, 0)
  RETURNING id INTO v_order;

  -- Sorted by id so that simultaneous orders lock products in the same sequence.
  FOR v_item IN
    SELECT x.product_id, sum(x.quantity)::INTEGER AS quantity, min(x.quantity) AS smallest
    FROM jsonb_to_recordset(p_items) AS x(product_id UUID, quantity INTEGER)
    GROUP BY x.product_id ORDER BY x.product_id
  LOOP
    IF v_item.smallest IS NULL OR v_item.smallest < 1 THEN
      RAISE EXCEPTION 'Invalid quantity';
    END IF;
    UPDATE public.products SET inventory_count = inventory_count - v_item.quantity, updated_at = now()
    WHERE id = v_item.product_id AND is_active AND inventory_count >= v_item.quantity
    RETURNING * INTO v_product;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'A product in your cart is out of stock';
    END IF;
    INSERT INTO public.order_items (order_id, product_id, product_name, product_price, quantity)
    VALUES (v_order, v_product.id, v_product.name, v_product.price, v_item.quantity);
    v_subtotal := v_subtotal + v_product.price * v_item.quantity;
  END LOOP;

  v_shipping := CASE WHEN v_subtotal >= 100 THEN 0 ELSE 9.99 END;
  v_tax := round(v_subtotal * 0.08, 2);
  UPDATE public.orders SET subtotal = v_subtotal, shipping_cost = v_shipping, tax = v_tax, total = v_subtotal + v_shipping + v_tax
  WHERE id = v_order;
  RETURN v_order;
END;
$$;
REVOKE ALL ON FUNCTION public.place_order(TEXT, TEXT, JSONB, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.place_order(TEXT, TEXT, JSONB, JSONB) TO authenticated;

-- Cancelling puts the items back in stock, whoever cancels. A cancelled order stays cancelled,
-- otherwise its stock would have to be taken again.
CREATE OR REPLACE FUNCTION public.restock_cancelled_order()
RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF OLD.status = 'cancelled' AND NEW.status <> 'cancelled' THEN
    RAISE EXCEPTION 'A cancelled order cannot be reopened';
  END IF;
  IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
    UPDATE public.products p SET inventory_count = p.inventory_count + i.quantity, updated_at = now()
    FROM public.order_items i WHERE i.order_id = NEW.id AND i.product_id = p.id;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS orders_restock ON public.orders;
CREATE TRIGGER orders_restock BEFORE UPDATE OF status ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.restock_cancelled_order();

-- Customers may cancel their own order until work on it starts.
CREATE OR REPLACE FUNCTION public.cancel_order(p_order UUID)
RETURNS VOID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  UPDATE public.orders SET status = 'cancelled', updated_at = now()
  WHERE id = p_order AND user_id = auth.uid() AND status = 'pending';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This order can no longer be cancelled';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.cancel_order(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_order(UUID) TO authenticated;

COMMIT;
