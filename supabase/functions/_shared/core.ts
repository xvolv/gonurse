// Shared by the pay and admin functions.
import { createClient } from "npm:@supabase/supabase-js@2";
import { notifyAdmins } from "./notify.ts";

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
 * Reads a Telebirr "received" SMS from 127. Each piece is found on its own,
 * because the wording differs by where the money came from:
 *   "You have received ETB 20,374.00 from Some Company on 10/12/2026
 *    23:14:16.Your transaction number is DLA2EG66GO"
 *   "You have received ETB 1,300.00 from some name(2519****2035) on
 *    21/11/2026 18:59:55. Your transaction number is DKL9HJKDOB."
 *   "You have received ETB 1,700.00 by transaction number DL91CPIHBN on
 *    2026-12-09 21:05:04 from Commercial Bank of Ethiopia to your telebirr
 *    Account ..."
 * Anything that isn't money received (sent money, airtime, ads) gives nulls.
 */
export function parseSms(body: string) {
  const none = { tx_id: null, amount: null, payer: null, paid_at: null };
  const amount = body.match(/received\s+ETB\s*([\d,]+(?:\.\d+)?)/i)?.[1];
  const tx = body.match(/transaction\s+number\s+(?:is\s+)?([A-Z0-9]{8,14})/i)
    ?.[1];
  if (!amount || !tx) return none;
  const payer = body.match(
    /\bfrom\s+(.+?)(?:\s*\(|\s+on\s+\d|\s+to\s+your\b|[.,]?\s*$)/im,
  )?.[1]?.trim() ?? null;
  let paid_at: string | null = null;
  const dmy = body.match(/(\d{1,2})\/(\d{1,2})\/(\d{4})\s+(\d{1,2}:\d{2}:\d{2})/);
  const ymd = body.match(/(\d{4})-(\d{2})-(\d{2})\s+(\d{1,2}:\d{2}:\d{2})/);
  const p2 = (x: string) => x.padStart(2, "0");
  // Telebirr times are Ethiopian time (UTC+3).
  if (dmy) {
    paid_at = `${dmy[3]}-${p2(dmy[2])}-${p2(dmy[1])}T${dmy[4].padStart(8, "0")}+03:00`;
  } else if (ymd) {
    paid_at = `${ymd[1]}-${ymd[2]}-${ymd[3]}T${ymd[4].padStart(8, "0")}+03:00`;
  }
  return {
    tx_id: normalize(tx),
    amount: Number(amount.replace(/,/g, "")),
    payer,
    paid_at,
  };
}

/**
 * Finds the transaction number in a Telebirr SMS a student pasted: their
 * own "You have transferred ETB 100.00 to ... Your transaction number is
 * DLF8MEEZVM", the receipt link (.../receipt/DLF8MEEZVM), or the Amharic
 * SMS, where it is the only 10-character code with letters and digits.
 */
export function findTxId(text: string): string | null {
  const t = text.toUpperCase();
  const labelled = t.match(
    /TRANSACTION\s*(?:NUMBER|NO\.?|ID)\s*(?:IS|:)?\s*([A-Z0-9]{8,14})/,
  )?.[1];
  if (labelled && /\d/.test(labelled) && /[A-Z]/.test(labelled)) {
    return labelled;
  }
  const codes = t.match(/(?<![A-Z0-9])[A-Z0-9]{10}(?![A-Z0-9])/g) ?? [];
  return codes.find((c) => /[A-Z]/.test(c) && /\d/.test(c)) ?? null;
}

/** Removes the balance: the admin's balance is nobody's business. */
export const redact = (body: string) =>
  body.replace(
    /Your current (?:[\w-]+\s+)*?balance is ETB\s*[\d,]+(?:\.\d+)?\.?/gi,
    "",
  );

/**
 * If a pending payment and an SMS share a transaction ID, decide it.
 * Auto-approve only when the amount is exactly the price and the money came
 * shortly before (or just after) the request: otherwise any old or
 * unrelated transfer to the admin could unlock the app. Everything else goes
 * to review for the admin, with the reason.
 */
export async function tryMatch(txId: string) {
  const { data: pay } = await db.from("payments").select("*")
    .eq("tx_id", txId).eq("status", "pending").maybeSingle();
  if (!pay) return;
  const { data: sms } = await db.from("sms").select("amount, paid_at, created_at")
    .eq("tx_id", txId).maybeSingle();
  if (!sms) return;
  const { data: settings } = await db.from("settings").select("price")
    .single();
  const price = settings?.price ?? 0;

  const problems: string[] = [];
  if (price <= 0) problems.push("No price is set");
  else if (sms.amount !== price) {
    problems.push(`Paid ${sms.amount} birr, price is ${price}`);
  }
  const paid = new Date(sms.paid_at ?? sms.created_at).getTime();
  const asked = new Date(pay.created_at).getTime();
  const days = (asked - paid) / 86400000;
  if (days > 3) {
    const date = new Date(paid).toLocaleDateString("en-GB", {
      day: "numeric", month: "short", year: "numeric",
    });
    problems.push(`Payment is from ${date}, ${Math.floor(days)} days before the request`);
  } else if (days < -1) {
    problems.push("Payment came more than a day after the request");
  }

  if (problems.length) {
    const reason = problems.join(". ");
    await db.from("payments").update({ status: "review", reason })
      .eq("id", pay.id);
    await notifyAdmins(`Check payment: ${pay.name}`, `${txId}. ${reason}`, {
      payment: pay.id,
    });
    return;
  }
  await approve(pay.id, pay.device_code, "auto");
  await notifyAdmins(
    `Unlocked: ${pay.name}`,
    `${sms.amount} birr, ${txId}. Approved automatically.`,
    { payment: pay.id },
  );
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
