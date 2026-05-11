create table if not exists public.coach_memory (
  user_id uuid primary key references auth.users(id) on delete cascade,
  summary text not null default '',
  nutrition_patterns jsonb not null default '{}'::jsonb,
  movement_patterns jsonb not null default '{}'::jsonb,
  readiness_patterns jsonb not null default '{}'::jsonb,
  safety_flags text[] not null default '{}',
  memory_key text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.workout_coach_results
  add column if not exists context_key text;

drop trigger if exists coach_memory_set_updated_at on public.coach_memory;
create trigger coach_memory_set_updated_at
before update on public.coach_memory
for each row execute function public.set_updated_at();

alter table public.coach_memory enable row level security;

drop policy if exists "Users can manage their coach memory" on public.coach_memory;
create policy "Users can manage their coach memory"
on public.coach_memory for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);
