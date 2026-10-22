# Velora implementation plan

Started October 22; local implementation completed October 23, 2026 · See [specification](improvements-spec.md) and [audit](repo-review-2026-10-22.md).

## Workstreams

| Phase | Deliverables | Verification |
|---|---|---|
| 1. Trust and contracts | Recovery flow, disabled unsafe route, metric availability, profile-aware cache fingerprints, immutable workout versions, atomic backend replacements and AI request controls | Targeted regression tests; migration/static checks |
| 2. Durable meals | Account-scoped protected local repository, persistent operation queue/tombstones, stable Health revisions, best-effort cloud/photo retry, locale validation | Interrupted-save/relaunch, denied Health, repeated write, edit/delete, isolation tests |
| 3. Daily experience | Compact Today, direct action dock, progress onboarding, accessible states/settings, simplified meal review | iPhone 12 Pro layout, accessibility text and Simulator smoke checks |
| 4. Features | Meal journal with edit/repeat/delete/backdate, workout player/rest timer/feedback, update readiness, weekly review | Domain/session tests, isolated screen QA |
| 5. Integration and release preparation | Xcode test target, complete build/test run, rollout instructions, README links | Build/test evidence and explicit remaining device/deployment checks |

Implementation runs in parallel along file ownership boundaries: backend/auth/coaching; Health data and reconciliation; daily/workout/progress UI; and meal storage/journal/application integration. New files are registered centrally in the Xcode project. Existing uncommitted work is retained.

## Architectural decisions

- Use an atomic Codable file repository for meal records and their pending operations. This fits the app's small family scope, needs no new database dependency, and is injectable for tests. Each account has a separate protected file.
- Keep `MealRecord` wire compatibility; local synchronization metadata belongs to a separate envelope. Stable meal IDs and Health revisions make retries explicit.
- Version generated workout plans in the server schema. A log continues referencing the original plan instead of mutating the foreign key target.
- Add backward-compatible Health availability metadata and accessors. Keep legacy numeric fields decodable while consumers use availability-aware access.
- Use authenticated transaction RPCs for compound replacements. Deployment instructions must make client/migration ordering clear.
- Treat cloud state as recoverable for meals and local coaching. Return useful local results independently from persistence failures.

## Completion tracking

- [x] Specifications and rollout contracts reviewed against implementation
- [x] Secure recovery and temporary-route retirement
- [x] Honest Health metrics and sleep union
- [x] Coaching cache, workout versions, transactions, and usage controls
- [x] Durable meals and Health reconciliation
- [x] Meal journal and review improvements
- [x] Today/accessibility/onboarding/settings improvements
- [x] Guided workouts and same-day readiness
- [x] Weekly review
- [x] Unit tests and Simulator build
- [x] Visual QA and deployment guide

## Rollout boundary

Implementation is prepared in this working tree. Applying production migrations, deploying functions, changing Auth redirect settings, and validating real device Health/email flows happen using the release guide after the code and tests are complete. No production mutation is required to make this change reviewable.

## Local verification — October 23, 2026

| Check | Result |
|---|---|
| iOS unit tests | **35 passed, zero failures** on the isolated iPhone 12 Pro Simulator |
| Backend request-input tests | **4 passed** using Node |
| Weekly summary checks | Passed: calendar/DST boundaries, absent versus observed-zero data, finite values, valid comparisons |
| Workout timer checks | Passed: pause/resume, background exclusion, repeated resume, clock rollback |
| Final app build | Succeeded for a generic iOS Simulator, minimum deployment target iOS 17 |
| Edge source checks | Strict TypeScript checks passed with local runtime declarations; actual Deno/staging execution remains below |
| Project and diff checks | Xcode project and Info.plist valid; diff whitespace check passed |
| Visual inspection | Initial Today, meal journal, weekly review, guided workout and Settings layouts checked with synthetic, offline data; dark appearance and the largest accessibility text size checked |
| CI | Verification workflow added; remote GitHub run has not been triggered |

The last visual pass corrected navigation labels wrapping at the largest text size. Persistent navigation follows capped system-tab-bar-style sizing while main content retains full accessibility scaling. Header icon targets remain stable. Full VoiceOver interaction testing and every scroll position are not claimed by these initial layout checks.

Additional regression coverage includes account A → B → A while responses are in flight, clearing private state before recovery/signout awaits, pending preferences across partial sync failures, photo-deletion retry, and retaining a meal's Health opt-in during editing.

Local synthetic previews: [Today](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-implementation/today.png), [meal journal](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-implementation/meals.png), [weekly review](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-implementation/weekly-review.png), [workout session](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-implementation/workout-session.png), [dark settings](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-implementation/settings-dark.png), [largest-text dark dashboard](/Users/seizan/.codex/visualizations/2026/10/22/01a1621e-e391-76c0-86f7-a40a96f391e4/velora-implementation/today-accessibility-dark.png). The separate preview harness adds a synthetic-data badge; these are local artifacts rather than production records.

### Remaining release checks

- Apply the three new migrations to disposable/staging Supabase and execute `supabase/tests/backend-regression.sql`. It has rollback-only fixtures for transactional replacements, ownership, workload limits/leases, and immutable workout history. This SQL was not executed locally because PostgreSQL/Supabase are unavailable and Docker is stopped.
- Deploy the updated AI routes and retired password-reset tombstone, configure the recovery redirect, and test actual email recovery and simultaneous AI requests in staging. No paid model call or live account mutation was made during local verification.
- Validate real-device Health authorization, partial writeback, overlapping sources, edit/backdate/delete, and retries across app interruption. Unit tests use mocks; they do not replace this device check.
- Run the new GitHub verification workflow after pushing the changes.

Use the [backend rollout guide](supabase/backend-hardening-deployment.md) for ordering. No production schema, functions, secrets, or Auth settings were changed.
