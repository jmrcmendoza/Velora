import test from "node:test";
import assert from "node:assert/strict";
import { canonicalize, validatePayload } from "../functions/_shared/ai-input.ts";

const workout = () => ({
  profile: { preferredWorkoutDurationMinutes: 30 }, healthSnapshot: {}, coachMemory: {}, workoutMemory: {},
  latestCheckIn: { energyLevel: 3, sorenessLevel: 1, availableMinutes: 30 },
});
test("rejects absent, invalid, or oversized request bodies before inference", () => {
  for (const payload of [null, [], {}, { profile: {} }]) assert.throws(() => validatePayload(payload, "daily-coach"));
  assert.throws(() => validatePayload({ ...workout(), profile: { notes: "x".repeat(8001) } }, "workout-coach"));
  assert.throws(() => validatePayload({ ...workout(), profile: { notes: Array(101).fill("x") } }, "workout-coach"));
});
test("validates workout readiness and does not silently inflate tiny time windows", () => {
  validatePayload(workout(), "workout-coach");
  for (const minutes of [-1, 0, 4, 241, 5.5, "30"]) {
    const payload = workout(); payload.latestCheckIn.availableMinutes = minutes as number;
    assert.throws(() => validatePayload(payload, "workout-coach"));
  }
});
test("accepts supported images and rejects malformed image payloads", () => {
  validatePayload({ profile: {}, mimeType: "image/jpeg", imageBase64: "YWJj", mealDetails: "rice" }, "meal-estimate");
  assert.throws(() => validatePayload({ profile: {}, mimeType: "text/html", imageBase64: "YWJj", mealDetails: "" }, "meal-estimate"));
  assert.throws(() => validatePayload({ profile: {}, mimeType: "image/jpeg", imageBase64: "<invalid>", mealDetails: "" }, "meal-estimate"));
});
test("idempotency hashes use stable key order while preserving meaningful array order", () => {
  assert.equal(JSON.stringify(canonicalize({ b: 2, a: { d: 4, c: 3 } })), JSON.stringify(canonicalize({ a: { c: 3, d: 4 }, b: 2 })));
  assert.notEqual(JSON.stringify(canonicalize([1, 2])), JSON.stringify(canonicalize([2, 1])));
});
