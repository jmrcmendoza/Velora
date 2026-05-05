create table if not exists public.check_ins (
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

create index if not exists check_ins_user_checked_in_idx
on public.check_ins(user_id, checked_in_at desc);

drop trigger if exists check_ins_set_updated_at on public.check_ins;
create trigger check_ins_set_updated_at
before update on public.check_ins
for each row execute function public.set_updated_at();

alter table public.check_ins enable row level security;

drop policy if exists "Users can manage their check ins" on public.check_ins;
create policy "Users can manage their check ins"
on public.check_ins for all
using (auth.uid() = user_id)
with check (auth.uid() = user_id);
