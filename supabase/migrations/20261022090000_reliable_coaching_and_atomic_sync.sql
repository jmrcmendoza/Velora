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
