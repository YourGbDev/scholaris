// supabase/functions/ai-assist/index.ts
//
// Scholaris AI assistant. One function serves two modes:
//   - "provider": the provider Intelligence tab (listings help, explaining
//     workspace totals, organizing applicants).
//   - "student": the student Chat companion (questions about scholarships,
//     documents and applying, answered from public listings).
//
// AI service, chosen by secrets (Supabase > Edge Functions > Secrets, never
// in code). Any OpenAI-compatible API works (OpenAI, Groq, OpenRouter,
// DeepSeek, Together...), as does Google Gemini:
//   AI_API_KEY         key for an OpenAI-compatible API
//   AI_BASE_URL        its base URL, default https://api.openai.com/v1
//   AI_MODEL           model name, default gpt-4o-mini
//   AI_FALLBACK_MODEL  optional second model, tried when the first is busy
//   GEMINI_API_KEY     Google AI Studio key (used when AI_API_KEY is unset,
//                      or when AI_PROVIDER=gemini)
//   GEMINI_MODEL       default gemini-flash-latest (fallback: flash-lite)
//   AI_PROVIDER        optional: "openai" or "gemini" to force one
//
// - Signed-in users only, with a daily cap per account (migration 0050).
// - Privacy: the app sends only the user's message, a short conversation
//   history, and public data (provider: program titles and totals; student:
//   public scholarship listings). This function re-checks that shape and
//   drops anything else. Never add personal data (income, grades, IDs,
//   documents, names) to prompts.
// - The assistant never ranks, scores or chooses applicants, and never
//   promises a student a scholarship.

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

// ---------------------------------------------------------------------------
// Prompts
// ---------------------------------------------------------------------------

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
  "",
  'Reply with only a JSON object: {"type": "answer" or "organize", "reply": string, "status": string, "order": string, "program": string}.',
].join("\n");

function studentPrompt(name: string) {
  return [
    "You are " + name +
    ", the friendly Scholaris companion for Filipino senior high and college students looking for scholarships.",
    "You help with: which scholarships are open and what they ask for, deadlines, required documents and how to prepare them, eligibility questions, and how to apply in the Scholaris app (Discover to find, the Tracker to follow applications, the Vault to save documents once).",
    "",
    "Rules:",
    "- For facts about specific scholarships (names, providers, amounts, deadlines, requirements, slots) use ONLY the LISTINGS given. If something isn't in LISTINGS, say you don't have that information and suggest checking Discover or the listing itself. Never invent scholarships, amounts, deadlines, links or requirements.",
    "- LISTINGS marked matches_profile are ones the app already found for this student; prefer them when asked what fits.",
    "- Never promise a student will get a scholarship or guess their chances. Providers decide.",
    "- Never ask for personal details (income, ID numbers, address, school records). If the student shares any, don't repeat it back.",
    "- General advice is fine (how to request a transcript or certificate of enrollment, writing a short essay, staying organized), but say when something depends on the school or provider.",
    "- Answer in the student's language: English, Filipino or Taglish. Be warm, short and clear: under 150 words, plain text, no markdown headings.",
    "- listing_ids: up to 3 ids from LISTINGS that your answer is about, or an empty list.",
    "",
    'Reply with only a JSON object: {"reply": string, "listing_ids": [string]}.',
  ].join("\n");
}

const PROVIDER_SCHEMA = {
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

const STUDENT_SCHEMA = {
  type: "OBJECT",
  properties: {
    reply: { type: "STRING" },
    listing_ids: { type: "ARRAY", items: { type: "STRING" } },
  },
  required: ["reply"],
};

// ---------------------------------------------------------------------------
// Input cleaning: keep only the expected public fields.
// ---------------------------------------------------------------------------

const num = (v: unknown) =>
  typeof v === "number" && Number.isFinite(v) && v >= 0
    ? Math.min(Math.floor(v), 100_000_000)
    : 0;
const str = (v: unknown, max: number) =>
  typeof v === "string" ? v.trim().slice(0, max) : "";
const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function obj(raw: unknown): Record<string, unknown> {
  return raw && typeof raw === "object" && !Array.isArray(raw)
    ? raw as Record<string, unknown>
    : {};
}

function cleanProviderContext(raw: unknown) {
  const ctx = obj(raw);
  const apps = obj(ctx.applications);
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
      .map(obj)
      .map((r) => ({
        title: str(r.title, 120),
        open: r.open === true,
        applications: num(r.applications),
      }))
      .filter((p) => p.title.length > 0),
  };
}

