"use client"

import { useState } from "react"
import { useRouter } from "next/navigation"
import { createClient } from "@/lib/supabase/client"
import { Button } from "@/components/ui/button"

export function CancelOrderButton({ orderId }: { orderId: string }) {
  const router = useRouter()
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const handleCancel = async () => {
    if (!window.confirm("Cancel this order?")) return
    setBusy(true)
    setError(null)
    const { error: cancelError } = await createClient().rpc("cancel_order", { p_order: orderId })
    setBusy(false)
    if (cancelError) {
      setError("This order can no longer be cancelled.")
    }
    router.refresh()
  }

  return (
    <div className="flex items-center gap-2">
      {error && (
        <span className="text-xs text-destructive" role="alert">
          {error}
        </span>
      )}
      <Button variant="outline" size="sm" onClick={handleCancel} disabled={busy}>
        {busy ? "Cancelling..." : "Cancel order"}
      </Button>
    </div>
  )
}
