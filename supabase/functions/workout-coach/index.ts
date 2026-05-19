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
    workoutLocation: string;
    trainingExperience: string;
    currentFitnessLevel: string;
    preferredWorkoutDurationMinutes: number;
    weeklyWorkoutTarget: number;
    availableEquipment: string[];
    preferredFocusAreas: string[];
    preferredExercises: string[];
    dislikedExercises: string[];
    workoutLimitationsNote: string;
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
  latestCheckIn: {
    energyLevel: number;
    sorenessLevel: number;
    availableMinutes: number;
    notes: string;
  };
  workoutMemory: {
    recentCount: number;
    completedCount: number;
    partialCount: number;
    skippedCount: number;
    highFatigueOrDifficulty: boolean;
    painFlag?: string | null;
    repeatedSkippedExercises: string[];
    repeatedFocusAreas: string[];
    recommendation: "progress" | "maintain" | "reduce";
    coachNote: string;
  };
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

type WorkoutCoachResponse = {
  plan: {
    title: string;
    focusArea: string;
    estimatedDurationMinutes: number;
    intensityTarget: string;
    reason: string;
    summary: string;
    action: string;
    warmup: string[];
    exercises: Array<{
      name: string;
      sets: string;
      repsOrTime: string;
      rest: string;
      formCue: string;
      easierOption: string;
      harderOption: string;
      painSafeOption: string;
    }>;
    cooldown: string[];
    postWorkoutCheckInQuestions: string[];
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
      required: [
        "title",
        "focusArea",
        "estimatedDurationMinutes",
        "intensityTarget",
        "reason",
        "summary",
        "action",
        "warmup",
        "exercises",
        "cooldown",
        "postWorkoutCheckInQuestions",
        "systemImage",
      ],
      properties: {
        title: { type: "string", maxLength: 72 },
        focusArea: { type: "string", maxLength: 48 },
        estimatedDurationMinutes: { type: "integer", minimum: 5, maximum: 120 },
        intensityTarget: { type: "string", maxLength: 48 },
        reason: { type: "string", maxLength: 220 },
        summary: { type: "string", maxLength: 190 },
        action: { type: "string", maxLength: 160 },
        warmup: {
          type: "array",
          minItems: 3,
          maxItems: 6,
          items: { type: "string", maxLength: 90 },
        },
        exercises: {
          type: "array",
          minItems: 1,
          maxItems: 5,
          items: {
            type: "object",
            additionalProperties: false,
            required: [
              "name",
              "sets",
              "repsOrTime",
              "rest",
              "formCue",
              "easierOption",
              "harderOption",
              "painSafeOption",
            ],
            properties: {
              name: { type: "string", maxLength: 64 },
              sets: { type: "string", maxLength: 40 },
              repsOrTime: { type: "string", maxLength: 80 },
              rest: { type: "string", maxLength: 48 },
              formCue: { type: "string", maxLength: 120 },
              easierOption: { type: "string", maxLength: 110 },
              harderOption: { type: "string", maxLength: 110 },
              painSafeOption: { type: "string", maxLength: 110 },
            },
          },
        },
        cooldown: {
          type: "array",
          minItems: 2,
          maxItems: 5,
          items: { type: "string", maxLength: 90 },
        },
        postWorkoutCheckInQuestions: {
          type: "array",
          minItems: 3,
          maxItems: 5,
          items: { type: "string", maxLength: 90 },
        },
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
  if (!await isFamilyAllowed(supabase)) {
    return json({ error: "This account is not on the Velora family invite list." }, 403);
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
                "Create one safe, today-ready workout from the user's profile, workout preferences, long-term goal, Health data, sleep, energy, soreness, available minutes, notes, and important notes.",
                "The plan should answer: what does this user need today to keep progressing safely?",
                "Use workoutMemory as conservative coach memory from recent logged Velora workouts. Include one short memory-aware sentence in the reason when recentCount is greater than 0.",
                "Use coachMemory as broader progress memory across meals, movement, readiness, and safety flags so the plan fits the user's current pattern.",
                "workoutMemory controls progression/reduction decisions. coachMemory can add context and guardrails, but must not override workoutMemory or today's check-in.",
                "If coachMemory.safetyFlags is not empty, include a calm safety-aware sentence in the reason and bias toward conservative options.",
                "If workoutMemory.recommendation is reduce, reduce volume or intensity and emphasize pain-safe substitutions. Do not add progression.",
                "If workoutMemory.recommendation is maintain, keep the structure steady and prioritize clean reps.",
                "If workoutMemory.recommendation is progress, progress only slightly: add 1 to 2 reps, about 5 seconds to holds, or a slightly harder variation after stable form.",
                "Progress only after repeated completed workouts with manageable difficulty/fatigue and no pain. Never progress after moderate or sharp pain, repeated skips, high fatigue, or clustered skipped exercises.",
                "Respect workout location, available equipment, training experience, current fitness level, preferred focus areas, preferred exercises, disliked exercises, preferred workout duration, weekly target, and workout limitations.",
                "Do not prescribe equipment the user does not have. If equipment is empty or includes None, make the plan bodyweight-friendly unless gym access is listed.",
                "Avoid disliked exercises when a reasonable substitute exists. Prefer listed preferred exercises only when they fit today's readiness and safety.",
                "Use workoutLimitationsNote and importantNotes as conservative safety guardrails. Avoid painful ranges or movements named there.",
                "Do not diagnose, treat, prescribe, or make medical claims.",
                "If soreness is high, energy is low, sleep is poor, or notes mention discomfort, bias toward mobility, recovery, lower volume, or a short easy session.",
                "Never encourage pushing through pain, no-excuses messaging, going all out, ignoring discomfort, or compensating for missed workouts with extra volume.",
                "Tell the user to stop or reduce if they feel sharp pain, joint pain, dizziness, chest pain, unusual shortness of breath, form breakdown, or repeated failed reps.",
                "Tone rules: Calm is reassuring and steady; Direct is concise and structured; Encouraging is supportive and momentum-focused. Tone changes wording only, never safety or progression logic.",
                "Every exercise must include an easier option, a harder option, and a pain-safe option.",
                "Keep estimatedDurationMinutes at or below latestCheckIn.availableMinutes.",
                "Use short, personal reasons for why the workout fits today.",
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
      max_output_tokens: 2200,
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
  return json({
    plan: normalizePlan(parsed.plan, payload.latestCheckIn.availableMinutes),
    model,
  } satisfies WorkoutCoachResponse);
});

function normalizePlan(plan: WorkoutCoachResponse["plan"], availableMinutes: number): WorkoutCoachResponse["plan"] {
  return {
    ...plan,
    estimatedDurationMinutes: Math.min(plan.estimatedDurationMinutes, Math.max(5, availableMinutes)),
  };
}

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
