import { createClient } from "npm:@supabase/supabase-js@2";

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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  const openAIKey = Deno.env.get("OPENAI_API_KEY");
  if (!openAIKey) {
    return json({ error: "Missing OPENAI_API_KEY" }, 500);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return json({ error: "Missing authorization" }, 401);
  }

  const supabase = createUserClient(authHeader);
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user) {
    return json({ error: "Unauthorized" }, 401);
  }
  if (!await isFamilyAllowed(supabase)) {
    return json({ error: "This account is not on the Velora family invite list." }, 403);
  }

  const payload = await req.json() as DietCoachRequest;
  const model = Deno.env.get("OPENAI_DIET_COACH_MODEL") ?? "gpt-5.4-mini";
  const response = await fetch("https://api.openai.com/v1/responses", {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${openAIKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model,
      input: [
        {
          role: "system",
          content: [
            {
              type: "input_text",
              text: [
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
    const message = await response.text();
    return json({ error: "OpenAI request failed", detail: message }, 502);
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
});

function createUserClient(authHeader: string) {
  const supabaseUrl = requireEnv("SUPABASE_URL");
  const publishableKey = getSupabasePublishableKey();

  return createClient(supabaseUrl, publishableKey, {
    global: {
      headers: {
        Authorization: authHeader,
      },
    },
  });
}

async function isFamilyAllowed(supabase: ReturnType<typeof createUserClient>): Promise<boolean> {
  const { data, error } = await supabase.rpc("is_current_user_family_allowed");
  return !error && data === true;
}

function getSupabasePublishableKey(): string {
  const legacyAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (legacyAnonKey) {
    return legacyAnonKey;
  }

  const publishableKeys = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
  if (!publishableKeys) {
    throw new Error("Missing SUPABASE_PUBLISHABLE_KEYS or SUPABASE_ANON_KEY");
  }

  return JSON.parse(publishableKeys).default;
}

function requireEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) {
    throw new Error(`Missing ${name}`);
  }

  return value;
}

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
