import Link from "next/link"
import { redirect } from "next/navigation"
import { createClient } from "@/lib/supabase/server"
import { formatDateTime, formatPrice } from "@/lib/format"
import type { Order } from "@/lib/types"
import { Button } from "@/components/ui/button"
import { CancelOrderButton } from "@/components/store/cancel-order-button"

export const metadata = {
  title: "My orders | Haven",
}

export default async function OrdersPage() {
  const supabase = await createClient()
  const {
    data: { user },
  } = await supabase.auth.getUser()
  if (!user) {
    redirect("/login?next=%2Forders")
  }

  // Admins can read every order, so the filter is needed as well as row-level security.
  const { data, error } = await supabase
    .from("orders")
    .select("id, status, total, created_at")
    .eq("user_id", user.id)
    .order("created_at", { ascending: false })
  const orders = (data ?? []) as Pick<Order, "id" | "status" | "total" | "created_at">[]

  return (
    <div className="mx-auto max-w-3xl px-4 py-8 sm:px-6 lg:px-8">
      <h1 className="text-2xl font-bold tracking-tight sm:text-3xl">My orders</h1>
      {error ? (
        <p className="mt-6 text-destructive" role="alert">
          Your orders could not be loaded. Please try again.
        </p>
      ) : orders.length === 0 ? (
        <div className="py-16 text-center">
          <p className="text-muted-foreground">You have no orders yet.</p>
          <Button asChild className="mt-4">
            <Link href="/products">Browse products</Link>
          </Button>
        </div>
      ) : (
        <ul className="mt-6 divide-y divide-border rounded-lg border border-border">
          {orders.map((order) => (
            <li key={order.id} className="flex flex-wrap items-center justify-between gap-3 p-4">
              <div>
                <Link
                  href={`/order-confirmation/${order.id}`}
                  className="font-mono text-sm font-medium hover:underline"
                >
                  {order.id.slice(0, 8).toUpperCase()}
                </Link>
                <p className="text-sm text-muted-foreground">
                  {formatDateTime(order.created_at)} · <span className="capitalize">{order.status}</span>
                </p>
              </div>
              <div className="flex items-center gap-3">
                <span className="font-medium">{formatPrice(order.total)}</span>
                {order.status === "pending" && <CancelOrderButton orderId={order.id} />}
              </div>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
