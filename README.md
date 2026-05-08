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
