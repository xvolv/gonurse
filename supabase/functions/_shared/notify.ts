// Push alerts to the admin phones through Firebase Cloud Messaging (HTTP v1).
// Does nothing until the FCM_SERVICE_ACCOUNT secret is set.
import { db } from "./core.ts";

type Account = { project_id: string; client_email: string; private_key: string };

let cached: { token: string; until: number } | undefined;

const b64url = (bytes: Uint8Array | string) =>
  btoa(typeof bytes === "string" ? bytes : String.fromCharCode(...bytes))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function accessToken(acc: Account): Promise<string> {
  if (cached && cached.until > Date.now() + 60_000) return cached.token;
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: acc.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = acc.private_key.replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claims}`),
  ));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${head}.${claims}.${b64url(sig)}`,
    }),
  });
  const json = await res.json();
  cached = { token: json.access_token, until: Date.now() + json.expires_in * 1000 };
  return cached.token;
}

/** Sends a notification to every admin phone. Never throws. */
export async function notifyAdmins(
  title: string,
  body: string,
  data: Record<string, string> = {},
) {
  try {
    const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
    if (!raw) return;
    const acc = JSON.parse(raw) as Account;
    const { data: devices } = await db.from("admin_devices").select("token");
    if (!devices?.length) return;
    const token = await accessToken(acc);
    await Promise.all(devices.map(async ({ token: to }) => {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${acc.project_id}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${token}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: to,
              notification: { title, body },
              data,
              android: { priority: "high", notification: { channel_id: "payments" } },
            },
          }),
        },
      );
      // The app was uninstalled or the token changed: forget it.
      if (res.status === 404 || res.status === 400) {
        await db.from("admin_devices").delete().eq("token", to);
      }
    }));
  } catch (e) {
    console.error("notify failed", e);
  }
}
