import { serveAIRequest } from "../_shared/ai-guard.ts";

type InsightTone = "steady" | "attention" | "positive";

type DietCoachRequest = {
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
  mealContext: {
    summary: string;
    totals: {
      caloriesKcal: number;
      proteinG: number;
      carbsG: number;
      fatG: number;
      fiberG: number;
      sugarG: number;
      saturatedFatG: number;
      sodiumMg: number;
    };
    mealCount: number;
    contextKey: string;
  };
  latestCheckIn?: {
    energyLevel: number;
    sorenessLevel: number;
    availableMinutes: number;
    preferredIntensity: string;
    notes: string;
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

type DietCoachResponse = {
  insights: Array<{
    id: string;
    title: string;
    summary: string;
    action: string;
    systemImage: string;
    tone: InsightTone;
  }>;
  model: string;
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const insightSchema = {
  type: "object",
  additionalProperties: false,
  required: ["insights"],
  properties: {
    insights: {
      type: "array",
      minItems: 2,
      maxItems: 4,
      items: {
        type: "object",
        additionalProperties: false,
        required: ["title", "summary", "action", "systemImage", "tone"],
        properties: {
          title: { type: "string", maxLength: 72 },
          summary: { type: "string", maxLength: 180 },
          action: { type: "string", maxLength: 150 },
          systemImage: { type: "string", maxLength: 48 },
          tone: { type: "string", enum: ["steady", "attention", "positive"] },
        },
      },
    },
  },
};

Deno.serve((req: Request) => serveAIRequest<DietCoachRequest>("diet-coach", req, async (payload) => {
  const openAIKey = Deno.env.get("OPENAI_API_KEY");
  if (!openAIKey) return json({ error: "AI is temporarily unavailable" }, 503);
  const model = Deno.env.get("OPENAI_DIET_COACH_MODEL") ?? "gpt-5.4-mini";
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
                "You are Velora's diet coach for a private friends-and-family wellness app.",
                "Create practical, calm nutrition guidance for today using the user's profile, compact saved-meal context, Health data, and important notes.",
                "Treat mealContext.summary and mealContext.totals as the source of truth for meals; do not ask for per-meal details unless they are missing.",
                "Use coachMemory as compact progress memory so diet guidance feels continuous instead of random.",
                "Use nutritionPatterns for meal consistency and protein/energy patterns, movementPatterns for fueling context, and readinessPatterns for hunger, stress, sleep, and available capacity.",
                "Coach memory should personalize priorities, but today's saved meals, Health data, dietary restrictions, and safety constraints are always more important.",
                "If coachMemory.safetyFlags is not empty, keep suggestions conservative and recovery-aware.",
                "Do not diagnose, treat, prescribe, or make medical claims.",
                "Respect dietary preferences and restrictions. Keep suggestions realistic and nonjudgmental.",
                "Use SF Symbol names for systemImage, such as camera.fill, leaf.fill, fork.knife, drop.fill, or checkmark.seal.fill.",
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
          name: "diet_coach_insights",
          strict: true,
          schema: insightSchema,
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

  const parsed = JSON.parse(outputText) as Omit<DietCoachResponse, "model">;
  const insights = parsed.insights.map((insight) => ({
    ...insight,
    id: crypto.randomUUID(),
  }));

  return json({ insights, model } satisfies DietCoachResponse);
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
