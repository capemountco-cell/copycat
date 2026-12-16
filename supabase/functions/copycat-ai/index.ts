// copycat-ai: "Break it down" and "Brain dump" for Copycat to-dos.
// Deployed as the `copycat-ai` edge function (verify_jwt off). Each install proves who it is
// with the same device id + secret it uses for backup. The Anthropic key lives only in the
// function's secrets (ANTHROPIC_API_KEY) and never reaches the phone.
import { createClient } from "npm:@supabase/supabase-js@2";
import Anthropic from "npm:@anthropic-ai/sdk";
import { zodOutputFormat } from "npm:@anthropic-ai/sdk/helpers/zod";
import { z } from "npm:zod";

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

const StepsSchema = z.object({ steps: z.array(z.string()) });
const TasksSchema = z.object({ tasks: z.array(z.string()) });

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

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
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

  const client = new Anthropic({ apiKey });
  try {
    if (action === "breakdown") {
      const detail = DETAIL[body.detail ?? "normal"] ?? DETAIL.normal;
      const context = (body.context ?? "").trim().slice(0, 1000);
      const prompt = `To-do: ${text}` + (context ? `\nSteps already listed (don't repeat them):\n${context}` : "") + `\n\n${detail}`;
      const response = await client.messages.parse({
        model: "claude-opus-5-5",
        max_tokens: 4000,
        thinking: { type: "adaptive" },
        output_config: { effort: "low", format: zodOutputFormat(StepsSchema) },
        system: BREAKDOWN_SYSTEM,
        messages: [{ role: "user", content: prompt }],
      });
      if (response.stop_reason === "refusal" || !response.parsed_output) {
        return json(422, { ok: false, error: "Couldn't break that one down." });
      }
      const steps = response.parsed_output.steps.map((s) => s.trim()).filter(Boolean).slice(0, 15);
      return json(200, { ok: true, steps });
    }
    const response = await client.messages.parse({
      model: "claude-opus-5-5",
      max_tokens: 8000,
      thinking: { type: "adaptive" },
      output_config: { effort: "low", format: zodOutputFormat(TasksSchema) },
      system: COMPILE_SYSTEM,
      messages: [{ role: "user", content: text }],
    });
    if (response.stop_reason === "refusal" || !response.parsed_output) {
      return json(422, { ok: false, error: "Couldn't sort that into to-dos." });
    }
    const tasks = response.parsed_output.tasks.map((s) => s.trim()).filter(Boolean).slice(0, 40);
    return json(200, { ok: true, tasks });
  } catch (err) {
    if (err instanceof Anthropic.RateLimitError) return json(429, { ok: false, error: "Busy right now. Try again in a minute." });
    if (err instanceof Anthropic.AuthenticationError) return json(503, { ok: false, code: "no_key", error: "AI isn't set up on the server yet." });
    if (err instanceof Anthropic.APIError) return json(502, { ok: false, error: "The AI didn't answer. Try again." });
    return json(500, { ok: false, error: "Something went wrong." });
  }
});
