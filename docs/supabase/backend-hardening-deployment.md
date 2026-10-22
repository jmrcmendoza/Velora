# Backend hardening deployment

These changes are prepared locally. No production database, secrets, functions, or auth settings were changed by the implementation.

## Existing Supabase project

1. Back up the database and use a staging project first. Apply the existing migrations through `20260521120000_add_meal_detail_templates.sql` if they are not already present.
2. Apply these new migrations in this order:
   - `20261022090000_reliable_coaching_and_atomic_sync.sql`
   - `20261022100000_ai_request_limits.sql`
   - `20261022150000_add_meal_health_sync_version.sql`
3. Verify the deployed Edge environment contains `SUPABASE_URL`, a publishable/anon key, `SUPABASE_SERVICE_ROLE_KEY`, and `OPENAI_API_KEY`. The service-role key stays exclusively in Supabase's server environment. Never add it to the iOS configuration. It is used only after verifying the caller and family access, for protected usage accounting and response caching.
4. Deploy all four AI functions together with their `_shared` imports:

   ```sh
   supabase functions deploy daily-coach
   supabase functions deploy diet-coach
   supabase functions deploy workout-coach
   supabase functions deploy meal-estimate
   ```

5. If `temporary-password-reset` was ever deployed, deploy its new tombstone immediately so every request returns 410 and no admin password change occurs. Then remove the obsolete deployed function when old clients have been retired. Remove `TEMP_PASSWORD_RESET_ALLOWED_EMAILS` from server secrets. The new app never calls this function.
6. Add `app.velora.ios://auth/recovery?type=recovery` to Supabase Authentication's allowed redirect URLs. Keep the recovery email template's verified confirmation link. Register the app URL scheme `app.velora.ios` in the iOS target. The app opens a new-password screen only after validating the route/type, exchanging the single-use code with Supabase, and verifying family access. Recovery requests should be opened on the same device that requested them because the Swift client uses PKCE.
7. Ship the updated app after the migrations and functions are ready. There is intentionally no fallback to the old non-transactional card/note replacements.

For a new empty project, run the updated `docs/supabase/schema.sql` once instead of applying old setup migrations again. The canonical schema already includes the new functions and tables.

## Behavior and limits

- Workout plans are versioned. New readiness, preferences, or context create a new plan; logs continue referencing the exact plan that was performed. A trigger rejects edits to an already logged plan. Deleting its readiness check-in detaches that optional link while preserving the performed plan and log.
- Coaching cache keys hash the profile, safety preferences, relevant health/check-in inputs, and prompt version. Change `CoachCacheKey.promptVersion` and the shared Edge `promptVersion` when changing prompt meaning. Missing Health samples are carried explicitly; they are not treated as observed zero readings.
- Snapshot/card replacement and active-note replacement are single database transactions with caller ownership checks and RLS. Card snapshots keep a stable daily ID.
- Child writes also require an owned parent: coach cards and AI context must reference the caller's snapshot, workout results their check-in, workout logs their plan, and meal templates their meal. Optional parent links can remain empty.
- AI request counters and cached outputs are inaccessible to app clients. Reservations and completion are service-role-only RPCs. Each user has a separate daily budget per endpoint: 40 meal estimates, 20 diet results, 12 daily coaching results, and 12 workout plans, resetting at 00:00 UTC. A cache hit costs no additional generation. Failed paid attempts count toward the budget.
- Identical concurrent inputs reuse a six-hour response cache or return a short retry response. At most two pending generations per user/endpoint are reserved; stale reservations expire after 90 seconds. Locks exist only within a short accounting transaction for one user/endpoint, never during an AI call. Any missing quota migration/configuration fails closed before a paid call.
- Coach JSON requests are capped at 256 KiB, meal images at 8 MiB including JSON/base64; text and collection sizes are bounded. AI fetches time out after 45 seconds. OpenAI Responses calls set `store: false`; do not describe this as a blanket zero-retention guarantee.
- Cached model outputs contain personal guidance. Cleanup runs for each requesting user's expired entries older than two days and counters older than seven days. If inactive-user retention must be time bounded, schedule a server-side daily cleanup of expired cache rows; request-time cleanup alone does not erase rows for users who never return.
- Local coaching remains readable if cache reads, model calls, or cache writes fail. Generated coaching caches are best effort; they are not a durable offline edit queue. A workout log still needs its plan version saved successfully before the cloud can accept the log.

## Verification before release

Run the iOS regression tests and the pure input tests:

```sh
node --test supabase/tests/ai-input.test.ts
```

Use a disposable local/staging database to run `supabase/tests/backend-regression.sql` after applying the schema. It wraps fixtures and checks in a transaction and rolls back. It verifies RPC/table permissions, quota accounting and idempotency, the pending-request cap and stale lease protection, all five cross-account parent checks, rollback of invalid snapshot replacements, atomic note replacement, and workout version/history preservation. Do not use this fixture script as a migration.

Also verify real email recovery end to end with a staging account, an expired link, a mismatched device, and a non-recovery callback. Exercise two simultaneous identical AI calls to verify one lease and a cached/retry response; verify two different users can generate concurrently. Before migrating an existing project, check for historical child rows that reference a parent owned by another account and repair those invalid links in staging. The new write checks prevent creating or retaining such links during edits; they do not rewrite old data. Never log auth callback URLs or tokens during these checks.
