alter table public.profiles
  add column if not exists workout_location text not null default 'home',
  add column if not exists training_experience text not null default 'beginner',
  add column if not exists current_fitness_level text not null default 'starting',
  add column if not exists preferred_workout_duration_minutes integer not null default 30,
  add column if not exists weekly_workout_target integer not null default 3,
  add column if not exists available_equipment text[] not null default '{}',
  add column if not exists preferred_focus_areas text[] not null default '{}',
  add column if not exists preferred_exercises text[] not null default '{}',
  add column if not exists disliked_exercises text[] not null default '{}',
  add column if not exists workout_limitations_note text not null default '';

alter table public.profiles
  drop constraint if exists profiles_preferred_workout_duration_minutes_check,
  add constraint profiles_preferred_workout_duration_minutes_check
    check (preferred_workout_duration_minutes between 5 and 120);

alter table public.profiles
  drop constraint if exists profiles_weekly_workout_target_check,
  add constraint profiles_weekly_workout_target_check
    check (weekly_workout_target between 1 and 7);

alter table public.profiles
  drop constraint if exists profiles_workout_location_check,
  add constraint profiles_workout_location_check
    check (workout_location in ('home', 'gym', 'outdoors', 'mixed'));

alter table public.profiles
  drop constraint if exists profiles_training_experience_check,
  add constraint profiles_training_experience_check
    check (training_experience in ('beginner', 'returning', 'intermediate', 'advanced'));

alter table public.profiles
  drop constraint if exists profiles_current_fitness_level_check,
  add constraint profiles_current_fitness_level_check
    check (current_fitness_level in ('starting', 'building_base', 'consistent', 'performance_focused'));
