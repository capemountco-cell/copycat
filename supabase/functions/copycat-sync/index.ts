// copycat-sync: cloud backup and sync for the Copycat iOS app.
// Deployed to the Supabase project as the `copycat-sync` edge function (verify_jwt off;
// the function authenticates each install with its own secret).
// The service-role key never leaves the server.
import { createClient } from "npm:@supabase/supabase-js@2";

const MAX_BODY_BYTES = 2_000_000;
const MAX_CHANGES = 1000;
const OVERLAP_MS = 5_000;
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

const ID_PATTERN = /^[A-Za-z0-9-]{16,64}$/;
const UUID_PATTERN = /^[0-9a-fA-F-]{36}$/;

type Change = { id: string; kind: string; payload: unknown; updatedAt: string; deleted?: boolean };

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { ok: false, error: "Use POST." });

  const raw = await req.text();
  if (raw.length > MAX_BODY_BYTES) return json(413, { ok: false, error: "Too much to sync at once." });

  let body: { action?: string; deviceId?: string; deviceSecret?: string; since?: string | null; changes?: Change[] };
  try {
    body = JSON.parse(raw);
  } catch {
    return json(400, { ok: false, error: "Invalid JSON." });
  }
  const { action, deviceId, deviceSecret } = body;
  if (!deviceId || !ID_PATTERN.test(deviceId) || !deviceSecret || deviceSecret.length < 24 || deviceSecret.length > 128) {
    return json(400, { ok: false, error: "Missing or invalid device credentials." });
  }

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const secretHash = await sha256(deviceSecret);
  const { data: account, error: readError } = await db
    .from("copycat_accounts")
    .select("secret_hash")
    .eq("device_id", deviceId)
    .maybeSingle();
  if (readError) return json(500, { ok: false, error: "Could not reach the backup." });
  if (account && !timingSafeEqual(account.secret_hash, secretHash)) {
    return json(403, { ok: false, error: "This recovery code doesn't match the backup." });
  }

  if (action === "delete") {
    if (account) await db.from("copycat_accounts").delete().eq("device_id", deviceId);
    return json(200, { ok: true });
  }
  if (action !== "sync") return json(400, { ok: false, error: "Unknown action." });

  const now = new Date();
  const nowIso = now.toISOString();
  if (!account) {
    const { error } = await db.from("copycat_accounts").insert({ device_id: deviceId, secret_hash: secretHash });
    if (error) return json(500, { ok: false, error: "Could not create the backup." });
  } else {
    await db.from("copycat_accounts").update({ last_seen_at: nowIso }).eq("device_id", deviceId);
  }

  const changes = Array.isArray(body.changes) ? body.changes : [];
  if (changes.length > MAX_CHANGES) return json(413, { ok: false, error: "Too many changes at once." });
  const valid = changes.filter(
    (c) =>
      c && typeof c.id === "string" && UUID_PATTERN.test(c.id) &&
      (c.kind === "clip" || c.kind === "category") &&
      typeof c.updatedAt === "string" && !Number.isNaN(Date.parse(c.updatedAt)) &&
      c.payload && typeof c.payload === "object",
  );

  if (valid.length > 0) {
    const ids = valid.map((c) => c.id);
    const { data: current, error } = await db
      .from("copycat_items")
      .select("id, updated_at")
      .eq("device_id", deviceId)
      .in("id", ids);
    if (error) return json(500, { ok: false, error: "Could not read the backup." });
    const known = new Map((current ?? []).map((r) => [r.id as string, Date.parse(r.updated_at as string)]));
    // Last writer wins: keep an incoming change only if it is newer than what the server has.
    const rows = valid
      .filter((c) => {
        const existing = known.get(c.id.toLowerCase()) ?? known.get(c.id);
        return existing === undefined || Date.parse(c.updatedAt) > existing;
      })
      .map((c) => ({
        device_id: deviceId,
        id: c.id,
        kind: c.kind,
        payload: c.payload,
        updated_at: new Date(c.updatedAt).toISOString(),
        deleted: c.deleted === true,
        synced_at: nowIso,
      }));
    if (rows.length > 0) {
      const { error: writeError } = await db.from("copycat_items").upsert(rows);
      if (writeError) return json(500, { ok: false, error: "Could not save your changes." });
    }
  }

  let query = db
    .from("copycat_items")
    .select("id, kind, payload, updated_at, deleted")
    .eq("device_id", deviceId)
    .order("synced_at", { ascending: true })
    .limit(5000);
  if (body.since && !Number.isNaN(Date.parse(body.since))) query = query.gt("synced_at", body.since);
  const { data: items, error: listError } = await query;
  if (listError) return json(500, { ok: false, error: "Could not read the backup." });

  // The cursor overlaps a few seconds so a write that lands mid-request is fetched next time;
  // applying an item twice is harmless because the app keeps the newer copy.
  const cursor = new Date(now.getTime() - OVERLAP_MS).toISOString();
  return json(200, {
    ok: true,
    cursor,
    items: (items ?? []).map((r) => ({
      id: r.id,
      kind: r.kind,
      payload: r.payload,
      updatedAt: r.updated_at,
      deleted: r.deleted,
    })),
  });
});
