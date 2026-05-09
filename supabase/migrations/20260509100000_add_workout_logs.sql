create table if not exists public.workout_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  workout_result_id uuid not null references public.workout_coach_results(id) on delete cascade,
  logged_at timestamptz not null default now(),
  status text not null default 'completed',
  actual_duration_minutes integer not null default 0 check (actual_duration_minutes between 0 and 240),
  difficulty_rating integer check (difficulty_rating between 1 and 10),
  fatigue_rating integer check (fatigue_rating between 1 and 10),
  pain_level text not null default 'none',
  pain_note text not null default '',
  skipped_exercises text[] not null default '{}',
  post_workout_energy_level integer check (post_workout_energy_level between 1 and 5),
  reflection_note text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workout_result_id),
  constraint workout_logs_status_check check (
    status in ('completed', 'partial', 'skipped')
  ),
  constraint workout_logs_pain_level_check check (
    pain_level in ('none', 'mild', 'moderate', 'sharp')
  )
);

create index if not exists workout_logs_user_logged_at_idx
on public.workout_logs(user_id, logged_at desc);

create index if not exists workout_logs_workout_result_idx
on public.workout_logs(workout_result_id);

drop trigger if exists workout_logs_set_updated_at on public.workout_logs;
create trigger workout_logs_set_updated_at
before update on public.workout_logs
for each row execute function public.set_updated_at();

alter table public.workout_logs enable row level security;

drop policy if exists "Users can manage their workout logs" on public.workout_logs;
create policy "Users can manage their workout logs"
on public.workout_logs for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);
