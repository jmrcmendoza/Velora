create table if not exists public.diet_coach_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  result_date date not null,
  result jsonb not null,
  model text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, result_date)
);

create table if not exists public.workout_coach_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  result_date date not null,
  check_in_id uuid references public.check_ins(id) on delete set null,
  result jsonb not null,
  model text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, result_date)
);

create index if not exists diet_coach_results_user_date_idx
on public.diet_coach_results(user_id, result_date desc);

create index if not exists workout_coach_results_user_date_idx
on public.workout_coach_results(user_id, result_date desc);

drop trigger if exists diet_coach_results_set_updated_at on public.diet_coach_results;
create trigger diet_coach_results_set_updated_at
before update on public.diet_coach_results
for each row execute function public.set_updated_at();

drop trigger if exists workout_coach_results_set_updated_at on public.workout_coach_results;
create trigger workout_coach_results_set_updated_at
before update on public.workout_coach_results
for each row execute function public.set_updated_at();

alter table public.diet_coach_results enable row level security;
alter table public.workout_coach_results enable row level security;

drop policy if exists "Users can manage their diet coach results" on public.diet_coach_results;
create policy "Users can manage their diet coach results"
on public.diet_coach_results for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop policy if exists "Users can manage their workout coach results" on public.workout_coach_results;
create policy "Users can manage their workout coach results"
on public.workout_coach_results for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);
