// Admin app: push Telebirr SMS, approve, reject, move a student to a new
// phone. Only signed-in admins. Deployed with --no-verify-jwt; the user's
// token is checked here.
import {
  approve, cors, db, json, normalize, parseSms, redact, tryMatch, unlockCode,
} from "../_shared/core.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  const token = req.headers.get("Authorization")?.replace(/^Bearer /, "") ?? "";
  const { data: { user } } = await db.auth.getUser(token);
  if (!user) return json({ error: "not signed in" }, 401);
  const { data: admin } = await db.from("admins").select("user_id")
    .eq("user_id", user.id).maybeSingle();
  if (!admin) return json({ error: "not an admin" }, 403);

  const body = await req.json();
  switch (body.action) {
    // A batch of SMS from the phone, live or from an inbox rescan.
    case "sms": {
      const results = [];
      for (const m of body.messages ?? []) {
        const parsed = parseSms(m.body ?? "");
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
      await approve(p.id, p.device_code, "admin");
      return json({ ok: true });
    }
    case "reject": {
      await db.from("payments").update({
        status: "rejected",
        reason: body.reason ?? null,
        decided_by: "admin",
        decided_at: new Date().toISOString(),
        unlock_code: null,
      }).eq("id", body.id);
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
