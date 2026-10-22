# Velora

Working project space for `Velora: AI Wellness Coach`.

## Current Foundation

- Brand sheet: [docs/brand/velora-brand-sheet-v1.md](docs/brand/velora-brand-sheet-v1.md)
- Implementation plan: [docs/implementation-plan.md](docs/implementation-plan.md)
- iOS app scaffold: root Swift source files and folders
- Supabase schema: [docs/supabase/schema.sql](docs/supabase/schema.sql)

## Notes

- Native iOS implementation uses Swift and SwiftUI.
- Xcode project: [Velora.xcodeproj](Velora.xcodeproj)
- Minimum iOS deployment target: `17.0`
- Oldest supported device baseline: `iPhone 12 Pro`
- Latest verified build: iOS Simulator generic build succeeds.

## Reliability and daily experience release

- [Product specification](docs/improvements-spec.md)
- [Implementation plan and verification](docs/improvements-plan.md)
- [Backend rollout and staging checks](docs/supabase/backend-hardening-deployment.md)

The app includes durable local meals and retryable synchronization, a meal journal with review/edit/repeat/delete, a guided workout session, same-day readiness updates, a weekly review, and expanded personal preferences. Health metrics explicitly distinguish missing readings from measured values.

Run the `Velora` scheme's tests in Xcode or use `xcodebuild test` with an available iPhone Simulator. The shared scheme includes the `VeloraTests` target. Tests use mocks and temporary stores; AI and real Health writes are not required. The verification workflow also runs the standalone summary/timer checks and Edge input tests.

Apply the new backend migrations and deploy the updated functions before distributing the new app. Configure the verified recovery redirect described in the rollout guide. The retired `temporary-password-reset` endpoint must be replaced by its 410 response if an older version was deployed.

## Supabase Setup

1. Create a private Supabase project.
2. Open the Supabase SQL editor.
3. Run [docs/supabase/schema.sql](docs/supabase/schema.sql).
4. Copy the API URL and publishable key.
5. Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig`.
6. Put the API URL and publishable key in `Config/Local.xcconfig`.
7. Set `AI_COACHING_ENABLED = YES` only when you want the app to call the deployed AI coach function.

Do not put Supabase secret keys or service-role keys in the iOS app.
`Config/Local.xcconfig` is ignored by git; `Config/Local.example.xcconfig` stays as the safe template.

## Supabase Edge Functions

Daily coach AI generation is scaffolded in `supabase/functions/daily-coach`.
Workout coach AI generation is scaffolded in `supabase/functions/workout-coach`.
The iOS app calls these functions through Supabase Auth and falls back to local rule-based guidance if a function is missing, misconfigured, or returns an error.

Required function secrets:

- `OPENAI_API_KEY`
- `OPENAI_DAILY_COACH_MODEL`, optional; defaults to `gpt-5.4-mini`
- `OPENAI_WORKOUT_COACH_MODEL`, optional; defaults to `gpt-5.4-mini`

Local function environment template:

```sh
cp supabase/functions/.env.example supabase/functions/.env
```

Deploy/setup commands:

```sh
supabase secrets set OPENAI_API_KEY=sk-proj-your-openai-key
supabase secrets set OPENAI_DAILY_COACH_MODEL=gpt-5.4-mini
supabase secrets set OPENAI_WORKOUT_COACH_MODEL=gpt-5.4-mini
supabase functions deploy daily-coach
supabase functions deploy workout-coach
```

Do not commit `supabase/functions/.env`.

## Family-Only Deployment

Velora's first production deployment is intended for private family use. App distribution should happen through App Store Connect/TestFlight after Apple Developer Program enrollment, but backend access is also restricted in Supabase so the app is not usable by non-family accounts.

Before inviting testers, add each family member's normalized email to Supabase:

```sql
insert into public.allowed_family_emails (email, display_label)
values
  ('name@example.com', 'Name')
on conflict (email) do update
set display_label = excluded.display_label,
    is_active = true;
```

To remove access without deleting history:

```sql
update public.allowed_family_emails
set is_active = false
where email = 'name@example.com';
```

After applying migrations, enable the Supabase Auth Hook in the dashboard:

1. Open Authentication settings for the production Supabase project.
2. Configure a `Before User Created` hook.
3. Select the Postgres function `public.hook_allow_family_signup`.
4. Save the hook before sending TestFlight invites.

The database RLS policies and Edge Functions also call `public.is_current_user_family_allowed()`, so a deactivated family email loses data and AI endpoint access after their session refreshes.

Release checklist:

- Enroll in the Apple Developer Program.
- Create the App Store Connect app for bundle ID `app.velora.ios`.
- Enable HealthKit for the app identifier.
- Archive from Xcode with production `Config/Local.xcconfig` values.
- Upload to App Store Connect and invite family members through private TestFlight email invites.
- Avoid public TestFlight links for the family beta.
