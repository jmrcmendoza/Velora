-- Velora Supabase schema v1
-- Run in the Supabase SQL editor after creating the project.

create extension if not exists "pgcrypto";

create type public.target_body_direction as enum (
  'leaner',
  'build_muscle',
  'maintain_current_body',
  'fitness_performance'
);

create type public.activity_level as enum (
  'light',
  'moderate',
  'active',
  'very_active'
);

create type public.coaching_tone as enum (
  'calm',
  'direct',
  'encouraging'
);

create type public.coach_card_type as enum (
  'food',
  'workout',
  'lifestyle'
);

create type public.healthkit_write_status as enum (
  'not_requested',
  'pending_review',
  'saved',
  'failed'
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  age_range text,
  date_of_birth date,
  sex text,
  height_cm numeric(6,2),
  current_weight_kg numeric(6,2),
  target_body_direction public.target_body_direction not null default 'maintain_current_body',
  activity_level public.activity_level not null default 'moderate',
  dietary_preferences text[] not null default '{}',
  dietary_restrictions text[] not null default '{}',
  typical_meal_schedule text not null default '',
  coaching_tone public.coaching_tone not null default 'calm',
  workout_location text not null default 'home',
  training_experience text not null default 'beginner',
  current_fitness_level text not null default 'starting',
  preferred_workout_duration_minutes integer not null default 30 check (preferred_workout_duration_minutes between 5 and 120),
  weekly_workout_target integer not null default 3 check (weekly_workout_target between 1 and 7),
  available_equipment text[] not null default '{}',
  preferred_focus_areas text[] not null default '{}',
  preferred_exercises text[] not null default '{}',
  disliked_exercises text[] not null default '{}',
  workout_limitations_note text not null default '',
  onboarding_completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_one_age_source check (
    age_range is null or date_of_birth is null
  ),
  constraint profiles_workout_location_check check (
    workout_location in ('home', 'gym', 'outdoors', 'mixed')
  ),
  constraint profiles_training_experience_check check (
    training_experience in ('beginner', 'returning', 'intermediate', 'advanced')
  ),
  constraint profiles_current_fitness_level_check check (
    current_fitness_level in ('starting', 'building_base', 'consistent', 'performance_focused')
  )
);

create table public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  selected_model text not null default 'gpt-4o',
  unit_system text not null default 'metric',
  writeback_confirmation_required boolean not null default false,
  sync_enabled boolean not null default true,
  last_coach_generation_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.important_notes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.ai_context_states (
  user_id uuid primary key references auth.users(id) on delete cascade,
  profile_summary text not null default '',
  latest_important_notes text[] not null default '{}',
  last_7_days_summary text,
  recent_meal_summary text,
  last_coach_snapshot_id uuid,
  prompt_context jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.coach_memory (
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

create table public.meal_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  captured_at timestamptz not null default now(),
  photo_storage_path text,
  meal_name text not null default '',
  servings_text text not null default '',
  raw_estimate jsonb not null default '{}'::jsonb,
  final_user_edited_values jsonb not null default '{}'::jsonb,
  calories_kcal numeric(8,2),
  protein_g numeric(8,2),
  carbs_g numeric(8,2),
  fat_g numeric(8,2),
  fiber_g numeric(8,2),
  sugar_g numeric(8,2),
  saturated_fat_g numeric(8,2),
  sodium_mg numeric(8,2),
  confidence numeric(4,3),
  assumptions text[] not null default '{}',
  healthkit_write_status public.healthkit_write_status not null default 'not_requested',
  healthkit_sample_ids text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.meal_detail_templates (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null default '',
  normalized_title text not null default '',
  details text not null default '',
  use_count integer not null default 1 check (use_count >= 1),
  last_used_at timestamptz not null default now(),
  source_meal_record_id uuid references public.meal_records(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, normalized_title),
  constraint meal_detail_templates_title_not_blank check (btrim(title) <> ''),
  constraint meal_detail_templates_normalized_title_not_blank check (btrim(normalized_title) <> ''),
  constraint meal_detail_templates_details_not_blank check (btrim(details) <> '')
);

create table public.check_ins (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  checked_in_at timestamptz not null default now(),
  energy_level integer not null default 3 check (energy_level between 1 and 5),
  hunger_level integer not null default 3 check (hunger_level between 1 and 5),
  stress_level integer not null default 2 check (stress_level between 1 and 5),
  soreness_level integer not null default 1 check (soreness_level between 0 and 5),
  available_minutes integer not null default 30 check (available_minutes between 0 and 240),
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.coach_snapshots (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  snapshot_date date not null,
  health_snapshot jsonb not null default '{}'::jsonb,
  ai_context_state jsonb not null default '{}'::jsonb,
  model text not null,
  created_at timestamptz not null default now(),
  unique (user_id, snapshot_date)
);

create table public.coach_cards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  snapshot_id uuid not null references public.coach_snapshots(id) on update cascade on delete cascade,
  card_type public.coach_card_type not null,
  title text not null,
  summary text not null,
  action text not null,
  why_this_today text not null,
  confidence numeric(4,3),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);

create table public.diet_coach_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  result_date date not null,
  result jsonb not null,
  model text not null,
  context_key text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, result_date)
);

