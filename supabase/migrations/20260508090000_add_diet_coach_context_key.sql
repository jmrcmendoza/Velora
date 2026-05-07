alter table public.diet_coach_results
  add column if not exists context_key text;
