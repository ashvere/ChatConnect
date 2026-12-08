// Kai chat, online: the same job as kai-backend/main.py, run by Supabase so
// students can chat with Kai without a computer running the Python server.
// Setup: docs/KAI_ONLINE_SETUP.md.
//
// The Gemini key lives only here, as a Supabase secret. Limits:
//   - only signed-in students (checked by kai_take_message in the database)
//   - a daily and a per-minute message cap per student (same function)
//   - message and history length caps
//   - Kai's own topic rules in SYSTEM_PROMPT (wellbeing and the app only)
// A crisis message is answered first, before any limit, so a student in
// crisis always gets the SOS reply.
//
// Deploy with --no-verify-jwt: the sign-in is checked by kai_take_message.

import {
  BLOCKED_FALLBACK,
  CRISIS_KEYWORDS,
  CRISIS_TOKEN_MAP,
  SOS_FALLBACK,
  SYSTEM_PROMPT,
} from "./kai_data.ts";

const env = (name: string) => Deno.env.get(name) ?? "";

const GEMINI_API_KEY = env("GEMINI_API_KEY");
const MODEL = env("GEMINI_MODEL") || "gemini-3.5-flash-lite";
// Provided by Supabase.
const SUPABASE_URL = env("SUPABASE_URL").replace(/\/$/, "");
const SUPABASE_ANON_KEY = env("SUPABASE_ANON_KEY");

const MAX_MESSAGE_CHARS = 2000;
const MAX_HISTORY_TURNS = 20;
const MAX_TURN_CHARS = 2000;
const GEMINI_ATTEMPTS = 2;
const GEMINI_TIMEOUT_MS = 12_000;

const ACTIONS = ["NONE", "START_BREATHING", "OPEN_JOURNAL", "BOOK_APPOINTMENT"];

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });

// ---- Crisis keywords (mirrors _normalize_for_crisis in main.py) ----------