create table public.workout_coach_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  result_date date not null,
  check_in_id uuid references public.check_ins(id) on delete set null,
  result jsonb not null,
  model text not null,
  context_key text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, result_date)
);

create table public.workout_logs (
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

create table public.allowed_family_emails (
  email text primary key,
  display_label text not null default '',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint allowed_family_emails_normalized_email check (
    email = lower(btrim(email))
    and email <> ''
    and position('@' in email) > 1
  )
);

alter table public.ai_context_states
  add constraint ai_context_states_last_snapshot_fk
  foreign key (last_coach_snapshot_id)
  references public.coach_snapshots(id)
  on delete set null;

create index important_notes_user_id_idx on public.important_notes(user_id);
create index important_notes_active_idx on public.important_notes(user_id, is_active);
create index meal_records_user_captured_idx on public.meal_records(user_id, captured_at desc);
create index meal_detail_templates_user_recent_idx on public.meal_detail_templates(user_id, last_used_at desc, use_count desc);
create index check_ins_user_checked_in_idx on public.check_ins(user_id, checked_in_at desc);
create index coach_snapshots_user_date_idx on public.coach_snapshots(user_id, snapshot_date desc);
create index coach_cards_snapshot_idx on public.coach_cards(snapshot_id, sort_order);
create index diet_coach_results_user_date_idx on public.diet_coach_results(user_id, result_date desc);
create index workout_coach_results_user_date_idx on public.workout_coach_results(user_id, result_date desc);
create index workout_logs_user_logged_at_idx on public.workout_logs(user_id, logged_at desc);
create index workout_logs_workout_result_idx on public.workout_logs(workout_result_id);

create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

create trigger user_settings_set_updated_at
before update on public.user_settings
for each row execute function public.set_updated_at();

create trigger important_notes_set_updated_at
before update on public.important_notes
for each row execute function public.set_updated_at();

create trigger ai_context_states_set_updated_at
before update on public.ai_context_states
for each row execute function public.set_updated_at();

create trigger coach_memory_set_updated_at
before update on public.coach_memory
for each row execute function public.set_updated_at();

create trigger meal_records_set_updated_at
before update on public.meal_records
for each row execute function public.set_updated_at();

create trigger meal_detail_templates_set_updated_at
before update on public.meal_detail_templates
for each row execute function public.set_updated_at();

create trigger check_ins_set_updated_at
before update on public.check_ins
for each row execute function public.set_updated_at();

create trigger diet_coach_results_set_updated_at
before update on public.diet_coach_results
for each row execute function public.set_updated_at();

create trigger workout_coach_results_set_updated_at
before update on public.workout_coach_results
for each row execute function public.set_updated_at();

create trigger workout_logs_set_updated_at
before update on public.workout_logs
for each row execute function public.set_updated_at();

create trigger allowed_family_emails_set_updated_at
before update on public.allowed_family_emails
for each row execute function public.set_updated_at();

create or replace function public.is_family_email_allowed(email_to_check text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.allowed_family_emails allowed
    where allowed.email = lower(btrim(email_to_check))
      and allowed.is_active
  );
$$;

create or replace function public.is_current_user_family_allowed()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_family_email_allowed(auth.jwt() ->> 'email');
$$;

create or replace function public.hook_allow_family_signup(event jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  requested_email text;
begin
  requested_email := lower(btrim(event -> 'user' ->> 'email'));

  if requested_email is null or requested_email = '' or not public.is_family_email_allowed(requested_email) then
    return jsonb_build_object(
      'error', jsonb_build_object(
        'http_code', 403,
        'message', 'This email is not on the Velora family invite list.'
      )
    );
  end if;

  return '{}'::jsonb;
end;
$$;

revoke all on function public.is_family_email_allowed(text) from public, anon, authenticated;
grant execute on function public.is_family_email_allowed(text) to supabase_auth_admin;
revoke all on function public.is_current_user_family_allowed() from public, anon;
grant execute on function public.is_current_user_family_allowed() to authenticated;
revoke all on function public.hook_allow_family_signup(jsonb) from public, anon, authenticated;
grant execute on function public.hook_allow_family_signup(jsonb) to supabase_auth_admin;

alter table public.profiles enable row level security;
alter table public.user_settings enable row level security;
alter table public.important_notes enable row level security;
alter table public.ai_context_states enable row level security;
alter table public.coach_memory enable row level security;
alter table public.meal_records enable row level security;
alter table public.meal_detail_templates enable row level security;
alter table public.check_ins enable row level security;
alter table public.coach_snapshots enable row level security;
alter table public.coach_cards enable row level security;
alter table public.diet_coach_results enable row level security;
alter table public.workout_coach_results enable row level security;
alter table public.workout_logs enable row level security;
alter table public.allowed_family_emails enable row level security;

create policy "Users can read their profile"
on public.profiles for select
using (public.is_current_user_family_allowed() and auth.uid() = id);

create policy "Users can insert their profile"
on public.profiles for insert
with check (public.is_current_user_family_allowed() and auth.uid() = id);

create policy "Users can update their profile"
on public.profiles for update
using (public.is_current_user_family_allowed() and auth.uid() = id)
with check (public.is_current_user_family_allowed() and auth.uid() = id);

create policy "Users can manage their settings"
on public.user_settings for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their important notes"
on public.important_notes for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their AI context state"
on public.ai_context_states for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their coach memory"
on public.coach_memory for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their meal records"
on public.meal_records for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their meal detail templates"
on public.meal_detail_templates for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

insert into storage.buckets (id, name, public)
values ('meal-photos', 'meal-photos', false)
on conflict (id) do nothing;

create policy "Users can manage their meal photos"
on storage.objects for all
using (
  public.is_current_user_family_allowed()
  and bucket_id = 'meal-photos'
  and auth.uid()::text = (storage.foldername(name))[1]
)
with check (
  public.is_current_user_family_allowed()
  and bucket_id = 'meal-photos'
  and auth.uid()::text = (storage.foldername(name))[1]
);

create policy "Users can manage their check ins"
on public.check_ins for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their coach snapshots"
on public.coach_snapshots for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their coach cards"
on public.coach_cards for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their diet coach results"
on public.diet_coach_results for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their workout coach results"
on public.workout_coach_results for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

create policy "Users can manage their workout logs"
on public.workout_logs for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);


-- 20261022090000_reliable_coaching_and_atomic_sync.sql
-- Each generated workout is a version. A log continues to reference the plan actually performed.
alter table public.workout_coach_results
  drop constraint if exists workout_coach_results_user_id_result_date_key;
create index if not exists workout_coach_results_user_day_created_idx
  on public.workout_coach_results(user_id, result_date, created_at desc);

create or replace function public.protect_logged_workout_plan()
returns trigger language plpgsql set search_path = '' as $$
begin
  if exists (select 1 from public.workout_logs where workout_result_id = old.id)
     and (
       (new.id, new.user_id, new.result_date, new.result, new.model, new.context_key)
       is distinct from
       (old.id, old.user_id, old.result_date, old.result, old.model, old.context_key)
       or (new.check_in_id is distinct from old.check_in_id
           -- Honor ON DELETE SET NULL after the check-in is gone, while rejecting direct reassignment.
           and not (new.check_in_id is null and not exists (
             select 1 from public.check_ins where id = old.check_in_id)))
     ) then
    raise exception 'A logged workout plan is immutable. Create a new plan version.' using errcode = '23514';
  end if;
  return new;
end;
$$;
drop trigger if exists protect_logged_workout_plan on public.workout_coach_results;
create trigger protect_logged_workout_plan before update on public.workout_coach_results
  for each row execute function public.protect_logged_workout_plan();

create or replace function public.replace_coach_snapshot(p_snapshot jsonb, p_cards jsonb)
returns uuid language plpgsql security invoker set search_path = '' as $$
declare
  v_snapshot public.coach_snapshots;
  v_id uuid;
  v_card jsonb;
  v_order integer := 0;
begin
  if auth.uid() is null or not public.is_current_user_family_allowed()
     or (p_snapshot ->> 'user_id')::uuid is distinct from auth.uid() then
    raise exception 'Unauthorized snapshot owner' using errcode = '42501';
  end if;
  if jsonb_typeof(p_cards) is distinct from 'array' or jsonb_array_length(p_cards) not between 1 and 3 then
    raise exception 'A snapshot requires one to three cards' using errcode = '22023';
  end if;
  v_snapshot := jsonb_populate_record(null::public.coach_snapshots, p_snapshot);
  insert into public.coach_snapshots(id, user_id, snapshot_date, health_snapshot, ai_context_state, model, created_at)
  values(v_snapshot.id, auth.uid(), v_snapshot.snapshot_date, v_snapshot.health_snapshot,
         v_snapshot.ai_context_state, v_snapshot.model, coalesce(v_snapshot.created_at, now()))
  on conflict (user_id, snapshot_date) do update
    set health_snapshot = excluded.health_snapshot, ai_context_state = excluded.ai_context_state,
        model = excluded.model
  returning id into v_id;
  -- The upsert locks this user's daily row until all card replacements commit.
  delete from public.coach_cards where snapshot_id = v_id and user_id = auth.uid();
  for v_card in select value from jsonb_array_elements(p_cards) loop
    if (v_card ->> 'user_id')::uuid is distinct from auth.uid() then
      raise exception 'Unauthorized card owner' using errcode = '42501';
    end if;
    insert into public.coach_cards(id, user_id, snapshot_id, card_type, title, summary, action, why_this_today, confidence, sort_order)
    values((v_card ->> 'id')::uuid, auth.uid(), v_id, (v_card ->> 'card_type')::public.coach_card_type,
           v_card ->> 'title', v_card ->> 'summary', v_card ->> 'action', v_card ->> 'why_this_today',
           (v_card ->> 'confidence')::numeric, v_order);
    v_order := v_order + 1;
  end loop;
  return v_id;
end;
$$;
revoke all on function public.replace_coach_snapshot(jsonb, jsonb) from public, anon;
grant execute on function public.replace_coach_snapshot(jsonb, jsonb) to authenticated;

create or replace function public.replace_important_notes(p_user_id uuid, p_notes text[])
returns void language plpgsql security invoker set search_path = '' as $$
begin
  if auth.uid() is null or p_user_id is distinct from auth.uid() or not public.is_current_user_family_allowed() then
    raise exception 'Unauthorized notes owner' using errcode = '42501';
  end if;
  if p_notes is null or cardinality(p_notes) > 50
     or exists (select 1 from unnest(p_notes) note where note is null or length(note) > 2000) then
    raise exception 'Too many notes or note too long' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text || ':important-notes', 0));
  update public.important_notes set is_active = false where user_id = p_user_id and is_active;
  insert into public.important_notes(user_id, body)
    select p_user_id, btrim(note) from unnest(p_notes) note where btrim(note) <> '';
