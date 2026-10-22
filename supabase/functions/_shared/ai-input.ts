export type AIEndpoint = "daily-coach" | "diet-coach" | "workout-coach" | "meal-estimate";
export class RequestError extends Error {
  readonly status: number;
  constructor(message: string, status = 400) { super(message); this.status = status; }
}

export function validatePayload(value: unknown, endpoint: AIEndpoint): void {
  if (!isRecord(value) || !isRecord(value.profile)) throw new RequestError("A profile is required");
  let nodes = 0;
  const walk = (item: unknown, depth: number, key: string) => {
    nodes += 1;
    if (nodes > 20000 || depth > 12) throw new RequestError("Request is too complex", 413);
    if (typeof item === "number" && !Number.isFinite(item)) throw new RequestError("A numeric field is invalid");
    if (typeof item === "string" && item.length > (key === "imageBase64" ? 7 * 1024 * 1024 : 8000)) throw new RequestError("A text field is too long", 413);
    if (Array.isArray(item)) {
      if (item.length > 100) throw new RequestError("Too many items", 413);
      item.forEach((child) => walk(child, depth + 1, ""));
    } else if (isRecord(item)) {
      Object.entries(item).forEach(([name, child]) => walk(child, depth + 1, name));
    }
  };
  walk(value, 0, "");
  if (endpoint === "meal-estimate") {
    if (typeof value.imageBase64 !== "string" || !value.imageBase64.length || value.imageBase64.length % 4 !== 0 || !/^[A-Za-z0-9+/]*={0,2}$/.test(value.imageBase64)
      || !["image/jpeg", "image/png", "image/webp"].includes(String(value.mimeType))) throw new RequestError("A supported meal image is required");
    if (typeof value.mealDetails !== "string") throw new RequestError("Meal details must be text");
  } else {
    if (!isRecord(value.healthSnapshot) || !isRecord(value.coachMemory)) throw new RequestError("Health and coaching context are required");
    if (endpoint === "diet-coach" && !isRecord(value.mealContext)) throw new RequestError("Meal context is required");
    if (endpoint === "workout-coach") {
      if (!Number.isInteger(value.profile.preferredWorkoutDurationMinutes) || Number(value.profile.preferredWorkoutDurationMinutes) < 5 || Number(value.profile.preferredWorkoutDurationMinutes) > 120) throw new RequestError("A valid preferred workout duration is required");
      const checkIn = value.latestCheckIn;
      if (!isRecord(checkIn) || !Number.isInteger(checkIn.availableMinutes) || Number(checkIn.availableMinutes) < 5 || Number(checkIn.availableMinutes) > 240
        || !Number.isInteger(checkIn.energyLevel) || Number(checkIn.energyLevel) < 1 || Number(checkIn.energyLevel) > 5
        || !Number.isInteger(checkIn.sorenessLevel) || Number(checkIn.sorenessLevel) < 0 || Number(checkIn.sorenessLevel) > 5) throw new RequestError("Choose a valid readiness check-in and at least five minutes, or use local recovery guidance", 422);
      if (!isRecord(value.workoutMemory)) throw new RequestError("Workout context is required");
    }
  }
}

export function canonicalize(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(canonicalize);
  if (!isRecord(value)) return value;
  return Object.fromEntries(Object.keys(value).sort().map((key) => [key, canonicalize(value[key])]));
}
export function isRecord(value: unknown): value is Record<string, unknown> { return value !== null && typeof value === "object" && !Array.isArray(value); }
