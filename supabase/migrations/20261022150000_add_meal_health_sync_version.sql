-- Persist the Health sync revision across devices and reinstalls.
alter table public.meal_records
  add column if not exists health_sync_version bigint;
