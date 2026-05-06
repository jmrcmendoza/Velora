do $$
begin
  if not exists (
    select 1
    from pg_type
    where typnamespace = 'public'::regnamespace
      and typname = 'healthkit_write_status'
  ) then
    create type public.healthkit_write_status as enum (
      'not_requested',
      'pending_review',
      'saved',
      'failed'
    );
  end if;
end
$$;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table if not exists public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  selected_model text not null default 'gpt-4o',
  unit_system text not null default 'metric',
  writeback_confirmation_required boolean not null default true,
  sync_enabled boolean not null default true,
  last_coach_generation_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.user_settings
  add column if not exists selected_model text not null default 'gpt-4o',
  add column if not exists unit_system text not null default 'metric',
  add column if not exists writeback_confirmation_required boolean not null default true,
  add column if not exists sync_enabled boolean not null default true,
  add column if not exists last_coach_generation_date date,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create table if not exists public.meal_records (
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
  confidence numeric(4,3),
  assumptions text[] not null default '{}',
  healthkit_write_status public.healthkit_write_status not null default 'not_requested',
  healthkit_sample_ids text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.meal_records
  add column if not exists photo_storage_path text,
  add column if not exists meal_name text not null default '',
  add column if not exists servings_text text not null default '',
  add column if not exists raw_estimate jsonb not null default '{}'::jsonb,
  add column if not exists final_user_edited_values jsonb not null default '{}'::jsonb,
  add column if not exists calories_kcal numeric(8,2),
  add column if not exists protein_g numeric(8,2),
  add column if not exists carbs_g numeric(8,2),
  add column if not exists fat_g numeric(8,2),
  add column if not exists confidence numeric(4,3),
  add column if not exists assumptions text[] not null default '{}',
  add column if not exists healthkit_write_status public.healthkit_write_status not null default 'not_requested',
  add column if not exists healthkit_sample_ids text[] not null default '{}',
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create index if not exists meal_records_user_captured_idx
on public.meal_records(user_id, captured_at desc);

alter table public.user_settings enable row level security;
alter table public.meal_records enable row level security;

drop policy if exists "Users can manage their settings" on public.user_settings;
create policy "Users can manage their settings"
on public.user_settings for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop policy if exists "Users can manage their meal records" on public.meal_records;
create policy "Users can manage their meal records"
on public.meal_records for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

drop trigger if exists user_settings_set_updated_at on public.user_settings;
create trigger user_settings_set_updated_at
before update on public.user_settings
for each row execute function public.set_updated_at();

drop trigger if exists meal_records_set_updated_at on public.meal_records;
create trigger meal_records_set_updated_at
before update on public.meal_records
for each row execute function public.set_updated_at();

insert into storage.buckets (id, name, public)
values ('meal-photos', 'meal-photos', false)
on conflict (id) do nothing;

drop policy if exists "Users can manage their meal photos" on storage.objects;
create policy "Users can manage their meal photos"
on storage.objects for all
using (
  bucket_id = 'meal-photos'
  and auth.uid()::text = (storage.foldername(name))[1]
)
with check (
  bucket_id = 'meal-photos'
  and auth.uid()::text = (storage.foldername(name))[1]
);