function normalizeForCrisis(text: string): string {
  const lower = text.toLowerCase().replace(/[\u2018\u2019]/g, "'");
  const cleaned = lower.replace(/[^\p{L}\p{N}'-]/gu, " ");
  const words = cleaned
    .split(/\s+/)
    .filter((w) => w)
    .map((w) => CRISIS_TOKEN_MAP[w] ?? w);
  return " " + words.join(" ") + " ";
}

const NORMALIZED_KEYWORDS = CRISIS_KEYWORDS.map((k) =>
  normalizeForCrisis(k).trim()
);

const hasCrisisKeyword = (message: string) => {
  const n = normalizeForCrisis(message);
  return NORMALIZED_KEYWORDS.some((k) => n.includes(k));
};

// ---- Supabase calls, made as the signed-in student ------------------------

async function takeMessage(token: string): Promise<string> {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/kai_take_message`, {
    method: "POST",
    headers: {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: "{}",
  });
  if (res.status === 401 || res.status === 403) return "signed_out";
  if (!res.ok) {
    // e.g. the kai_usage_limit migration wasn't run. Fail closed.
    console.warn(`kai_take_message failed: HTTP ${res.status}`);
    return "error";
  }
  return String(await res.json());
}

async function raiseCrisisAlert(token: string, alertRef: string, message: string) {
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const res = await fetch(`${SUPABASE_URL}/rest/v1/crisis_alerts`, {
        method: "POST",
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: `Bearer ${token}`,
          "Content-Type": "application/json",
          Prefer: "return=minimal",
        },
        body: JSON.stringify({
          source: "keyword",
          excerpt: message.slice(0, 500),
          alert_ref: alertRef,
        }),
      });
      // 409: the app already reported this one.
      if (res.ok || res.status === 409) return;
      console.warn(`Crisis alert refused (attempt ${attempt}/3): HTTP ${res.status}`);
      if (res.status < 500) return; // the app's own report still runs
    } catch (e) {
      console.warn(`Crisis alert failed (attempt ${attempt}/3): ${(e as Error).name}`);
    }
  }
}

// ---- Gemini ---------------------------------------------------------------

type Turn = { role: string; text: string };

/** Gemini wants alternating user/model turns that start with the student. */
function buildContents(history: Turn[], message: string) {
  const turns: [string, string][] = [];
  for (const t of history.slice(-MAX_HISTORY_TURNS)) {
    const role = t?.role === "user" ? "user" : "model";
    const text = String(t?.text ?? "").trim().slice(0, MAX_TURN_CHARS);
    if (!text) continue;
    const last = turns[turns.length - 1];
    if (last && last[0] === role) last[1] += "\n" + text;
    else turns.push([role, text]);
  }
  const last = turns[turns.length - 1];
  if (last && last[0] === "user") last[1] += "\n" + message;
  else turns.push(["user", message]);
  while (turns.length && turns[0][0] === "model") turns.shift();
  return turns.map(([role, text]) => ({ role, parts: [{ text }] }));
}

const SAFETY_SETTINGS = [
  "HARM_CATEGORY_HARASSMENT",
  "HARM_CATEGORY_HATE_SPEECH",
  "HARM_CATEGORY_SEXUALLY_EXPLICIT",
  "HARM_CATEGORY_DANGEROUS_CONTENT",
].map((category) => ({ category, threshold: "BLOCK_ONLY_HIGH" }));

const BLOCKING_FINISH = new Set(["SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII"]);

const RESPONSE_SCHEMA = {
  type: "OBJECT",
  properties: {
    reply: { type: "STRING", description: "Kai's message to the student." },
    is_crisis: {
      type: "BOOLEAN",
      description: "True if the student may be at risk of harming themselves or others.",
    },
    quick_replies: {
      type: "ARRAY",
      items: { type: "STRING" },
      description: "2-3 short tappable suggestions, each under 5 words.",
    },
    action: {
      type: "STRING",
      enum: ACTIONS,
      description:
        "An app feature to hand off to, only when the student explicitly asked for it.",
    },
  },
  required: ["reply", "is_crisis", "quick_replies", "action"],
};

type KaiReply = {
  reply: string;
  is_crisis: boolean;
  quick_replies: string[];
  action: string;
};

async function askGemini(history: Turn[], message: string): Promise<KaiReply | "blocked"> {
  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
    {
      method: "POST",
      signal: AbortSignal.timeout(GEMINI_TIMEOUT_MS),
      headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_API_KEY },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: SYSTEM_PROMPT }] },
        contents: buildContents(history, message),
        safetySettings: SAFETY_SETTINGS,
        generationConfig: {
          responseMimeType: "application/json",
          responseSchema: RESPONSE_SCHEMA,
          temperature: 0.7,
          maxOutputTokens: 4096,
        },
      }),
    },
  );
  if (!res.ok) {
    throw new Error(`Gemini HTTP ${res.status}: ${(await res.text()).slice(0, 300)}`);
  }
  const data = await res.json();
  if (data.promptFeedback?.blockReason) return "blocked";
  const candidate = data.candidates?.[0];
  if (candidate && BLOCKING_FINISH.has(candidate.finishReason)) return "blocked";
  const text = (candidate?.content?.parts ?? [])
    .map((p: { text?: string }) => p.text ?? "")
    .join("");
  const parsed = JSON.parse(text) as KaiReply;
  if (typeof parsed.reply !== "string" || typeof parsed.is_crisis !== "boolean") {
    throw new Error("Gemini reply missing fields");
  }
  return parsed;
}

// ---- Action guard -------------------------------------------------------

/**
 * Words a student uses when they really ask for each app feature (English,
 * Filipino, Hiligaynon). The model sometimes opens the breathing exercise
 * on its own, e.g. when asked for advice, so an action only goes through
 * when the student's own message asks for it. Kai's reply is kept either way.
 */
const ACTION_ASKED: Record<string, RegExp> = {
  START_BREATHING: /breath|breathe|hinga|ginhawa|calm me|kalma|relax/i,
  OPEN_JOURNAL: /journal|diary|isulat|magsulat|sulat|write/i,
  BOOK_APPOINTMENT:
    /book|appointment|schedule|iskedyul|counsel|aurine|session|meet/i,
};

function allowedAction(action: string, isCrisis: boolean, message: string) {
  if (isCrisis || !ACTIONS.includes(action) || action === "NONE") return "NONE";
  return ACTION_ASKED[action]?.test(message) ? action : "NONE";
}

// ---- Replies for limits ---------------------------------------------------

const limitReply = (reply: string) => ({
  reply,
  is_crisis: false,
  crisis_detected: false,
  quick_replies: ["Talk to a counselor", "Try a breathing exercise"],
  action: "NONE",
});

const DAILY_LIMIT_REPLY = limitReply(
  "We've talked a lot today, so I need to rest until tomorrow. If you'd like " +
    "to keep talking, Ms. Aurine is here in the app, and the journal and " +
    "breathing exercise are always open. If you're in danger, use the SOS " +
    "button or contact campus security.",
);

const MINUTE_LIMIT_REPLY = limitReply(
  "You're sending messages faster than I can keep up. Give me a moment, " +
    "then send your message again.",
);

// ---- Handler --------------------------------------------------------------

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  const path = new URL(req.url).pathname;
  if (req.method === "GET" && path.endsWith("/health")) {
    return json({ status: "ok", model: MODEL });
  }
  if (req.method !== "POST") return json({ detail: "Not found" }, 404);

  const body = await req.json().catch(() => null);
  const message = String(body?.message ?? "").trim();
  if (!message) return json({ detail: "message must not be empty" }, 400);
  if (message.length > MAX_MESSAGE_CHARS) {
    return json({ detail: `message must be ${MAX_MESSAGE_CHARS} characters or fewer` }, 400);
  }
  const history: Turn[] = Array.isArray(body?.history) ? body.history : [];
  const alertRef = typeof body?.alert_ref === "string" ? body.alert_ref : null;

  const [scheme, token] = (req.headers.get("authorization") ?? "").split(" ");
  const bearer = scheme?.toLowerCase() === "bearer" && token ? token : null;

  // Crisis first: no limit or sign-in check stands in its way.
  if (hasCrisisKeyword(message)) {
    if (bearer && alertRef && /^[0-9a-f-]{36}$/i.test(alertRef)) {
      // Runs after the reply is sent, so it never delays the SOS screen.
      const task = raiseCrisisAlert(bearer, alertRef, message);
      // deno-lint-ignore no-explicit-any
      (globalThis as any).EdgeRuntime?.waitUntil?.(task);
    }
    return json(SOS_FALLBACK);
  }

  if (!bearer) return json({ detail: "Please sign in" }, 401);
  const allowed = await takeMessage(bearer).catch(() => "error");
  switch (allowed) {
    case "ok":
      break;
    case "daily":
      return json(DAILY_LIMIT_REPLY);
    case "minute":
      return json(MINUTE_LIMIT_REPLY);
    case "signed_out":
      return json({ detail: "Please sign in" }, 401);
    case "not_student":
      return json({ detail: "Kai is for students" }, 403);
    default:
      return json({ detail: "Kai is temporarily unavailable" }, 503);
  }

  if (!GEMINI_API_KEY) {
    console.error("GEMINI_API_KEY secret is not set");
    return json({ detail: "Kai is temporarily unavailable" }, 503);
  }

  for (let attempt = 1; attempt <= GEMINI_ATTEMPTS; attempt++) {
    try {
      const parsed = await askGemini(history, message);
      if (parsed === "blocked") return json(BLOCKED_FALLBACK);
      const reply = parsed.reply.trim();
      if (!reply) throw new Error("empty reply");
      return json({
        reply,
        is_crisis: parsed.is_crisis,
        crisis_detected: false,
        quick_replies: (parsed.quick_replies ?? [])
          .map((q) => String(q).trim())
          .filter((q) => q)
          .slice(0, 3),
        action: allowedAction(parsed.action, parsed.is_crisis, message),
      });
    } catch (e) {
      // Logs the error only, never the student's message.
      console.warn(
        `Gemini call failed (attempt ${attempt}/${GEMINI_ATTEMPTS}): ${String(e).slice(0, 300)}`,
      );
    }
  }
  // The app shows its "trouble connecting" message.
  return json({ detail: "Kai is temporarily unavailable" }, 502);
});
