# Velora repository, product, and design review

Reviewed October 22, 2026. This review covers the current working tree, including existing uncommitted changes. Application source was not changed.

## Assessment

Velora already has a substantial foundation: native SwiftUI screens, reviewed photo meal estimates, Apple Health integration, personal diet/workout guidance, workout feedback and memory, family access controls, and private photo storage. The plum/lavender identity and supportive voice fit the brand well.

The next release should prioritize trustworthy data, reliable saving, and simpler daily navigation. A meal journal and a guided workout experience would then add more everyday value than expanding the number of coaching screens.

## Fix before the next family beta

### 1. Replace the temporary password-reset endpoint — urgent if deployed

**Evidence:** [temporary-password-reset/index.ts:29](../supabase/functions/temporary-password-reset/index.ts#L29) accepts a target email and a new password. It checks the target email against an environment allowlist, then updates that account using an administrator client at line 46. The function does not verify the caller's ownership of the target account. [OnboardingView.swift:569](../Views/OnboardingView.swift#L569) calls it from the signed-out reset flow.

**Impact:** If deployed, enabled for an email, and reachable, this can allow an unauthorized password change. Deployment and gateway configuration were not inspected. Gateway authentication alone would still need an ownership check.

**Action:** Remove this route from release deployments and use verified email recovery with a recovery session before updating the password. Supabase documents the [email recovery flow](https://supabase.com/docs/guides/auth/passwords#resetting-a-password).

**Acceptance:** An unauthenticated caller or a different family member cannot change another account's password. Expired recovery links fail safely.

### 2. Remove invented dashboard values

**Evidence:** [TodayView.swift:774](../Views/TodayView.swift#L774) displays `7.1 hr` when sleep is missing. Line 791 supplies fixed comparison percentages for all four metrics. Lines 866 and 879 draw synthetic charts when trend data is absent or insufficient.

**Impact:** Real and invented health information appear together without a clear distinction.

**Action:** Display “No sleep data” or an em dash, calculate comparisons from actual dated readings, and show an empty chart state when necessary. For incomplete days, label the comparison clearly or compare equivalent time windows. Keep synthetic data confined to clearly marked previews.

**Acceptance:** Missing data never produces a measured-looking value or fabricated improvement. A real decrease produces the correct direction and percentage.

### 3. Make meal saving durable and safe to retry

**Evidence:** [AppState.swift:284](../ViewModels/AppState.swift#L284) creates a new meal ID on every attempt, writes Apple Health samples first, then saves the cloud record at line 311. If the cloud request fails, retrying writes another set of Health samples. With sync disabled, line 256 only inserts the record into an in-memory array; the photo is saved to disk, but the meal record is not persisted locally.

**Impact:** A failed save followed by a retry can duplicate nutrition in Health. Meals described as saved on the device can disappear after relaunch. A denied Health write also currently prevents saving the meal in Velora at all.

**Action:** Save a local draft with a stable meal ID first. Track local persistence, cloud sync, photo upload, and Health write status independently. Make Health writes idempotent using a stable identity and reconcile uncertain results after interruptions. Queue unfinished work durably. Allow a meal to be saved independently of optional Health writeback.

**Acceptance:** Simulate a cloud failure after Health succeeds, then retry/relaunch: one meal and one nutrition write remain. Sync-off meals survive relaunch. Denied Health access still allows saving a Velora meal with an accurate status.

### 4. Preserve workout identity when refreshing a logged plan

**Evidence:** [EdgeCoachingResultService.swift:72](../Services/EdgeCoachingResultService.swift#L72) and the local generator create new result IDs. [CoachingResultSyncService.swift:52](../Services/CoachingResultSyncService.swift#L52) upserts the new ID into the existing user/day row. [add_workout_logs.sql:4](../supabase/migrations/20260509100000_add_workout_logs.sql#L4) references the original result ID without an update cascade.

**Impact:** Logging a workout changes coaching memory. A subsequent regeneration attempts to replace the referenced ID, which conflicts with the foreign key. This is a static cross-file finding; it was not exercised against a live database.

**Action:** Preserve the existing result ID on updates, or version workout plans explicitly. Keep completion feedback attached to the exact plan performed.

**Acceptance:** Generate → log → reopen → refresh context preserves both the plan and its feedback without a database error.

### 5. Invalidate guidance when profile or safety preferences change

**Evidence:** [CoachingResultService.swift:178](../Services/CoachingResultService.swift#L178) keys cached guidance by meal/check-in and coaching-memory context. Profile goals, dietary restrictions, equipment, and limitation notes are absent. [DailyCoachService.swift:35](../Services/DailyCoachService.swift#L35) similarly checks only the memory key. Clearing the screen's result does not invalidate the saved server result.

**Impact:** Changing a goal or limitation can return the previous plan even after saving preferences.

**Action:** Include a canonical fingerprint of all relevant profile and safety fields, plus a prompt/schema version, in each cache key. Treat safety-related changes as immediate invalidation events.

**Acceptance:** Changing equipment, dietary restrictions, or limitation notes refreshes the affected guidance without requiring a new readiness check.

### 6. Replace multi-request destructive saves with transactions

**Evidence:** [CoachSnapshotSyncService.swift:56](../Services/CoachSnapshotSyncService.swift#L56) updates the snapshot, deletes previous cards, then inserts replacements through separate requests. [ImportantNotesSyncService.swift:15](../Services/ImportantNotesSyncService.swift#L15) deactivates all notes before inserting replacements separately.

**Impact:** A connection failure can leave an apparently current coaching snapshot without cards, or remove active notes. Concurrent saves can interleave.

**Action:** Perform each complete replacement in one authenticated database transaction/RPC, preserving ownership checks. Add conflict handling for concurrent edits.

**Acceptance:** Inject failure during replacement: the previous complete set remains available. A partial save never becomes the cached success state.

## Reliability and engineering improvements

| Improvement | Evidence and practical action | Priority |
|---|---|---|
| Locale-aware nutrition entry | [MealReviewView.swift:556](../Views/MealReviewView.swift#L556) formats with the user's locale, while line 500 parses with `Double`. A comma-decimal value such as `12,5` fails parsing. Use the same locale-aware formatter for reading and writing; identify the invalid field. | High |
| Accurate sleep totals | [HealthKitService.swift:526](../Services/HealthKitService.swift#L526) and line 574 sum overlapping asleep samples. Overlapping sources can inflate totals. Merge clipped intervals and define a source/reconciliation policy. Validate on a device with multiple sources. | High |
| Honest Health availability | [HealthKitService.swift:127](../Services/HealthKitService.swift#L127) substitutes zero for failed queries; trend failures also become zero arrays. Model missing/error states and freshness explicitly. Apple intentionally makes denied read access appear as missing data, so do not claim to detect read denial. [Apple reference](https://developer.apple.com/documentation/healthkit/hkhealthstore/authorizationstatus(for:)) | High |
| Coaching that works during network failures | Remote cache fetch/save errors escape before useful fallback results are returned: [DailyCoachService.swift:35](../Services/DailyCoachService.swift#L35), [CoachingResultService.swift:39](../Services/CoachingResultService.swift#L39). Make cloud cache reads best-effort, return usable local guidance, and queue sync. | High |
| Server-side AI cost controls | AI routes such as [meal-estimate/index.ts:97](../supabase/functions/meal-estimate/index.ts#L97) call the paid API without server-enforced per-user quotas or request deduplication. Add atomic usage limits, bounded inputs, idempotency, and clear retry timing. Client caching alone is insufficient. | Medium |
| Consistent nutrition totals | [AppState.swift:489](../ViewModels/AppState.swift#L489) switches from Health totals to Velora-only totals as soon as a meal exists. Label those scopes separately or reconcile sources with deduplication. Simply adding both would double-count Velora writes. | Medium |
| Consistent units and time budgets | The Units setting is present but not used to convert the reviewed views. Several fallback workout branches bypass the calculated preference-bounded duration in [CoachingResultService.swift:343](../Services/CoachingResultService.swift#L343). Apply one formatting layer and one session time budget. | Medium |
| Smaller feature boundaries | `TodayView.swift` contains dashboard, charts, navigation, and settings in 1,814 lines; `AppState.swift` manages most app workflows in 741 lines. Extract feature views/state and a durable meal repository while addressing the related bugs. Avoid a broad rewrite. | Medium |
| Automated regression coverage | No application test target, test sources, Edge Function tests, or CI workflows were found. Start with the failure cases above and two-user ownership/RLS tests. Existing service protocols and dependency injection provide a useful starting point. | High |

## Design changes

Preserve the brand identity. Concentrate the redesign on hierarchy, predictability, readable text, and complete states.

### Today

The current order is a settings row, large hero, recap, metrics, meals, then coaching. In the iPhone 12 Pro Simulator preview at the standard Large text size, the hero occupies most of the initial viewport and the metrics remain below it. Compress the introductory content so daily information and the next useful action appear earlier.

Recommended order:

1. Compact greeting and date, with Settings in the same row.
2. One relevant next action, such as reviewing the day's workout or logging a meal.
3. Four real daily metrics, with a clear missing-data state.
4. Meals today, opening an actual journal.
5. Supporting coaching and explanations, expanded when wanted.

Use the warm ivory base more consistently, reduce repeated shadows, and standardize card radii, spacing, and text roles. Keep gold as a restrained accent rather than an error-text color.

### Navigation

[TodayView.swift:1070](../Views/TodayView.swift#L1070) makes the carousel's side actions select an item before a second tap opens it. Replace this with persistent labeled, single-tap destinations. Keep meal capture prominent. A compact action dock suits the current scope; a Today / Meals / Progress tab structure becomes useful once a journal and history exist. Add explicit accessible names to icon-only controls.

### Onboarding

[OnboardingView.swift:737](../Views/OnboardingView.swift#L737) defines seven steps. Add progress, make Continue remain accessible on long forms, and reduce repeated header content. Ask for the minimum useful information initially and collect detailed preferences later.

Treat skipped answers as unknown. The initial age/activity defaults at lines 11–16 are currently saved as if the person provided them. Let users revisit the full wellness profile after onboarding, not only the workout preferences.

### Meal review and settings

Show calories and macros first; put secondary nutrients under More details. Add portion scaling, field-level validation, and clear save/Health sync status. Protect typed details and generated estimates from both explicit Cancel and swipe dismissal. Settings should autosave reliably or clearly distinguish Save from discarding changes; current Done simply closes edited local state.

### Workout

The Simulator preview confirms a text-heavy introduction before the main workout, including repeated duration and rationale. Condense this into a single focus/duration/intensity summary, one short explanation, and a clear Start action. During execution, show one exercise at a time with progress, rest, and substitution controls; keep the full plan available for browsing.

### Accessibility and states

Replace fixed tiny labels and aggressive shrinking with scalable text and layouts that adapt to large text sizes. Add selected traits/checkmarks to choice controls and associate readiness sliders with readable labels and spoken values. Measure caption/error contrast against the actual surfaces; gold footnote errors need a darker semantic color. Respect Reduce Motion and consider an adaptive dark appearance. These recommendations follow [Apple's accessibility guidance](https://developer.apple.com/design/human-interface-guidelines/accessibility).

[DietCoachView.swift:137](../Views/DietCoachView.swift#L137) shows a loading spinner whenever insights are empty, including after a failed first request. Give loading, empty, offline, and failed states separate treatments with a useful next action. Simplify implementation-focused copy such as “AI is not called here” into plain descriptions of the guidance's source and freshness.

## New features worth building

Effort is relative, not a delivery estimate. Each feature should include its loading, empty, error, and offline behavior.

| Order | Feature | User value | Relative effort | Dependency |
|---|---|---|---|---|
| 1 | **Meal journal and quick repeat** | Browse previous days, correct/delete/backdate meals, and log a previous meal quickly. Existing detail templates already provide a starting point. | Medium–large | Stable local meal IDs, durable persistence, and correct Health reconciliation. |
| 2 | **Guided workout session** | Exercise progress, a rest timer, substitutions using existing easier/harder options, and a quick completion reflection. | Medium | Stable workout versions and log identity. |
| 3 | **Weekly wellness review** | Real seven-day trends, completed workouts, feedback patterns, and one practical adjustment. Use existing logs/trends before adding more collection. | Medium | Honest availability and source-aware metrics. |
| 4 | **Update today's readiness** | Adjust the plan when energy, soreness, or available time changes later in the day. | Small–medium | Cache invalidation and preserved completed-plan history. |
| 5 | **Explain today's guidance** | A concise “Based on…” explanation with data freshness and editable preferences. Builds trust in personalization. | Small–medium | Explicit data provenance and relevant context versions. |
| 6 | **Broader wellness goals** | Support everyday energy, sleep consistency, and returning to movement alongside the current body/performance goals. | Medium | Update profile, copy, coaching contracts, and conservative fallback rules together. |

An optional later experiment is opt-in household recipe/meal-description sharing. Keep shared recipes separate from each person's health data and meal records.

## Suggested delivery sequence

1. **Trust and saving:** recovery flow, truthful dashboard values, durable/idempotent meals, stable workout IDs, and profile-aware cache invalidation. Add targeted regression tests alongside each fix.
2. **Daily usability:** compact Today hierarchy, direct navigation, accessible controls, complete error/offline states, and simpler meal review.
3. **Everyday features:** meal journal first, then workout execution and weekly review. Validate with family testers before extending the scope.

## Verification and limits

- The current repository built successfully for a generic iOS Simulator using the installed Xcode tools and pinned dependencies. The build produced an AppIntents metadata warning because that framework is not used; no app compilation errors were reported.
- This was a source audit plus isolated iPhone 12 Pro Simulator design inspection, not a live-backend security test or a full end-to-end test. The sign-in screen used the current app build with cloud configuration removed. Today, Diet Coach, and Workout used unchanged view source in a separate preview harness with explicitly labeled synthetic profile/meal/Health/coaching data, no authenticated user, and cloud/Health permission calls disabled. Only initial screen layouts were visually checked; the complete flows and large accessibility text sizes remain unverified.
- No live accounts were created, passwords changed, cloud records modified, or AI generations requested.
- HealthKit writeback, multiple-source sleep, network interruption, ownership policies, and migration behavior need focused device/local-backend tests.
- Existing user edits were preserved. The audit report is the only repository addition made by this review.

Visual inspection references: [Sign in](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-review/sign-in.png), [Today — synthetic data](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-review/today.png), [Workout — synthetic data](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-review/workout.png), [Diet Coach — synthetic data](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-review/diet-coach.png). These are local review artifacts, separate from the repository.
