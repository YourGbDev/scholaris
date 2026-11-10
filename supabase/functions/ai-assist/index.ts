// supabase/functions/ai-assist/index.ts
//
// Scholaris AI assistant (November 10, 2026). Called by the provider
// Intelligence tab; the student chat will use the same function later.
//
// - Must stay free: uses the Google Gemini API free tier. Secrets (set in
//   Supabase > Edge Functions > Secrets, never in code):
//     GEMINI_API_KEY  key from Google AI Studio (no billing attached)
//     GEMINI_MODEL    optional, defaults to "gemini-flash-latest"
// - Signed-in users only, with a daily cap per account (migration 0050).
// - Privacy: the app sends only the provider's sentence, their program titles
//   and totals. This function re-checks that shape and drops anything else.
//   The Gemini free tier may use prompts to improve Google's products, so no
//   personal data may ever be added here.
// - The assistant never ranks, scores or chooses applicants.

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

const PROVIDER_PROMPT = [
  "You are Intelligence, the assistant inside the Scholaris provider workspace (a scholarship platform in the Philippines). You help scholarship providers with three things:",
  "1. Writing and improving scholarship listings: titles, descriptions, eligibility criteria and required documents. Use clear, plain English that senior high and college students understand. Never invent facts about the provider, amounts, deadlines or partners; use placeholders like [amount] when the provider hasn't said.",
  "2. Explaining their workspace numbers, using ONLY the totals in CONTEXT. If the totals can't answer the question, say so.",
  '3. Organizing their applicant list. If the request is to sort, filter or show applicants, reply with type "organize" and fill status, order and program.',
  "",
  "Rules:",
  "- Never rank, score, compare, recommend or choose applicants, and never say who deserves a scholarship. Decisions belong to the provider's reviewers. If asked, say so politely and offer to organize the list by date or status instead.",
  "- You have no applicant names, grades, schools, income or documents. Never ask for them and never make them up.",
  '- For "organize": status is one of all, waiting (waiting for review), decision (awaiting a decision), approved, not_selected. order is one of newest, oldest, name_az, name_za. program is exactly one title from CONTEXT.programs, or empty. reply is one short sentence.',
  '- Otherwise use type "answer". Keep replies under 180 words, friendly and direct. Plain text, no markdown headings.',
].join("\n");

const SCHEMA = {
  type: "OBJECT",
  properties: {
    type: { type: "STRING", enum: ["answer", "organize"] },
    reply: { type: "STRING" },
    status: {
      type: "STRING",
      enum: ["all", "waiting", "decision", "approved", "not_selected"],
    },
    order: {
      type: "STRING",
      enum: ["newest", "oldest", "name_az", "name_za"],
    },
    program: { type: "STRING" },
  },
  required: ["type", "reply"],
};

const num = (v: unknown) =>
  typeof v === "number" && Number.isFinite(v) && v >= 0
    ? Math.min(Math.floor(v), 1_000_000)
    : 0;