end;
$$;
revoke all on function public.replace_important_notes(uuid, text[]) from public, anon;
grant execute on function public.replace_important_notes(uuid, text[]) to authenticated;

-- A writable child must also reference a parent owned by the same account.
alter policy "Users can manage their coach cards" on public.coach_cards
  with check (public.is_current_user_family_allowed() and auth.uid() = user_id
    and exists (select 1 from public.coach_snapshots s where s.id = coach_cards.snapshot_id and s.user_id = auth.uid()));
alter policy "Users can manage their workout logs" on public.workout_logs
  with check (public.is_current_user_family_allowed() and auth.uid() = user_id
    and exists (select 1 from public.workout_coach_results r where r.id = workout_logs.workout_result_id and r.user_id = auth.uid()));
alter policy "Users can manage their workout coach results" on public.workout_coach_results
  with check (public.is_current_user_family_allowed() and auth.uid() = user_id
    and (check_in_id is null or exists (select 1 from public.check_ins c where c.id = workout_coach_results.check_in_id and c.user_id = auth.uid())));
alter policy "Users can manage their AI context state" on public.ai_context_states
  with check (public.is_current_user_family_allowed() and auth.uid() = user_id
    and (last_coach_snapshot_id is null or exists (select 1 from public.coach_snapshots s where s.id = ai_context_states.last_coach_snapshot_id and s.user_id = auth.uid())));
