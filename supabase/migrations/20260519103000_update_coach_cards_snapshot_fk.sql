alter table public.coach_cards
  drop constraint if exists coach_cards_snapshot_id_fkey;

alter table public.coach_cards
  add constraint coach_cards_snapshot_id_fkey
  foreign key (snapshot_id)
  references public.coach_snapshots(id)
  on update cascade
  on delete cascade;