function cleanListings(raw: unknown) {
  const list = Array.isArray(raw) ? raw.slice(0, 15) : [];
  return list
    .map(obj)
    .filter((r) => typeof r.id === "string" && UUID.test(r.id))
    .map((r) => ({
      id: r.id as string,
      title: str(r.title, 120),
      provider: str(r.provider, 80),
      description: str(r.description, 400),
      deadline: str(r.deadline, 10),
      amount_php: num(r.amount_php),
      coverage: str(r.coverage, 60),
      frequency: str(r.frequency, 20),
      grade_requirement: str(r.grade_requirement, 40),
      year_levels: Array.isArray(r.year_levels)
        ? r.year_levels.slice(0, 12).map(num)
        : [],
      courses: Array.isArray(r.courses)
        ? r.courses.slice(0, 10).map((c) => str(c, 60)).filter(Boolean)
        : [],
      location: str(r.location, 60),
      monthly_income_limit_php: num(r.monthly_income_limit_php),
      for_pwd: r.for_pwd === true,
      for_indigenous: r.for_indigenous === true,
      slots: num(r.slots),
      matches_profile: r.matches_profile === true,
    }))
    .filter((l) => l.title.length > 0);
}

type Turn = { role: "user" | "assistant"; text: string };

function cleanHistory(raw: unknown): Turn[] {
  const list = Array.isArray(raw) ? raw.slice(-6) : [];
  return list
    .map(obj)
    .filter((t) => t.role === "user" || t.role === "assistant")
    .map((t) => ({
      role: t.role as "user" | "assistant",
      text: str(t.text, 600),
    }))
    .filter((t) => t.text.length > 0);
}

// ---------------------------------------------------------------------------
// AI backends
// ---------------------------------------------------------------------------

type Generated = { text?: string; busy: boolean };

async function generateOpenAI(
  system: string,
  turns: Turn[],
): Promise<Generated> {
  const key = Deno.env.get("AI_API_KEY")!;
  const base = (Deno.env.get("AI_BASE_URL") || "https://api.openai.com/v1")
    .replace(/\/+$/, "");
  const models = [
    Deno.env.get("AI_MODEL") || "gpt-4o-mini",
    Deno.env.get("AI_FALLBACK_MODEL") || "",
  ].filter(Boolean);
  let busy = false;
  for (const model of models) {
    try {
      const res = await fetch(base + "/chat/completions", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer " + key,
        },
        body: JSON.stringify({
          model,
          temperature: 0.4,
          max_tokens: 900,
          response_format: { type: "json_object" },
          messages: [
            { role: "system", content: system },
            ...turns.map((t) => ({ role: t.role, content: t.text })),
          ],
        }),
        signal: AbortSignal.timeout(20000),
      });
      if (!res.ok) {
        busy = busy || res.status === 429 || res.status >= 500;
        console.error("ai error", model, res.status, await res.text());
        continue;
      }
      const data = await res.json();
      const text = data?.choices?.[0]?.message?.content;
      if (typeof text === "string" && text.trim()) return { text, busy };
    } catch (e) {
      busy = true;
      console.error("ai timeout or network error", model, String(e));
    }
  }
  return { busy };
}

async function generateGemini(
  system: string,
  turns: Turn[],
  schema: unknown,
): Promise<Generated> {
  const key = Deno.env.get("GEMINI_API_KEY")!;
  const models = [
    Deno.env.get("GEMINI_MODEL") || "gemini-flash-latest",
    "gemini-flash-lite-latest",
  ];
  const contents = turns.map((t) => ({
    role: t.role === "assistant" ? "model" : "user",
    parts: [{ text: t.text }],
  }));

  async function call(model: string, noThinking: boolean) {
    const generationConfig: Record<string, unknown> = {
      temperature: 0.4,
      maxOutputTokens: 1024,
      responseMimeType: "application/json",
      responseSchema: schema,
    };
    // Thinking off for speed (short answers); some models reject this, so
    // the caller retries once without it.
    if (noThinking) generationConfig.thinkingConfig = { thinkingBudget: 0 };
    return await fetch(
      "https://generativelanguage.googleapis.com/v1beta/models/" + model +
        ":generateContent",
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: system }] },
          contents,
          generationConfig,
        }),
        signal: AbortSignal.timeout(15000),
      },
    );
  }

  let busy = false;
  for (const model of models) {
    let res: Response;
    try {
      res = await call(model, true);
      if (res.status === 400) {
        const detail = await res.text();
        if (!/thinking/i.test(detail)) {
          console.error("gemini error", model, 400, detail);
          continue;
        }
        res = await call(model, false);
      }
    } catch (e) {
      busy = true;
      console.error("gemini timeout or network error", model, String(e));
      continue;
    }
    if (!res.ok) {
      busy = busy || res.status === 429 || res.status >= 500;
      console.error("gemini error", model, res.status, await res.text());
      continue;
    }
    const result = await res.json();
    const text = result?.candidates?.[0]?.content?.parts?.[0]?.text;
    if (typeof text === "string" && text.trim()) return { text, busy };
  }
  return { busy };
}

