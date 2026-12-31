// Student app: submit a payment, or ask for this phone's status.
// Deployed with --no-verify-jwt: students have no login.
//
// A payment is proved one of three ways:
//   sms_text   the whole Telebirr SMS, pasted; the transaction number is
//              found in it and matched with the admin's SMS (automatic)
//   screenshot a picture (base64 PNG/JPEG), with the text the phone read
//              in it (screenshot_text). If that text has the transaction
//              number it is matched like a pasted SMS (automatic);
//              otherwise the admin checks the picture by hand
//   tx_id      the bare number (older app versions)
// Messages for the student are in Amharic.
//
// action "content" lists the notes this phone may download (see content()).
// action "redeem" unlocks the phone with a free access code (see redeem()).
import {
  cors, db, findTxId, json, normalize, tryMatch, unlockCode,
} from "../_shared/core.ts";
import { notifyAdmins } from "../_shared/notify.ts";

const say = {
  contact: "Enter your name and phone number.",
  noTx: "No transaction number in this message. Paste the whole SMS " +
    "from 127, or send a screenshot.",
  used: "This transaction number was already used.",
  image: "That picture could not be opened. Choose another screenshot.",
  tooMany: "You already sent a screenshot. Wait a little while we check it.",
  nothing: "Paste the SMS or choose a screenshot.",
  badCode: "This code is not valid, or it has been used up.",
};

const MAX_IMAGE = 5 * 1024 * 1024;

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
  // For the admin's Stats: this phone opened the app now.
  await db.rpc("touch_device", { code: device }).then(() => {}, () => {});

  if (body.action === "content") return content(device);

  if (body.action === "redeem") {
    const res = await redeem(device, body);
    if (res) return res;
  }

  if (body.action === "submit") {
    const name = (body.name ?? "").trim().slice(0, 80);
    const phone = (body.phone ?? "").replace(/[^\d+]/g, "").slice(0, 16);
    if (!name || phone.length < 9) {
      return json({ error: "bad_contact", message: say.contact }, 400);
    }
    if (body.screenshot) {
      const res = await submitScreenshot(
        device,
        name,
        phone,
        body.screenshot,
        (body.screenshot_text ?? "").slice(0, 3000),
      );
      if (res) return res;
    } else {
      const smsText = (body.sms_text ?? "").trim().slice(0, 2000);
      const tx = smsText ? findTxId(smsText) : normalize(body.tx_id ?? "");
      if (!smsText && !body.tx_id) {
        return json({ error: "nothing", message: say.nothing }, 400);
      }
      if (!tx || tx.length < 8 || tx.length > 14) {
        return json({ error: "bad_tx", message: say.noTx }, 400);
      }
      const res = await submitTx(device, name, phone, tx, smsText || null);
      if (res) return res;
    }
  }

  return json(await status(device));
});

/**
 * A free access code the admin shared: unlocks this phone at once, as free
 * access. Nothing happens if the phone already has access.
 */
async function redeem(device: string, body: Record<string, string>) {
  const code = normalize(body.code ?? "");
  if (code.length < 4 || code.length > 16) {
    return json({ error: "bad_code", message: say.badCode }, 400);
  }
  if ((await status(device)).status === "approved") return null;
  const { data: ok } = await db.rpc("use_access_code", { c: code });
  if (ok !== true) {
    return json({ error: "bad_code", message: say.badCode }, 400);
  }
  const name = (body.name ?? "").trim().slice(0, 80) || `Code ${code}`;
  const phone = (body.phone ?? "").replace(/[^\d+]/g, "").slice(0, 16);
  const { error } = await db.from("payments").insert({
    device_code: device,
    name,
    phone,
    free: true,
    access_code: code,
    note: `Free code ${code}`,
    status: "approved",
    decided_by: "code",
    decided_at: new Date().toISOString(),
    unlock_code: await unlockCode(device),
  });
  if (error) {
    await db.rpc("unuse_access_code", { c: code });
    return json({ error: "server", message: "Something went wrong. Try again." }, 500);
  }
  return null;
}