alter policy "Users can manage their meal detail templates" on public.meal_detail_templates
  with check (public.is_current_user_family_allowed() and auth.uid() = user_id
    and (source_meal_record_id is null or exists (select 1 from public.meal_records m where m.id = meal_detail_templates.source_meal_record_id and m.user_id = auth.uid())));


-- 20261022100000_ai_request_limits.sql
-- No client access to inputs, cached health guidance, counters, or service-only leases.
create table if not exists public.ai_request_cache (
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null check (endpoint in ('daily-coach','diet-coach','workout-coach','meal-estimate')),
  request_hash text not null check (length(request_hash) = 64),
  status text not null check (status in ('pending','completed','failed')),
  lease_id uuid not null default gen_random_uuid(),
  response jsonb,
  expires_at timestamptz not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, endpoint, request_hash)
);
create table if not exists public.ai_daily_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  endpoint text not null,
  usage_date date not null,
  request_count integer not null default 0 check (request_count >= 0),
  primary key (user_id, endpoint, usage_date)
);
alter table public.ai_request_cache enable row level security;
alter table public.ai_daily_usage enable row level security;
revoke all on public.ai_request_cache, public.ai_daily_usage from anon, authenticated;

create or replace function public.claim_ai_request(p_user_id uuid, p_endpoint text, p_request_hash text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_cached public.ai_request_cache;
  v_today date := (now() at time zone 'UTC')::date;
  v_limit integer;
  v_count integer;
  v_lease uuid := gen_random_uuid();
begin
  if p_user_id is null or p_endpoint not in ('daily-coach','diet-coach','workout-coach','meal-estimate')
     or p_request_hash is null or length(p_request_hash) <> 64 then
    raise exception 'Invalid AI reservation' using errcode = '22023';
  end if;
  -- Scoped to a single user and endpoint; held only for this short DB transaction, never during inference.
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text || ':ai:' || p_endpoint, 0));
  delete from public.ai_request_cache where user_id = p_user_id and expires_at < now() - interval '2 days';
  delete from public.ai_daily_usage where user_id = p_user_id and usage_date < v_today - 7;
  select * into v_cached from public.ai_request_cache
    where user_id = p_user_id and endpoint = p_endpoint and request_hash = p_request_hash;
  if found and v_cached.expires_at > now() then
    if v_cached.status = 'completed' then
      return jsonb_build_object('state','cached','response',v_cached.response);
    elsif v_cached.status = 'pending' then
      return jsonb_build_object('state','pending','retry_after',3);
    end if;
  end if;
  if (select count(*) from public.ai_request_cache where user_id = p_user_id and endpoint = p_endpoint
      and status = 'pending' and expires_at > now()) >= 2 then
    return jsonb_build_object('state','pending','retry_after',3);
  end if;
  v_limit := case p_endpoint when 'meal-estimate' then 40 when 'diet-coach' then 20 else 12 end;
  insert into public.ai_daily_usage(user_id, endpoint, usage_date, request_count)
    values(p_user_id, p_endpoint, v_today, 0) on conflict do nothing;
  select request_count into v_count from public.ai_daily_usage
    where user_id = p_user_id and endpoint = p_endpoint and usage_date = v_today;
  if v_count >= v_limit then
    return jsonb_build_object('state','quota','retry_after',
      greatest(1, ceil(extract(epoch from (((v_today + 1)::timestamp at time zone 'UTC') - now())))::integer));
  end if;
  update public.ai_daily_usage set request_count = request_count + 1
    where user_id = p_user_id and endpoint = p_endpoint and usage_date = v_today;
  insert into public.ai_request_cache(user_id, endpoint, request_hash, status, lease_id, expires_at)
    values(p_user_id, p_endpoint, p_request_hash, 'pending', v_lease, now() + interval '90 seconds')
    on conflict (user_id, endpoint, request_hash) do update
      set status = 'pending', lease_id = excluded.lease_id, response = null,
          expires_at = excluded.expires_at, updated_at = now();
  return jsonb_build_object('state','allowed','lease_id',v_lease);
end;
$$;

create or replace function public.finish_ai_request(p_user_id uuid, p_endpoint text, p_request_hash text, p_lease_id uuid, p_response jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.ai_request_cache
    set status = case when p_response is null then 'failed' else 'completed' end,
        response = p_response,
        expires_at = case when p_response is null then now() else now() + interval '6 hours' end,
        updated_at = now()
    where user_id = p_user_id and endpoint = p_endpoint and request_hash = p_request_hash
      and lease_id = p_lease_id and status = 'pending';
end;
$$;
revoke all on function public.claim_ai_request(uuid, text, text) from public, anon, authenticated;
revoke all on function public.finish_ai_request(uuid, text, text, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.claim_ai_request(uuid, text, text) to service_role;
grant execute on function public.finish_ai_request(uuid, text, text, uuid, jsonb) to service_role;

-- Health revision is shared across devices for idempotent meal edits.
alter table public.meal_records add column if not exists health_sync_version bigint;
