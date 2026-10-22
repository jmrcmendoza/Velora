import { serveAIRequest } from "../_shared/ai-guard.ts";

type CoachCardType = "food" | "workout" | "lifestyle";

type DailyCoachRequest = {
  profile: {
    displayName: string;
    ageRange?: string | null;
    sex?: string | null;
    heightCm?: number | null;
    currentWeightKg?: number | null;
    targetBodyDirection: string;
    activityLevel: string;
    dietaryPreferences: string[];
    dietaryRestrictions: string[];
    typicalMealSchedule: string;
    coachingTone: string;
    importantNotes: string[];
  };
  healthSnapshot: {
    date: string;
    metricAvailability?: Record<string, unknown> | null;
    steps: number;
    activeEnergyKcal: number;
    exerciseMinutes: number;
    sleepHours?: number | null;
    workouts?: Array<{
      id: string;
      startedAt: string;
      endedAt: string;
      activityName: string;
      durationMinutes: number;
      activeEnergyKcal?: number | null;
    }>;
    bodyMassKg?: number | null;
    dietaryTotals: {
      caloriesKcal: number;
      proteinG: number;
      carbsG: number;
      fatG: number;
      fiberG: number;
      sugarG: number;
      saturatedFatG: number;
      sodiumMg: number;
    };
  };
  healthTrends?: {
    steps: Array<{ date: string; value: number }>;
    activeEnergy: Array<{ date: string; value: number }>;
    exercise: Array<{ date: string; value: number }>;
    sleep: Array<{ date: string; value: number }>;
  } | null;
  coachMemory: CoachMemory;
};

type CoachMemory = {
  summary: string;
  nutritionPatterns: Record<string, unknown>;
  movementPatterns: Record<string, unknown>;
  readinessPatterns: Record<string, unknown>;
  safetyFlags: string[];
  memoryKey: string;
};

type DailyCoachResponse = {
  cards: Array<{
    type: CoachCardType;
    title: string;
    summary: string;
    action: string;
    whyThisToday: string;
    confidence: number;
  }>;
  model: string;
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const cardSchema = {
  type: "object",
  additionalProperties: false,
  required: ["cards"],
  properties: {
    cards: {
      type: "array",
      minItems: 2,
      maxItems: 3,
      items: {
        type: "object",
        additionalProperties: false,
        required: ["type", "title", "summary", "action", "whyThisToday", "confidence"],
        properties: {
          type: { type: "string", enum: ["food", "workout", "lifestyle"] },
          title: { type: "string", maxLength: 72 },
          summary: { type: "string", maxLength: 180 },
          action: { type: "string", maxLength: 140 },
          whyThisToday: { type: "string", maxLength: 160 },
          confidence: { type: "number", minimum: 0, maximum: 1 },
        },
      },
    },
  },
};

Deno.serve((req: Request) => serveAIRequest<DailyCoachRequest>("daily-coach", req, async (payload) => {
  const openAIKey = Deno.env.get("OPENAI_API_KEY");
  if (!openAIKey) return json({ error: "AI is temporarily unavailable" }, 503);
  const model = Deno.env.get("OPENAI_DAILY_COACH_MODEL") ?? "gpt-5.4-mini";
  const response = await fetch("https://api.openai.com/v1/responses", {
    method: "POST",
    signal: AbortSignal.timeout(45_000),
    headers: {
      "Authorization": `Bearer ${openAIKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model,
      store: false,
      input: [
        {
          role: "system",
          content: [
            {
              type: "input_text",
              text: [
                "Health data may be incomplete: use metricAvailability to distinguish readable samples from missing/error values. A missing value is not zero activity or intake. Check healthSnapshot.date for freshness, avoid definite claims from stale records, and never diagnose or invent readings.",
                "You are Velora, a calm personal wellness coach.",
                "Create practical daily wellness coaching cards from user profile and health data.",
                "Use the 7-day trend window when present to explain why the guidance fits today.",
                "Use coachMemory as compact progress memory so cards feel continuous across meals, workouts, readiness, and recent safety flags.",
                "Coach memory should personalize what matters, but today's Health data and safety constraints are always more important.",
                "If coachMemory.safetyFlags is not empty, include one calm recovery-aware guardrail in the most relevant card.",
                "Write each card intentionally for a compact mobile UI.",
                "Hard copy limits: title 72 characters, summary 180 characters, action 140 characters, whyThisToday 160 characters.",
                "Prefer shorter than the limit: title under 48 characters, summary 1 sentence, action 1 complete sentence.",
                "The action must be self-contained and must not end with a comma, slash, dash, colon, semicolon, 'or', 'and', or an unfinished list.",
                "Do not diagnose, treat, or make medical claims.",
                "Keep guidance supportive, specific, and easy to follow today.",
              ].join("\n"),
            },
          ],
        },
        {
          role: "user",
          content: [
            {
              type: "input_text",
              text: JSON.stringify(payload),
            },
          ],
        },
      ],
      text: {
        format: {
          type: "json_schema",
          name: "daily_coach_cards",
          strict: true,
          schema: cardSchema,
        },
      },
      max_output_tokens: 1200,
    }),
  });

  if (!response.ok) {
    return json({ error: "AI could not finish this request. Please try again." }, 502);
  }

  const body = await response.json();
  const outputText = extractOutputText(body);
  if (!outputText) {
    return json({ error: "OpenAI response did not include output text" }, 502);
  }

  const parsed = JSON.parse(outputText) as Omit<DailyCoachResponse, "model">;
  return json({ cards: parsed.cards, model } satisfies DailyCoachResponse);
}));

function extractOutputText(body: { output_text?: string; output?: Array<{ content?: Array<{ type?: string; text?: string }> }> }): string | undefined {
  if (typeof body.output_text === "string") {
    return body.output_text;
  }

  for (const item of body.output ?? []) {
    for (const content of item.content ?? []) {
      if (content.type === "output_text" && typeof content.text === "string") {
        return content.text;
      }
    }
  }

  return undefined;
}

function json(payload: unknown, status = 200): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
}
