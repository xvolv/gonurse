// Admin app: push Telebirr SMS, approve, reject, move a student to a new
// phone. Only signed-in admins. Deployed with --no-verify-jwt; the user's
// token is checked here.
import {
  approve, cors, db, json, normalize, parseSms, redact, tryMatch, unlockCode,
} from "../_shared/core.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  const body = await req.json();

  // The admin phone's SMS reader runs while the app is closed, when the
  // login may have expired, so it signs with its own key instead. That key
  // can only push SMS.
  const smsKey = req.headers.get("x-sms-key");
  if (smsKey) {
    if (smsKey !== Deno.env.get("SMS_PUSH_KEY") || body.action !== "sms") {
      return json({ error: "bad key" }, 403);
    }
  } else {
    const token = req.headers.get("Authorization")?.replace(/^Bearer /, "") ??
      "";
    const { data: { user } } = await db.auth.getUser(token);
    if (!user) return json({ error: "not signed in" }, 401);
    const { data: admin } = await db.from("admins").select("user_id")
      .eq("user_id", user.id).maybeSingle();
    if (!admin) return json({ error: "not an admin" }, 403);
  }

  switch (body.action) {
    // Given to the admin app after sign-in, for its SMS reader.
    case "sms_key":
      return json({ key: Deno.env.get("SMS_PUSH_KEY") });
    // A batch of SMS from the phone, live or from an inbox rescan.
    case "sms": {
      const results = [];
      for (const m of body.messages ?? []) {
        // Only Telebirr's sender counts.
        if (m.sender !== "127") {
          results.push({ tx_id: null, saved: false, dup: false });
          continue;
        }
        const parsed = parseSms(m.body ?? "");
        // Not a "received money" message (sent money, airtime, ads).
        if (!parsed.tx_id) {
          results.push({ tx_id: null, saved: false, dup: false });
          continue;
        }
        const { error } = await db.from("sms").insert({
          sender: m.sender,
          body: redact(m.body ?? ""),
          sms_at: m.sms_at,
          ...parsed,
        });
        // Already pushed before: not an error.
        const dup = error?.code === "23505";
        if (parsed.tx_id && !error) await tryMatch(parsed.tx_id);
        results.push({ tx_id: parsed.tx_id, saved: !error, dup });
      }
      return json({ results });
    }
    case "approve": {
      const { data: p } = await db.from("payments").select("*")
        .eq("id", body.id).single();
      if (!p) return json({ error: "no such payment" }, 404);
      // A screenshot is approved with the Telebirr SMS the admin matched it
      // to, so that transaction can't unlock another phone too.
      if (body.tx_id) {
        const tx = normalize(body.tx_id);
        const { data: other } = await db.from("payments").select("id")
          .eq("tx_id", tx).neq("id", p.id).maybeSingle();
        if (other) {
          return json({ error: "That SMS was already used by another payment" }, 409);
        }
        const { error } = await db.from("payments").update({ tx_id: tx })
          .eq("id", p.id);
        if (error) return json({ error: error.message }, 500);
      }
      await approve(p.id, p.device_code, "admin");
      return json({ ok: true });
    }
    case "reject": {
      // Taking access away from a student is a revoke (they stay listed
      // under Students); refusing a new payment is a plain rejection.
      const { data: was } = await db.from("payments").select("status")
        .eq("id", body.id).single();
      await db.from("payments").update({
        status: "rejected",
        reason: body.reason ?? null,
        decided_by: was?.status === "approved" ? "revoked" : "admin",
        decided_at: new Date().toISOString(),
        unlock_code: null,
      }).eq("id", body.id);
      return json({ ok: true });
    }
    // Free access: unlocks a phone as if it had paid, without money.
    case "grant": {
      const device = normalize(body.device_code ?? "");
      if (device.length !== 10) {
        return json({ error: "A phone ID has 10 letters and digits" }, 400);
      }
      const { data: has } = await db.from("payments").select("id")
        .eq("device_code", device).eq("status", "approved").limit(1);
      if (has?.length) {
        return json({ error: "This phone already has access" }, 409);
      }
      const name = (body.name ?? "").toString().trim().slice(0, 80) ||
        "Free access";
      const phone = (body.phone ?? "").toString().replace(/[^\d+]/g, "")
        .slice(0, 16);
      const note = (body.note ?? "").toString().trim().slice(0, 1000);
      const { error } = await db.from("payments").insert({
        device_code: device,
        name,
        phone,
        free: true,
        note: note || null,
        status: "approved",
        decided_by: "free",
        decided_at: new Date().toISOString(),
        unlock_code: await unlockCode(device),
      });
      if (error) return json({ error: error.message }, 500);
      return json({ ok: true });
    }
    // Free access codes (each for one phone), with who used each.
    case "codes": {
      const { data, error } = await db.from("access_codes").select("*")
        .order("created_at", { ascending: false });
      if (error) return json({ error: error.message }, 500);
      const { data: used } = await db.from("payments")
        .select("id, access_code, name, phone, status, created_at")
        .not("access_code", "is", null)
        .order("created_at", { ascending: false });
      return json({ codes: data, used: used ?? [] });
    }
    // [count] new codes, each good for one phone. No look-alike letters
    // (0/O, 1/I/L).
    case "code_create": {
      const count = Math.trunc(Number(body.count));
      if (!(count >= 1 && count <= 200)) {
        return json({ error: "Between 1 and 200 codes" }, 400);
      }
      const note = (body.note ?? "").toString().trim().slice(0, 200);
      const abc = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
      const made = new Set<string>();
      while (made.size < count) {
        const bytes = crypto.getRandomValues(new Uint8Array(8));
        made.add(Array.from(bytes, (b) => abc[b % abc.length]).join(""));
      }
      const codes = [...made];
      const { error } = await db.from("access_codes").insert(
        codes.map((code) => ({ code, max_uses: 1, note: note || null })),
      );
      if (error) return json({ error: error.message }, 500);
      return json({ codes });
    }
    // Stops an unused code. A used one is taken back by locking its phone
    // (reject, like any free access).
    case "code_revoke": {
      const { error } = await db.from("access_codes").update({ revoked: true })
        .eq("code", normalize(body.code ?? ""));
      if (error) return json({ error: error.message }, 500);
      return json({ ok: true });
    }
    // The admin's private note on a student.
    case "note": {
      const note = (body.note ?? "").toString().trim().slice(0, 1000);
      const { error } = await db.from("payments")
        .update({ note: note || null }).eq("id", body.id);
      if (error) return json({ error: error.message }, 500);
      return json({ ok: true });
    }
    // Student changed phones: the old phone locks when it next goes online.
    case "move": {
      const device = normalize(body.device_code ?? "");
      if (device.length !== 10) return json({ error: "bad device code" }, 400);
      const { data: p } = await db.from("payments").select("*")
        .eq("id", body.id).single();
      if (!p || p.status !== "approved") return json({ error: "not approved" }, 400);
      await db.from("payments").update({
        device_code: device,
        old_devices: [...p.old_devices, p.device_code],
        unlock_code: await unlockCode(device),
      }).eq("id", p.id);
      return json({ ok: true });
    }
    default:
      return json({ error: "unknown action" }, 400);
  }
});
