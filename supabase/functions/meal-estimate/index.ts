import { serveAIRequest } from "../_shared/ai-guard.ts";

type MealEstimateRequest = {
  imageBase64: string;
  mimeType: string;
  mealDetails: string;
  profile: {
    ageRange?: string | null;
    sex?: string | null;
    heightCm?: number | null;
    currentWeightKg?: number | null;
    targetBodyDirection: string;
    activityLevel: string;
    dietaryPreferences: string[];
    dietaryRestrictions: string[];
    typicalMealSchedule: string;
  };
};

type MealEstimateResponse = {
  mealName: string;
  servingsText: string;
  caloriesKcal: number;
  proteinG: number;
  carbsG: number;
  fatG: number;
  fiberG: number;
  sugarG: number;
  saturatedFatG: number;
  sodiumMg: number;
  confidence: number;
  assumptions: string[];
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const estimateSchema = {
  type: "object",
  additionalProperties: false,
  required: [
    "mealName",
    "servingsText",
    "caloriesKcal",
    "proteinG",
    "carbsG",
    "fatG",
    "fiberG",
    "sugarG",
    "saturatedFatG",
    "sodiumMg",
    "confidence",
    "assumptions",
  ],
  properties: {
    mealName: { type: "string", maxLength: 96 },
    servingsText: { type: "string", maxLength: 96 },
    caloriesKcal: { type: "number", minimum: 0, maximum: 5000 },
    proteinG: { type: "number", minimum: 0, maximum: 300 },
    carbsG: { type: "number", minimum: 0, maximum: 700 },
    fatG: { type: "number", minimum: 0, maximum: 300 },
    fiberG: { type: "number", minimum: 0, maximum: 120 },
    sugarG: { type: "number", minimum: 0, maximum: 300 },
    saturatedFatG: { type: "number", minimum: 0, maximum: 150 },
    sodiumMg: { type: "number", minimum: 0, maximum: 10000 },
    confidence: { type: "number", minimum: 0, maximum: 1 },
    assumptions: {
      type: "array",
      minItems: 1,
      maxItems: 5,
      items: { type: "string", maxLength: 140 },
    },
  },
};

Deno.serve((req: Request) => serveAIRequest<MealEstimateRequest>("meal-estimate", req, async (payload) => {
  const openAIKey = Deno.env.get("OPENAI_API_KEY");
  if (!openAIKey) return json({ error: "AI is temporarily unavailable" }, 503);
  const model = Deno.env.get("OPENAI_MEAL_ESTIMATE_MODEL") ?? "gpt-5.4-mini";
  const imageUrl = `data:${payload.mimeType};base64,${payload.imageBase64}`;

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
                "You are Velora's nutrition estimation assistant.",
                "Estimate nutrition from a meal image and the user's meal details.",
                "Return only plausible estimates, not medical advice.",
                "Include fiber, sugar, saturated fat, and sodium because the diet coach uses these for hunger and food quality context.",
                "Use the user's dietary preferences only to interpret likely ingredients.",
                "If portions are unclear, make conservative assumptions and list them.",
              ].join("\n"),
            },
          ],
        },
        {
          role: "user",
          content: [
            {
              type: "input_text",
              text: JSON.stringify({
                mealDetails: payload.mealDetails,
                profile: payload.profile,
              }),
            },
            {
              type: "input_image",
              image_url: imageUrl,
              detail: "low",
            },
          ],
        },
      ],
      text: {
        format: {
          type: "json_schema",
          name: "meal_estimate",
          strict: true,
          schema: estimateSchema,
        },
      },
      max_output_tokens: 900,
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

  return json(JSON.parse(outputText) as MealEstimateResponse);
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
