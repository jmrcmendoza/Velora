# Velora reliability and daily experience specification

Status: implemented locally · Started October 22; verified October 23, 2026

Production rollout and real-device/staging checks remain separate, as described below.

## Objective

Make daily guidance trustworthy, make reviewed meals survive network failures, and make the main activities easy to reach. Deliver a meal journal, guided workout session, weekly review, and same-day readiness updates on the existing native iOS foundation.

The approved plum/lavender/ivory identity, individual family accounts, and general-wellness positioning remain the product foundation. Implementation preserves existing work in the repository. Production migrations, function deployment, and recovery redirect configuration are separate rollout steps; this task prepares and tests them locally.

## Scope and behavior

### Secure account recovery

- The signed-out recovery screen accepts an email and sends a verified recovery link. It never accepts a replacement password for an arbitrary account.
- The app handles only the configured recovery callback route and validates the recovery session with Supabase. Password entry appears after that verification.
- Passwords must match and meet the existing minimum length. Success returns to the normal signed-in/session restoration flow.
- The temporary admin reset function returns Gone and never calls an admin password mutation. Account-existence details are not disclosed by the request screen.
- Invalid or expired links produce a useful message and allow requesting another link.

### Honest health information

- No measured screen invents values, comparison percentages, or trend shapes. Preview fixtures are explicitly separate.
- A metric distinguishes available, no data, and query failure. Old stored snapshots remain decodable. Missing data is never described as a confirmed zero or confirmed read-permission denial.
- Trend points represent actual samples. Comparisons use complete dated observations; incomplete-day comparisons are labeled clearly or omitted.
- Sleep totals are the union of clipped asleep intervals, so overlapping sources cannot multiply the same time.
- Saved Velora meal totals and Apple Health totals have explicit, separate scopes. They are never blindly added together.

### Durable meal lifecycle

- A reviewed meal receives its identity before the first save. Its date and nutrition are user-editable, including backdating. Nutrition numbers use locale-aware parsing and must be finite and nonnegative.
- The record and pending operations are saved atomically to a file protected by iOS, partitioned by authenticated account. The app reports success only after local persistence succeeds.
- Cloud synchronization, photo upload, and optional Health writeback have independent completion states. A cloud or Health failure never discards the locally saved meal.
- Health samples use a stable per-meal/per-nutrient sync identity and a monotonically increasing revision. Retrying the same revision cannot duplicate nutrition.
- Edits keep meal identity, advance revision, and reconcile changed/zero nutrients and dates. Deletes create a durable tombstone, hide the meal, and retry corresponding cloud/Health cleanup. Old imported sample IDs remain usable for cleanup.
- Background/dashboard refresh retries cloud work only. Health authorization/write retries require an explicit save, edit, delete, or retry action.
- Turning meal/photo sync off preserves records across relaunch. Turning it on retries pending cloud work. The control explains that profile/coaching settings continue to sync.
- Account switching cannot show another user's local records, photos, or in-flight results.

### Reliable coaching and backend writes

- Coaching cache keys include all relevant profile/limitations/preferences, context, and a prompt version. A changed safety preference invalidates previous guidance.
- Workout plans are versioned when regenerated. A completion log always refers to the actual plan performed; regenerating today's plan cannot break its database reference or overwrite that history.
- Usable local guidance is returned when cloud cache reads, model calls, or persistence fail. A persistence error is not presented as perpetual loading.
- All fallback workout branches honor the same bounded session-duration budget.
- Replacing daily cards or important notes is one authenticated database transaction with ownership checks. Partial replacements roll back.
- AI endpoints enforce server-side authenticated usage limits and bounded inputs. Repeated equivalent requests are deduplicated where supported, and quota errors include a usable retry response.

### Daily design and accessibility

- Today opens with a compact greeting/date and a useful action, followed by metrics and meals. Large decorative introductory cards do not dominate the first viewport.
- Food/meal capture/workout destinations open on one tap and keep visible labels. Progress and meal history have discoverable entry points.
- Onboarding shows progress. Skipped optional answers remain unknown; default assumptions are described honestly. Navigation remains reachable on long forms.
- Meal review prioritizes calories/macros, places secondary nutrients in an expandable group, scales portions, validates fields, and protects unsaved work from buttons and swipe dismissal.
- Settings either save changes or explicitly confirm discarding them. Text scales, selected choices have non-color indicators, sliders have meaningful spoken labels/values, and errors use sufficient contrast. Motion respects the system preference.
- Empty, loading, offline, and error states are distinct and include the next useful action. Copy explains user benefits, source, and freshness.

## New experiences

### Meal journal

- Browse by date, inspect nutrition and synchronization status, edit name/date/portion/nutrients, delete with confirmation, and repeat a previous meal into a new reviewed entry.
- Capture remains available. Repeating creates a new ID and requires review before saving; it does not silently generate AI requests.
- Offline records remain browsable. Pending work has an explicit retry action, including deletion cleanup.

### Guided workout

- Start from the current plan, move through exercises, track progress and actual session time, select an easier variation, and run/pause/skip a rest timer.
- Completion opens the existing feedback flow, carrying elapsed duration and completed/partial status. A timer cannot keep running unnoticed after the session closes.
- The full plan remains available. Updating today's readiness is always possible; completed history remains separate from a newly generated plan.

### Weekly review

- Show the last seven calendar days of recorded movement/sleep, logged meals, and completed/partial/skipped workouts, with actual dates and a clear data scope.
- Missing days stay missing. No fabricated streaks, scores, or causal claims.
- Provide one restrained, explainable observation from available records. Loading/failure states preserve useful local information.

## Acceptance scenarios

1. An unauthenticated caller cannot mutate any password. A verified recovery link opens password entry; an invalid link does not.
2. A fresh/no-data account shows no invented metrics or charts. Two overlapping eight-hour sleep sources total eight hours.
3. Saving locally with cloud unavailable succeeds. Relaunch retains the meal and retry produces one cloud row and one set of Health samples.
4. Denied/partial Health write permissions do not block a meal. The result accurately states what was written.
5. Editing a meal from a nonzero nutrient to zero removes its previous corresponding Health quantity. Backdating updates sample dates. Deletion retries survive relaunch.
6. Sync-off records survive relaunch; re-enabling sync uploads them. Account A's data never appears in B's journal.
7. Comma-decimal locales accept valid fractional nutrition. Negative, infinite, or malformed numbers are rejected beside their fields.
8. A changed limitation/equipment/goal invalidates coaching. Log → regenerate → reopen preserves the original logged plan and readable feedback.
9. Failed card/note replacement preserves the previous complete state. One user cannot operate on another user's records through new RPCs.
10. Today actions open in one tap; large text remains readable; feedback forms and timers have accessible labels; failed first-load guidance offers retry.
11. The journal supports review/edit/delete/repeat; the workout player returns useful feedback defaults; weekly review uses only real dated records.

## Verification and rollout

- Add an iOS unit-test target for persistence, retry/idempotency orchestration, locale validation, sleep interval union, cache invalidation, and plan history behavior.
- Build and run tests against the installed Simulator. Visually inspect representative screens with isolated synthetic data; do not call the paid model or write a tester's Health data during QA.
- Provide SQL/function checks and a rollout guide for migrations, redirect allowlisting, and function deployment. Device Health permissions/writeback and live email delivery require deployment/device validation and are reported separately.

Optional household recipe sharing, additional wellness-goal categories, background coaching, subscriptions, and social features remain future product work. They are not dependencies of this release.
