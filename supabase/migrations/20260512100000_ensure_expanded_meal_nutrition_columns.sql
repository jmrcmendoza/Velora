alter table public.meal_records
  add column if not exists fiber_g numeric(8,2),
  add column if not exists sugar_g numeric(8,2),
  add column if not exists saturated_fat_g numeric(8,2),
  add column if not exists sodium_mg numeric(8,2);

notify pgrst, 'reload schema';
