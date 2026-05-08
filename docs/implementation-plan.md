# Velora iPhone App v1

## Summary
- Build a native `SwiftUI` iPhone app for private `TestFlight` distribution.
- Use a lightweight private backend for auth, synced app records, AI context state, and optional photo storage; keep HealthKit access local and user-authorized per device.
- Use `Apple Health / HealthKit` as the source of truth for wellness metrics and as the destination for reviewed meal nutrition writes.
- Use a minimal local companion store for offline/cache needs, and sync app-only data that HealthKit should not hold: profile state, meal photos if enabled, raw AI estimates, coach cards, user notes, and app settings.
- Scope v1 to daily coaching cards, photo-based meal logging with manual correction, and a lean daily dashboard for personal/family use.

## Implementation Changes
- Target `iOS 17+` and use `Swift`, `SwiftUI`, `HealthKit`, `AVFoundation` or `PhotosPicker`, `SwiftData`, `Keychain`, `URLSession`, and `Supabase` for private auth, sync, and server-side AI gateway functions.
- Build four core experiences: onboarding, Today dashboard, meal scan/review flow, and settings.
- Onboarding will create/sign in the user, request HealthKit permissions, collect a wellness profile questionnaire, and explain that the app is for general wellness, not medical advice.
- Ask first-login questionnaire fields that shape coaching prompts: age range or date of birth, sex if the user chooses to provide it, height, current weight, target body direction (`leaner`, `build muscle`, `maintain current body`), activity level, dietary preferences/restrictions, typical meal schedule, coaching tone preference, and important notes.
- Default the goal to `maintain current body` or `general wellness` when the user skips goal setup, but allow the user to switch to `leaner`, `build muscle`, `maintain current body`, or `fitness performance` later in settings.
- Read from HealthKit: step count, active energy burned, exercise minutes, workouts, sleep analysis, body mass if available, dietary energy, dietary protein, dietary carbohydrates, and dietary fat.
- Write to HealthKit only after explicit user confirmation: dietary energy consumed, protein, carbohydrates, and fat.
- Do not write workouts, coaching output, or AI notes back to HealthKit in v1.
- Generate one daily coaching snapshot on first app open each day using the user's questionnaire profile, important notes, today’s metrics, and a 7-day trend window; cache that result locally and remotely to avoid repeated token spend.
- Grow workout coaching in phases using the dedicated roadmap in [workout-coach-roadmap.md](workout-coach-roadmap.md), starting with richer today-ready workout plans before adding preferences, completion tracking, and coach memory.
- Allow manual coach refresh, but do not implement background HealthKit-driven coaching generation in v1.
- Route AI requests through Supabase Edge Functions so the OpenAI API key is never stored in the iOS app or entered by friends/family users.
- Use OpenAI image input for meal estimation through the Edge Function and require strict structured JSON output for `meal name`, `calories`, `protein`, `carbs`, `fat`, `confidence`, and `assumptions`.
- Store the OpenAI API key only as a Supabase Edge Function secret; keep model selection server-configurable so the app can move between lower-cost and higher-quality models without an app release.
- Add cost guardrails: authenticated requests only, per-user rate limits, one AI request per meal scan action, one cached coach generation per day unless the user explicitly regenerates, and server-side logging of AI usage metadata.
- Keep all family usage isolated by authenticated user: each person signs into their own account, uses their own HealthKit data per device, and only syncs their own Velora app records.

## Interfaces / Data Contracts
- `HealthSnapshot`: `date`, `steps`, `activeEnergyKcal`, `exerciseMinutes`, `sleepHours`, `workouts[]`, `bodyMassKg?`, `dietaryTotals`.
- `UserProfile`: `id`, `ageRangeOrDateOfBirth?`, `sex?`, `heightCm?`, `currentWeightKg?`, `targetBodyDirection`, `activityLevel`, `dietaryPreferences[]`, `dietaryRestrictions[]`, `typicalMealSchedule?`, `coachingTone`, `importantNotes[]`, `updatedAt`.
- `AIContextState`: `userId`, `profileSummary`, `latestImportantNotes[]`, `last7DaysSummary?`, `recentMealSummary?`, `lastCoachSnapshotId?`, `updatedAt`.
- `MealEstimateResult`: `mealName`, `servingsText`, `caloriesKcal`, `proteinG`, `carbsG`, `fatG`, `confidence`, `assumptions[]`.
- `MealRecord`: `id`, `capturedAt`, `photoPath`, `rawEstimate`, `finalUserEditedValues`, `healthKitWriteStatus`.
- `CoachCard`: `type` (`workout`, `food`, `lifestyle`), `title`, `summary`, `action`, `whyThisToday`, `confidence`.
- `UserSettings`: `selectedModel`, `goal`, `unitSystem`, `lastCoachGenerationDate`, `writebackConfirmationRequired`, `syncEnabled`.
- `AIUsageEvent`: `userId`, `requestType`, `model`, `estimatedInputTokens`, `estimatedOutputTokens`, `status`, `createdAt`.

## Test Plan
- Verify first-login questionnaire supports required, optional, skipped, and later-edited profile fields.
- Verify questionnaire answers and important notes shape AI prompts without making diagnostic or medical claims.
- Verify permission flows for full approval, partial denial, later revocation, and missing optional data like weight or sleep.
- Verify meal scanning with clear meals, mixed meals, poor lighting, multiple plates, and AI low-confidence cases.
- Verify the review step always appears before HealthKit writeback and that edited values, not raw AI values, are what get saved.
- Verify daily coach generation happens once per day on first open, reuses cache on later opens, and regenerates only on explicit refresh.
- Verify Edge Function AI failures, rate limits, and missing server-side OpenAI configuration are handled gracefully and never block the rest of the app from reading HealthKit.
- Verify HealthKit totals reflect saved meal entries and still behave correctly if the user edits or deletes data later in Apple Health.
- Verify separate family members cannot access each other’s settings, keys, photos, profile, AI context state, or coach history.
- Verify the OpenAI API key is never present in the iOS app bundle, app logs, Supabase tables readable by clients, or GitHub.
- Verify synced profile, notes, meals, and coach state are available after signing into the same account on another device.
- Verify TestFlight readiness with HealthKit entitlements, privacy strings, camera/photo permissions, and clean-install onboarding.

## Assumptions
- Implementation starts later on a Mac with Xcode; this is the build-ready blueprint for that work.
- v1 excludes chat coaching, barcode scanning, subscriptions, social features, and public App Store launch requirements.
- Apple Health remains the primary health store, but the app keeps local and synced app records because HealthKit is not the right place for photos, prompts, profile notes, settings, or cached coach output.
- The plan is grounded in Apple’s HealthKit docs for permissions, dietary data types, and background delivery limits, plus OpenAI’s docs for image-input model support: [HealthKit overview](https://developer.apple.com/documentation/healthkit), [HealthKit data types](https://developer.apple.com/documentation/healthkit/data-types), [HealthKit background delivery](https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery%28for%3Afrequency%3Awithcompletion%3A%29), [OpenAI images and vision](https://developers.openai.com/api/docs/guides/images-vision), [OpenAI GPT-4o model](https://developers.openai.com/api/docs/models/gpt-4o).
