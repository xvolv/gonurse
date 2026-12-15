// Student app: submit a payment, or ask for this phone's status.
// Deployed with --no-verify-jwt: students have no login.
import { cors, db, json, normalize, tryMatch } from "../_shared/core.ts";
import { notifyAdmins } from "../_shared/notify.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  let body: Record<string, string>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad request" }, 400);
  }
  const device = normalize(body.device_code ?? "");
  if (device.length !== 10) return json({ error: "bad device code" }, 400);

  if (body.action === "submit") {
    const tx = normalize(body.tx_id ?? "");
    const name = (body.name ?? "").trim().slice(0, 80);
    const phone = (body.phone ?? "").replace(/[^\d+]/g, "").slice(0, 16);
    if (tx.length < 8 || tx.length > 14) {
      return json({ error: "bad_tx", message: "Check the transaction number." }, 400);
    }
    if (!name || phone.length < 9) {
      return json({ error: "bad_contact", message: "Enter your name and phone number." }, 400);
    }
    const { data: used } = await db.from("payments").select("device_code")
      .eq("tx_id", tx).maybeSingle();
    if (used) {
      // The same phone sending again just gets its status.
      if (used.device_code !== device) {
        return json({ error: "tx_used", message: "This transaction number was already used." }, 409);
      }
    } else {
      const { error } = await db.from("payments").insert({
        tx_id: tx, device_code: device, name, phone,
      });
      if (error) return json({ error: "server", message: error.message }, 500);
    }
    await tryMatch(tx);
    // No Telebirr SMS for it (yet): tell the admin someone is waiting.
    if (!used) {
      const { data: p } = await db.from("payments").select("id, status")
        .eq("tx_id", tx).single();
      if (p?.status === "pending") {
        await notifyAdmins(
          `Waiting: ${name}`,
          `${tx}. No Telebirr SMS with this number yet.`,
          { payment: p.id },
        );
      }
    }
  }

  return json(await status(device));
});

async function status(device: string) {
  const { data: moved } = await db.from("payments").select("id")
    .contains("old_devices", [device]).eq("status", "approved").limit(1);
  if (moved?.length) return { status: "moved" };
  const { data } = await db.from("payments")
    .select("status, reason, unlock_code, tx_id, created_at")
    .eq("device_code", device).order("created_at", { ascending: false });
  const best = data?.find((p) => p.status === "approved") ?? data?.[0];
  if (!best) return { status: "none" };
  return {
    status: best.status,
    reason: best.reason,
    tx_id: best.tx_id,
    unlock_code: best.status === "approved" ? best.unlock_code : null,
  };
}
