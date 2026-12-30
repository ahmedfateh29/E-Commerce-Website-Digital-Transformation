"use server"

import { revalidatePath } from "next/cache"
import { isAdminRole } from "@/lib/auth/roles"
import { createClient } from "@/lib/supabase/server"

const ALLOWED_STATUSES = [
  "pending",
  "processing",
  "shipped",
  "delivered",
  "cancelled",
] as const

export type UpdateOrderStatusResult =
  | { ok: true }
  | { ok: false; message: string }

export async function updateOrderStatus(
  orderId: string,
  status: string,
): Promise<UpdateOrderStatusResult> {
  if (!orderId) {
    return { ok: false, message: "Missing order id" }
  }

  if (!ALLOWED_STATUSES.includes(status as (typeof ALLOWED_STATUSES)[number])) {
    return { ok: false, message: "Invalid status" }
  }

  // Server actions are public endpoints, so the caller's role is checked here as well as in the page.
  // The update runs as the signed-in admin and row-level security applies.
  const supabase = await createClient()
  const {
    data: { user },
  } = await supabase.auth.getUser()
  const { data: profile } = user
    ? await supabase.from("profiles").select("role").eq("id", user.id).maybeSingle()
    : { data: null }
  if (!isAdminRole(profile?.role)) {
    return { ok: false, message: "Administrator access required" }
  }

  const { data, error } = await supabase
    .from("orders")
    .update({
      status,
      updated_at: new Date().toISOString(),
    })
    .eq("id", orderId)
    .select("id")

  if (error) {
    return { ok: false, message: error.message }
  }

  if (!data?.length) {
    return { ok: false, message: "No order was updated (check order id)" }
  }

  revalidatePath("/admin")
  revalidatePath("/admin/orders")
  revalidatePath(`/admin/orders/${orderId}`)

  return { ok: true }
}
