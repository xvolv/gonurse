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
 * Reads a Telebirr "received" SMS from 127, e.g.
 *   "You have received ETB 20,374.00 from Some Name on 10/12/2026 23:14:16.
 *    Your transaction number is DLA2EG66GO Your current balance is ETB ..."
 * Only "received" messages count; anything else gives nulls.
 */
export function parseSms(body: string) {
  const m = body.match(
    /received\s+ETB\s*([\d,]+(?:\.\d+)?)\s+from\s+(.+?)\s+on\s+(\d{1,2})\/(\d{1,2})\/(\d{4})\s+(\d{1,2}:\d{2}:\d{2})/i,
  );
  const tx = body.match(/transaction\s+number\s+is\s+([A-Z0-9]{8,14})/i)?.[1];
  if (!m || !tx) return { tx_id: null, amount: null, payer: null, paid_at: null };
  const [, amount, payer, dd, mm, yyyy, time] = m;
  return {
    tx_id: normalize(tx),
    amount: Number(amount.replace(/,/g, "")),
    payer: payer.trim(),
    // Telebirr times are Ethiopian time (UTC+3).
    paid_at: `${yyyy}-${mm.padStart(2, "0")}-${dd.padStart(2, "0")}T${time.padStart(8, "0")}+03:00`,
  };
}

/** Removes the balance line: the admin's balance is nobody's business. */
export const redact = (body: string) =>
  body.replace(/Your current balance is ETB\s*[\d,]+(?:\.\d+)?\.?/gi, "");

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
