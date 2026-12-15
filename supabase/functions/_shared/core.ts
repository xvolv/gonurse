// Shared by the pay and admin functions.
import { createClient } from "npm:@supabase/supabase-js@2";

export const db = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
};

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });

/** Upper case without spaces or dashes, as the app does. */
export const normalize = (s: string) =>
  s.toUpperCase().replace(/[^A-Z0-9]/g, "");

let key: CryptoKey | undefined;

/**
 * The unlock code for a device: an Ed25519 signature of
 * "gonurse:v1:<DEVICECODE>", base64url without padding. The app checks it
 * offline with the public key (lib/features/access/access.dart).
 */
export async function unlockCode(deviceCode: string): Promise<string> {
  key ??= await crypto.subtle.importKey(
    "jwk",
    {
      kty: "OKP",
      crv: "Ed25519",
      d: Deno.env.get("UNLOCK_KEY_D")!,
      x: Deno.env.get("UNLOCK_KEY_X")!,
    },
    { name: "Ed25519" },
    false,
    ["sign"],
  );
  const msg = new TextEncoder().encode(`gonurse:v1:${normalize(deviceCode)}`);
  const sig = new Uint8Array(await crypto.subtle.sign("Ed25519", key, msg));
  return btoa(String.fromCharCode(...sig))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/**
 * Reads a Telebirr "received" SMS. Tolerant on purpose; refine with real
 * samples. Returns nulls for what it can't find.
 */
export function parseSms(body: string) {
  const tx =
    body.match(/transaction\s*(?:number|no\.?|id)\s*(?:is|:)?\s*([A-Z0-9]{8,14})/i)?.[1] ??
      null;
  const amount = body.match(/(?:ETB|Birr)\s*([\d,]+(?:\.\d+)?)/i)?.[1];
  const payer = body.match(/from\s+([^(\n]+?)\s*\(/i)?.[1]?.trim() ?? null;
  return {
    tx_id: tx ? normalize(tx) : null,
    amount: amount ? Number(amount.replace(/,/g, "")) : null,
    payer,
  };
}

/**
 * If a pending payment and an SMS share a transaction ID, decide it: right
 * amount approves it, a lower amount sends it to review.
 */
export async function tryMatch(txId: string) {
  const { data: pay } = await db.from("payments").select("*")
    .eq("tx_id", txId).eq("status", "pending").maybeSingle();
  if (!pay) return;
  const { data: sms } = await db.from("sms").select("amount")
    .eq("tx_id", txId).maybeSingle();
  if (!sms) return;
  const { data: settings } = await db.from("settings").select("price")
    .single();
  const price = settings?.price ?? 0;
  if (price > 0 && (sms.amount ?? 0) < price) {
    await db.from("payments").update({
      status: "review",
      reason: `Paid ${sms.amount} birr, price is ${price}`,
    }).eq("id", pay.id);
    return;
  }
  await approve(pay.id, pay.device_code, "auto");
}

export async function approve(id: string, deviceCode: string, by: string) {
  await db.from("payments").update({
    status: "approved",
    reason: null,
    decided_by: by,
    decided_at: new Date().toISOString(),
    unlock_code: await unlockCode(deviceCode),
  }).eq("id", id);
}
