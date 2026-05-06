import { createClient } from "npm:@supabase/supabase-js@2";

type WorkoutCoachRequest = {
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
    };
  };
  latestCheckIn: {
    energyLevel: number;
    sorenessLevel: number;
    availableMinutes: number;
    preferredIntensity: string;
    notes: string;
  };
};

type WorkoutCoachResponse = {
  plan: {
    title: string;
    summary: string;
    action: string;
    warmup: string;
    mainWork: string;
    cooldown: string;
    systemImage: string;
  };
  model: string;
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const planSchema = {
  type: "object",
  additionalProperties: false,
  required: ["plan"],
  properties: {
    plan: {
      type: "object",
      additionalProperties: false,
      required: ["title", "summary", "action", "warmup", "mainWork", "cooldown", "systemImage"],
      properties: {
        title: { type: "string", maxLength: 72 },
        summary: { type: "string", maxLength: 190 },
        action: { type: "string", maxLength: 160 },
        warmup: { type: "string", maxLength: 160 },
        mainWork: { type: "string", maxLength: 220 },
        cooldown: { type: "string", maxLength: 160 },
        systemImage: { type: "string", maxLength: 48 },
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

  const payload = await req.json() as WorkoutCoachRequest;
  const model = Deno.env.get("OPENAI_WORKOUT_COACH_MODEL") ?? "gpt-5.4-mini";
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
                "You are Velora's workout coach for a private friends-and-family wellness app.",
                "Create one safe workout for today from the user's goal, Health data, and workout readiness.",
                "Adjust the plan to energy, soreness, available minutes, preferred intensity, and important notes.",
                "Do not diagnose, treat, prescribe, or make medical claims.",
                "If soreness is high or energy is low, bias toward mobility, recovery, or a short easy session.",
                "Use SF Symbol names for systemImage, such as figure.strengthtraining.traditional, figure.walk, timer, or moon.fill.",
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
          name: "workout_coach_plan",
          strict: true,
          schema: planSchema,
        },
      },
      max_output_tokens: 1000,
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

  const parsed = JSON.parse(outputText) as Omit<WorkoutCoachResponse, "model">;
  return json({ plan: parsed.plan, model } satisfies WorkoutCoachResponse);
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