/** A transaction number (from the pasted SMS or typed): matched at once. */
async function submitTx(
  device: string,
  name: string,
  phone: string,
  tx: string,
  smsText: string | null,
) {
  const { data: used } = await db.from("payments").select("device_code")
    .eq("tx_id", tx).maybeSingle();
  if (used) {
    // The same phone sending again just gets its status.
    if (used.device_code !== device) {
      return json({ error: "tx_used", message: say.used }, 409);
    }
  } else {
    const { error } = await db.from("payments").insert({
      tx_id: tx, device_code: device, name, phone, sms_text: smsText,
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
  return null;
}

/** A screenshot: saved for the admin, who approves it by hand. */
async function submitScreenshot(
  device: string,
  name: string,
  phone: string,
  base64: string,
  readText: string,
) {
  const tx = readText ? findTxId(readText) : null;
  if (tx) {
    const { data: used } = await db.from("payments").select("device_code")
      .eq("tx_id", tx).maybeSingle();
    if (used && used.device_code !== device) {
      return json({ error: "tx_used", message: say.used }, 409);
    }
    if (used) return null; // sent again: just the status
  }
  // One screenshot waiting per phone, so nobody fills the storage.
  const { count } = await db.from("payments").select("id", {
    count: "exact",
    head: true,
  }).eq("device_code", device).not("screenshot", "is", null)
    .in("status", ["pending", "review"]);
  if ((count ?? 0) >= 1) {
    return json({ error: "too_many", message: say.tooMany }, 429);
  }
  let bytes: Uint8Array;
  try {
    bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  } catch {
    return json({ error: "bad_image", message: say.image }, 400);
  }
  const png = bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e;
  const jpeg = bytes[0] === 0xff && bytes[1] === 0xd8;
  if ((!png && !jpeg) || bytes.length > MAX_IMAGE) {
    return json({ error: "bad_image", message: say.image }, 400);
  }
  const path = `${device}/${crypto.randomUUID()}.${png ? "png" : "jpg"}`;
  const { error: upload } = await db.storage.from("receipts").upload(
    path,
    bytes,
    { contentType: png ? "image/png" : "image/jpeg" },
  );
  if (upload) return json({ error: "server", message: upload.message }, 500);
  const { data: p, error } = await db.from("payments").insert({
    device_code: device,
    name,
    phone,
    screenshot: path,
    ...(tx
      ? { tx_id: tx, sms_text: readText }
      : {
        status: "review",
        reason: "Screenshot: check it and pick the Telebirr SMS",
      }),
  }).select("id").single();
  if (error) return json({ error: "server", message: error.message }, 500);
  if (tx) {
    // The number was read from the picture: matched like a pasted SMS.
    await tryMatch(tx);
    const { data: after } = await db.from("payments").select("status")
      .eq("id", p.id).single();
    if (after?.status === "pending") {
      await notifyAdmins(
        `Waiting: ${name}`,
        `${tx} (from a screenshot). No Telebirr SMS with this number yet.`,
        { payment: p.id },
      );
    }
    return null;
  }
  await notifyAdmins(
    `Screenshot: ${name}`,
    "Open it, compare with the Telebirr SMS and approve.",
    { payment: p.id },
  );
  return null;
}

/**
 * Every course's notes version, and links (valid for an hour) to the notes
 * this phone may download: the free course always, every course once paid.
 * The notes live in the private "content" bucket, so they can't be read
 * without paying.
 */
async function content(device: string) {
  const { data: file, error } = await db.storage.from("content")
    .download("version.json");
  if (error || !file) return json({ error: "server" }, 500);
  const versions = JSON.parse(await file.text()) as Record<string, number>;
  const { data: settings } = await db.from("settings").select("free_course")
    .single();
  const paid = (await status(device)).status === "approved";
  const ids = Object.keys(versions)
    .filter((id) => paid || id === settings?.free_course);
  const urls: Record<string, string> = {};
  if (ids.length) {
    const { data } = await db.storage.from("content")
      .createSignedUrls(ids.map((id) => `${id}_notes.json`), 3600);
    data?.forEach((s, i) => {
      if (s.signedUrl) urls[ids[i]] = s.signedUrl;
    });
  }
  return json({ versions, urls });
}

async function status(device: string) {
  const { data: moved } = await db.from("payments").select("id")
    .contains("old_devices", [device]).eq("status", "approved").limit(1);
  if (moved?.length) return { status: "moved" };
  const { data } = await db.from("payments")
    .select("status, reason, unlock_code, tx_id, screenshot, free, created_at")
    .eq("device_code", device).order("created_at", { ascending: false });
  const best = data?.find((p) => p.status === "approved") ?? data?.[0];
  if (!best) return { status: "none" };
  return {
    status: best.status,
    // Review reasons are notes for the admin; only a rejection's reason
    // (written by the admin for the student) is shown.
    reason: best.status === "rejected" ? best.reason : null,
    tx_id: best.tx_id,
    screenshot: best.screenshot != null,
    // Free access taken back: the app locks, with no "not approved" note,
    // as if it had never been unlocked.
    quiet: best.status === "rejected" && best.free === true,
    unlock_code: best.status === "approved" ? best.unlock_code : null,
  };
}