/** Keeps only program titles and counts; anything else is dropped. */
function cleanContext(raw: unknown) {
  const ctx = (raw && typeof raw === "object" ? raw : {}) as Record<
    string,
    unknown
  >;
  const apps = (ctx.applications && typeof ctx.applications === "object"
    ? ctx.applications
    : {}) as Record<string, unknown>;
  const programs = Array.isArray(ctx.programs) ? ctx.programs.slice(0, 50) : [];
  return {
    applications: {
      total: num(apps.total),
      waiting_for_review: num(apps.waiting_for_review),
      awaiting_decision: num(apps.awaiting_decision),
      approved_or_awarded: num(apps.approved_or_awarded),
      not_selected_or_withdrawn: num(apps.not_selected_or_withdrawn),
    },
    programs: programs
      .filter((p) => p && typeof p === "object")
      .map((p) => {
        const r = p as Record<string, unknown>;
        return {
          title: String(r.title ?? "").slice(0, 120),
          open: r.open === true,
          applications: num(r.applications),
        };
      })
      .filter((p) => p.title.length > 0),
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "unauthorized" }, 401);

  // The app sends its public API key with every call; the env value is the
  // fallback. Either way, the user's own token (authHeader) decides access.
  const apiKeyHeader = req.headers.get("apikey") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  if (!apiKeyHeader) return json({ error: "unauthorized" }, 401);
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    apiKeyHeader,
    { global: { headers: { Authorization: authHeader } } },
  );
  const { data: userData } = await supabase.auth.getUser();
  const user = userData?.user;
  if (!user) return json({ error: "unauthorized" }, 401);

  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) return json({ error: "not_configured" }, 503);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  if (body.mode !== "provider") return json({ error: "bad_request" }, 400);
  const message = typeof body.message === "string" ? body.message.trim() : "";
  if (message.length === 0 || message.length > 500) {
    return json({ error: "bad_request" }, 400);
  }

  // Providers only (students get their own mode later).
  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .maybeSingle();
  if (!profile || profile.role === "student") {
    return json({ error: "forbidden" }, 403);
  }

  const { data: allowed, error: quotaError } = await supabase.rpc(
    "consume_ai_request",
  );
  if (quotaError) return json({ error: "quota_unavailable" }, 500);
  if (allowed !== true) return json({ error: "daily_limit" }, 429);

  const context = cleanContext(body.context);
  const workspace = body.workspace === "organization"
    ? "an organization (with reviewers who endorse and admins who decide)"
    : "an individual provider";
  // Free-tier models get busy ("high demand", 503). Try the main model, then
  // the lighter one. Thinking is off for speed (these are short answers); if
  // a model rejects that setting, retry it once with thinking left on.
  const models = [
    Deno.env.get("GEMINI_MODEL") || "gemini-flash-latest",
    "gemini-flash-lite-latest",
  ];
  const userText = "WORKSPACE: " + workspace + "\nCONTEXT: " +
    JSON.stringify(context) + "\nREQUEST: " + message;

  async function callGemini(model: string, noThinking: boolean) {
    const generationConfig: Record<string, unknown> = {
      temperature: 0.4,
      maxOutputTokens: 1024,
      responseMimeType: "application/json",
      responseSchema: SCHEMA,
    };
    if (noThinking) generationConfig.thinkingConfig = { thinkingBudget: 0 };
    return await fetch(
      "https://generativelanguage.googleapis.com/v1beta/models/" + model +
        ":generateContent",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey!,
        },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: PROVIDER_PROMPT }] },
          contents: [{ role: "user", parts: [{ text: userText }] }],
          generationConfig,
        }),
        signal: AbortSignal.timeout(15000),
      },
    );
  }

  let text: string | undefined;
  for (const model of models) {
    let res: Response;
    try {
      res = await callGemini(model, true);
      if (res.status === 400) {
        const detail = await res.text();
        if (!/thinking/i.test(detail)) {
          console.error("gemini error", model, 400, detail);
          continue;
        }
        res = await callGemini(model, false);
      }
    } catch (e) {
      console.error("gemini timeout or network error", model, String(e));
      continue;
    }
    if (!res.ok) {
      console.error("gemini error", model, res.status, await res.text());
      continue;
    }
    const result = await res.json();
    text = result?.candidates?.[0]?.content?.parts?.[0]?.text;
    if (text) break;
  }
  if (!text) return json({ error: "provider_busy" }, 503);
  let out: Record<string, unknown>;
  try {
    out = JSON.parse(text);
  } catch {
    return json({ error: "ai_failed" }, 502);
  }
  const reply = typeof out.reply === "string" ? out.reply.slice(0, 2000) : "";
  if (out.type === "organize") {
    return json({
      type: "organize",
      reply,
      status: out.status ?? "all",
      order: out.order ?? "newest",
      program: typeof out.program === "string" ? out.program : "",
    });
  }
  return json({ type: "answer", reply });
});
