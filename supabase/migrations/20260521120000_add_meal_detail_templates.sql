create table if not exists public.meal_detail_templates (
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

create index if not exists meal_detail_templates_user_recent_idx
on public.meal_detail_templates(user_id, last_used_at desc, use_count desc);

drop trigger if exists meal_detail_templates_set_updated_at on public.meal_detail_templates;
create trigger meal_detail_templates_set_updated_at
before update on public.meal_detail_templates
for each row execute function public.set_updated_at();

alter table public.meal_detail_templates enable row level security;

drop policy if exists "Users can manage their meal detail templates" on public.meal_detail_templates;
create policy "Users can manage their meal detail templates"
on public.meal_detail_templates for all
using (public.is_current_user_family_allowed() and auth.uid() = user_id)
with check (public.is_current_user_family_allowed() and auth.uid() = user_id);

notify pgrst, 'reload schema';
