-- Family-only access gate for the private Velora release.
-- Add rows to public.allowed_family_emails before inviting TestFlight users.

create table if not exists public.allowed_family_emails (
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

create trigger allowed_family_emails_set_updated_at
before update on public.allowed_family_emails
for each row execute function public.set_updated_at();

alter table public.allowed_family_emails enable row level security;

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

drop policy if exists "Users can read their profile" on public.profiles;
drop policy if exists "Users can insert their profile" on public.profiles;
drop policy if exists "Users can update their profile" on public.profiles;
drop policy if exists "Users can manage their settings" on public.user_settings;
drop policy if exists "Users can manage their important notes" on public.important_notes;
drop policy if exists "Users can manage their AI context state" on public.ai_context_states;
drop policy if exists "Users can manage their coach memory" on public.coach_memory;
drop policy if exists "Users can manage their meal records" on public.meal_records;
drop policy if exists "Users can manage their meal photos" on storage.objects;
drop policy if exists "Users can manage their check ins" on public.check_ins;
drop policy if exists "Users can manage their coach snapshots" on public.coach_snapshots;
drop policy if exists "Users can manage their coach cards" on public.coach_cards;
drop policy if exists "Users can manage their diet coach results" on public.diet_coach_results;
drop policy if exists "Users can manage their workout coach results" on public.workout_coach_results;
drop policy if exists "Users can manage their workout logs" on public.workout_logs;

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
