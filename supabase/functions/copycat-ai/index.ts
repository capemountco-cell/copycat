// copycat-ai: "Break it down" and "Brain dump" for Copycat to-dos.
// Deployed as the `copycat-ai` edge function (verify_jwt off). Each install proves who it is
// with the same device id + secret it uses for backup. The OpenAI key lives only in the
// function's secrets (COPYCAT_OPENAI_KEY) and never reaches the phone.
// COPYCAT_OPENAI_MODEL is optional; it defaults to DEFAULT_MODEL.
import { createClient } from "npm:@supabase/supabase-js@2";

const MAX_TEXT = 4000;
const DAILY_LIMIT = 150;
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

const DEFAULT_MODEL = "gpt-4o-mini";

// Asks OpenAI for a JSON object with one string-array field, enforced by a strict JSON schema.
async function askForList(apiKey: string, system: string, user: string, field: string): Promise<string[]> {
  const res = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { "Authorization": `Bearer ${apiKey}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: Deno.env.get("COPYCAT_OPENAI_MODEL") || DEFAULT_MODEL,
      messages: [{ role: "system", content: system }, { role: "user", content: user }],
      response_format: {
        type: "json_schema",
        json_schema: {
          name: field,
          strict: true,
          schema: {
            type: "object",
            properties: { [field]: { type: "array", items: { type: "string" } } },
            required: [field],
            additionalProperties: false,
          },
        },
      },
    }),
  });
  if (res.status === 401) throw new AIError(503, "no_key", "AI isn't set up on the server yet.");
  if (res.status === 429) throw new AIError(429, undefined, "Busy right now. Try again in a minute.");
  if (!res.ok) throw new AIError(502, undefined, "The AI didn't answer. Try again.");
  const data = await res.json();
  const message = data?.choices?.[0]?.message;
  if (!message || message.refusal || !message.content) throw new AIError(422, undefined, "Couldn't work with that one.");
  const parsed = JSON.parse(message.content);
  const list = Array.isArray(parsed?.[field]) ? parsed[field] : [];
  return list.filter((x: unknown): x is string => typeof x === "string").map((x: string) => x.trim()).filter(Boolean);
}

class AIError extends Error {
  constructor(public status: number, public code: string | undefined, message: string) {
    super(message);
  }
}

const DETAIL: Record<string, string> = {
  few: "Use 3 to 4 broad steps.",
  normal: "Use 4 to 7 steps.",
  many: "Use 7 to 12 small, concrete steps; split anything that takes more than a few minutes.",
};

const BREAKDOWN_SYSTEM = `You help people get started on a to-do by splitting it into steps they can tick off one at a time.
Write each step as a short imperative phrase (at most about 10 words), in the same language as the to-do.
Put the steps in the order they would be done. Do not number them and do not add commentary.
If the to-do is already a single tiny action, return just one or two steps.`;

const COMPILE_SYSTEM = `You turn a messy brain dump into a clean list of separate to-dos.
Each to-do is one short actionable line (at most about 12 words), in the same language as the input.
Keep every distinct thing the person mentioned, merge duplicates, drop filler and feelings that are not tasks.
Keep useful details such as names, times and amounts inside the to-do they belong to. Do not invent tasks.`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { ok: false, error: "Use POST." });

  let body: { action?: string; deviceId?: string; deviceSecret?: string; text?: string; detail?: string; context?: string };
  try {
    body = JSON.parse(await req.text());
  } catch {
    return json(400, { ok: false, error: "Invalid JSON." });
  }
  const { action, deviceId, deviceSecret } = body;
  if (!deviceId || !ID_PATTERN.test(deviceId) || !deviceSecret || deviceSecret.length < 24 || deviceSecret.length > 128) {
    return json(400, { ok: false, error: "Missing or invalid device credentials." });
  }
  if (action !== "breakdown" && action !== "compile" && action !== "status") {
    return json(400, { ok: false, error: "Unknown action." });
  }

  const apiKey = Deno.env.get("COPYCAT_OPENAI_KEY");
  if (action === "status") return json(200, { ok: true, ready: !!apiKey });

  const text = (body.text ?? "").trim();
  if (!text) return json(400, { ok: false, error: "Nothing to work with." });
  if (text.length > MAX_TEXT) return json(413, { ok: false, error: "That's a bit long. Try a shorter piece." });
  if (!apiKey) return json(503, { ok: false, code: "no_key", error: "AI isn't set up on the server yet." });

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const secretHash = await sha256(deviceSecret);
  const { data: account, error: readError } = await db
    .from("copycat_accounts").select("secret_hash").eq("device_id", deviceId).maybeSingle();
  if (readError) return json(500, { ok: false, error: "Could not reach the server." });
  if (account && !timingSafeEqual(account.secret_hash, secretHash)) {
    return json(403, { ok: false, error: "This device's code doesn't match." });
  }
  if (!account) {
    const { error } = await db.from("copycat_accounts").insert({ device_id: deviceId, secret_hash: secretHash });
    if (error) return json(500, { ok: false, error: "Could not register this device." });
  }

  const { data: used, error: usageError } = await db.rpc("copycat_ai_take", { p_device: deviceId, p_limit: DAILY_LIMIT });
  if (usageError) return json(500, { ok: false, error: "Could not reach the server." });
  if (used === false) return json(429, { ok: false, error: "You've hit today's limit. Try again tomorrow." });

  try {
    if (action === "breakdown") {
      const detail = DETAIL[body.detail ?? "normal"] ?? DETAIL.normal;
      const context = (body.context ?? "").trim().slice(0, 1000);
      const prompt = `To-do: ${text}` + (context ? `\nSteps already listed (don't repeat them):\n${context}` : "") + `\n\n${detail}`;
      const steps = await askForList(apiKey, BREAKDOWN_SYSTEM, prompt, "steps");
      return json(200, { ok: true, steps: steps.slice(0, 15) });
    }
    const tasks = await askForList(apiKey, COMPILE_SYSTEM, text, "tasks");
    return json(200, { ok: true, tasks: tasks.slice(0, 40) });
  } catch (err) {
    if (err instanceof AIError) return json(err.status, { ok: false, code: err.code, error: err.message });
    return json(500, { ok: false, error: "Something went wrong." });
  }
});