function backend(): "openai" | "gemini" | null {
  const forced = (Deno.env.get("AI_PROVIDER") || "").toLowerCase();
  const hasOpenAI = !!Deno.env.get("AI_API_KEY");
  const hasGemini = !!Deno.env.get("GEMINI_API_KEY");
  if (forced === "openai") return hasOpenAI ? "openai" : null;
  if (forced === "gemini") return hasGemini ? "gemini" : null;
  if (hasOpenAI) return "openai";
  if (hasGemini) return "gemini";
  return null;
}

/** Parses the model's JSON, tolerating code fences around it. */
function parseJson(text: string): Record<string, unknown> | null {
  const trimmed = text.trim().replace(/^[^{]*/, "").replace(/[^}]*$/, "");
  try {
    return obj(JSON.parse(trimmed));
  } catch {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Handler
// ---------------------------------------------------------------------------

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

  const which = backend();
  if (!which) return json({ error: "not_configured" }, 503);

  let body: Record<string, unknown>;
  try {
    body = obj(await req.json());
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  const mode = body.mode;
  if (mode !== "provider" && mode !== "student") {
    return json({ error: "bad_request" }, 400);
  }
  const message = str(body.message, 500);
  if (message.length === 0) return json({ error: "bad_request" }, 400);

  // Each mode is for its own kind of account.
  const { data: profile } = await supabase
    .from("profiles")
    .select("role")
    .eq("id", user.id)
    .maybeSingle();
  const isStudent = profile?.role === "student";
  if (!profile || (mode === "student") !== isStudent) {
    return json({ error: "forbidden" }, 403);
  }

  const { data: allowed, error: quotaError } = await supabase.rpc(
    "consume_ai_request",
  );
  if (quotaError) return json({ error: "quota_unavailable" }, 500);
  if (allowed !== true) return json({ error: "daily_limit" }, 429);

  let system: string;
  let schema: unknown;
  let userText: string;
  let listingIds = new Set<string>();
  if (mode === "provider") {
    const workspace = body.workspace === "organization"
      ? "an organization (with reviewers who endorse and admins who decide)"
      : "an individual provider";
    system = PROVIDER_PROMPT;
    schema = PROVIDER_SCHEMA;
    userText = "WORKSPACE: " + workspace + "\nCONTEXT: " +
      JSON.stringify(cleanProviderContext(body.context)) + "\nREQUEST: " +
      message;
  } else {
    const name = body.companion === "Ari" ? "Ari" : "Ariel";
    const listings = cleanListings(obj(body.context).listings);
    listingIds = new Set(listings.map((l) => l.id));
    system = studentPrompt(name);
    schema = STUDENT_SCHEMA;
    userText = "TODAY: " + new Date().toISOString().slice(0, 10) +
      "\nLISTINGS: " + JSON.stringify(listings) + "\nQUESTION: " + message;
  }
  const turns: Turn[] = [
    ...cleanHistory(body.history),
    { role: "user", text: userText },
  ];

  const generated = which === "openai"
    ? await generateOpenAI(system, turns)
    : await generateGemini(system, turns, schema);
  if (!generated.text) {
    return json({ error: generated.busy ? "provider_busy" : "ai_failed" }, 503);
  }
  const out = parseJson(generated.text);
  if (!out) return json({ error: "ai_failed" }, 502);
  const reply = str(out.reply, 2000);

  if (mode === "student") {
    const ids = Array.isArray(out.listing_ids)
      ? out.listing_ids.filter((id): id is string =>
        typeof id === "string" && listingIds.has(id)
      ).slice(0, 3)
      : [];
    return json({ type: "answer", reply, listing_ids: ids });
  }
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
