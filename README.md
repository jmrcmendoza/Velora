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

Do not put Supabase secret keys or service-role keys in the iOS app.
`Config/Local.xcconfig` is ignored by git; `Config/Local.example.xcconfig` stays as the safe template.
