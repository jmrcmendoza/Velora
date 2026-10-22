-- Disposable local/staging database only. Run after schema/migrations. All fixtures roll back.
begin;
select set_config('velora.test_user_id', gen_random_uuid()::text, true);
select set_config('velora.test_other_user_id', gen_random_uuid()::text, true);
select set_config('velora.test_other_snapshot_id', gen_random_uuid()::text, true);
select set_config('velora.test_other_check_in_id', gen_random_uuid()::text, true);
select set_config('velora.test_other_workout_id', gen_random_uuid()::text, true);
select set_config('velora.test_other_meal_id', gen_random_uuid()::text, true);
insert into auth.users(id, email) values
  (current_setting('velora.test_user_id')::uuid, current_setting('velora.test_user_id') || '@velora-test.invalid'),
  (current_setting('velora.test_other_user_id')::uuid, current_setting('velora.test_other_user_id') || '@velora-test.invalid');
insert into public.allowed_family_emails(email) values
  (current_setting('velora.test_user_id') || '@velora-test.invalid'),
  (current_setting('velora.test_other_user_id') || '@velora-test.invalid');
insert into public.profiles(id) values (current_setting('velora.test_user_id')::uuid), (current_setting('velora.test_other_user_id')::uuid);
insert into public.coach_snapshots(id,user_id,snapshot_date,model) values
  (current_setting('velora.test_other_snapshot_id')::uuid, current_setting('velora.test_other_user_id')::uuid, current_date, 'test');
insert into public.check_ins(id,user_id) values
  (current_setting('velora.test_other_check_in_id')::uuid, current_setting('velora.test_other_user_id')::uuid);
insert into public.workout_coach_results(id,user_id,result_date,result,model) values
  (current_setting('velora.test_other_workout_id')::uuid, current_setting('velora.test_other_user_id')::uuid, current_date, '{}', 'test');
insert into public.meal_records(id,user_id) values
  (current_setting('velora.test_other_meal_id')::uuid, current_setting('velora.test_other_user_id')::uuid);

do $$
declare
  v_user uuid := current_setting('velora.test_user_id')::uuid;
  v_claim jsonb;
  v_replacement jsonb;
  i integer;
begin
  if exists (select 1 from (values ('anon'), ('authenticated')) as r(role_name)
      where has_function_privilege(r.role_name, 'public.claim_ai_request(uuid,text,text)', 'EXECUTE')
        or has_function_privilege(r.role_name, 'public.finish_ai_request(uuid,text,text,uuid,jsonb)', 'EXECUTE')) then
    raise exception 'Client role can access privileged accounting';
  end if;
  if not has_function_privilege('service_role', 'public.claim_ai_request(uuid,text,text)', 'EXECUTE')
      or not has_function_privilege('service_role', 'public.finish_ai_request(uuid,text,text,uuid,jsonb)', 'EXECUTE') then
    raise exception 'Server role cannot access accounting';
  end if;
  if has_table_privilege('authenticated', 'public.ai_request_cache', 'SELECT')
      or has_table_privilege('anon', 'public.ai_request_cache', 'SELECT')
      or has_table_privilege('authenticated', 'public.ai_daily_usage', 'SELECT')
      or has_table_privilege('anon', 'public.ai_daily_usage', 'SELECT') then
    raise exception 'Client role can read private accounting or model cache';
  end if;
  v_claim := public.claim_ai_request(v_user, 'daily-coach', repeat('a', 64));
  if v_claim ->> 'state' <> 'allowed' then raise exception 'First request not allowed'; end if;
  if public.claim_ai_request(v_user, 'daily-coach', repeat('a', 64)) ->> 'state' <> 'pending' then
    raise exception 'Duplicate request did not reuse pending reservation';
  end if;
  perform public.finish_ai_request(v_user, 'daily-coach', repeat('a', 64), (v_claim ->> 'lease_id')::uuid, '{"ok":true}');
  if public.claim_ai_request(v_user, 'daily-coach', repeat('a', 64)) ->> 'state' <> 'cached' then
    raise exception 'Completed request not cached';
  end if;
  for i in 1..11 loop
    v_claim := public.claim_ai_request(v_user, 'daily-coach', lpad(i::text, 64, '0'));
    if v_claim ->> 'state' <> 'allowed' then raise exception 'Budget exhausted early'; end if;
    perform public.finish_ai_request(v_user, 'daily-coach', lpad(i::text, 64, '0'), (v_claim ->> 'lease_id')::uuid, '{"ok":true}');
  end loop;
  if public.claim_ai_request(v_user, 'daily-coach', repeat('b', 64)) ->> 'state' <> 'quota' then
    raise exception 'Budget was not enforced';
  end if;
  if (select request_count from public.ai_daily_usage where user_id = v_user and endpoint = 'daily-coach') <> 12 then
    raise exception 'Cache hits or duplicate leases consumed extra budget';
  end if;
  if public.claim_ai_request(current_setting('velora.test_other_user_id')::uuid, 'daily-coach', repeat('a',64)) ->> 'state' <> 'allowed' then
    raise exception 'Another user was blocked by the first user budget';
  end if;
  v_claim := public.claim_ai_request(v_user, 'meal-estimate', repeat('c',64));
  if public.claim_ai_request(v_user, 'meal-estimate', repeat('d',64)) ->> 'state' <> 'allowed'
      or public.claim_ai_request(v_user, 'meal-estimate', repeat('e',64)) ->> 'state' <> 'pending' then
    raise exception 'Two-request pending cap was not enforced';
  end if;
  update public.ai_request_cache set expires_at = now() - interval '1 second'
    where user_id = v_user and endpoint = 'meal-estimate' and request_hash = repeat('c',64);
  v_replacement := public.claim_ai_request(v_user, 'meal-estimate', repeat('c',64));
  if v_replacement ->> 'state' <> 'allowed' or v_replacement ->> 'lease_id' = v_claim ->> 'lease_id' then
    raise exception 'Expired request did not get a fresh lease';
  end if;
  perform public.finish_ai_request(v_user, 'meal-estimate', repeat('c',64), (v_claim ->> 'lease_id')::uuid, '{"stale":true}');
  if exists (select 1 from public.ai_request_cache where user_id = v_user and endpoint = 'meal-estimate'
      and request_hash = repeat('c',64) and (status <> 'pending' or response is not null)) then
    raise exception 'Stale completion replaced a newer lease';
  end if;
  perform public.finish_ai_request(v_user, 'meal-estimate', repeat('c',64), (v_replacement ->> 'lease_id')::uuid, '{"fresh":true}');
  if public.claim_ai_request(v_user, 'meal-estimate', repeat('c',64)) -> 'response' <> '{"fresh":true}'::jsonb then
    raise exception 'Latest completion was not cached';
  end if;
  if (select request_count from public.ai_daily_usage where user_id = v_user and endpoint = 'meal-estimate') <> 3 then
    raise exception 'Pending-cap or cached requests consumed extra allowance';
  end if;
end;
$$;

select set_config('request.jwt.claims', jsonb_build_object(
  'sub', current_setting('velora.test_user_id'), 'role', 'authenticated',
  'email', current_setting('velora.test_user_id') || '@velora-test.invalid')::text, true);
set local role authenticated;

do $$
declare
  v_user uuid := auth.uid();
  v_snapshot jsonb := jsonb_build_object('id', gen_random_uuid(), 'user_id', auth.uid(),
    'snapshot_date', current_date, 'health_snapshot', '{}'::jsonb, 'ai_context_state', '{}'::jsonb, 'model', 'test-original');
  v_card jsonb := jsonb_build_object('id', gen_random_uuid(), 'user_id', auth.uid(), 'card_type', 'food',
    'title', 'Original', 'summary', 'Summary', 'action', 'Action', 'why_this_today', 'Reason', 'confidence', 0.5);
  v_id uuid;
  v_check_in uuid := gen_random_uuid();
  v_first_plan uuid := gen_random_uuid();
  v_second_plan uuid := gen_random_uuid();
begin
  v_id := public.replace_coach_snapshot(v_snapshot, jsonb_build_array(v_card));
  begin
    perform public.replace_coach_snapshot(v_snapshot || '{"model":"should-rollback"}',
      jsonb_build_array(v_card || '{"card_type":"invalid"}'));
    raise exception 'Invalid card accepted';
  exception when invalid_text_representation then null;
  end;
  if (select model from public.coach_snapshots where id = v_id) <> 'test-original'
    or (select count(*) from public.coach_cards where snapshot_id = v_id) <> 1 then
    raise exception 'Snapshot/card replacement did not roll back atomically';
  end if;
  begin
    perform public.replace_important_notes(current_setting('velora.test_other_user_id')::uuid, array['unauthorized']);
    raise exception 'Cross-account note replacement accepted';
  exception when insufficient_privilege then null;
  end;
  perform public.replace_important_notes(v_user, array['Keep this safety note']);
  begin
    perform public.replace_important_notes(v_user, array[repeat('x', 2001)]);
    raise exception 'Oversized note accepted';
  exception when invalid_parameter_value then null;
  end;
  if (select count(*) from public.important_notes where user_id = v_user and is_active and body = 'Keep this safety note') <> 1 then
    raise exception 'Failed note replacement lost prior active notes';
  end if;
  begin
    insert into public.coach_cards(user_id,snapshot_id,card_type,title,summary,action,why_this_today)
      values(v_user,current_setting('velora.test_other_snapshot_id')::uuid,'food','Test','Test','Test','Test');
    raise exception 'Cross-account card parent accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.workout_coach_results(user_id,result_date,result,model,check_in_id)
      values(v_user,current_date,'{}','test',current_setting('velora.test_other_check_in_id')::uuid);
    raise exception 'Cross-account check-in parent accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.workout_logs(user_id,workout_result_id)
      values(v_user,current_setting('velora.test_other_workout_id')::uuid);
    raise exception 'Cross-account workout parent accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.ai_context_states(user_id,last_coach_snapshot_id)
      values(v_user,current_setting('velora.test_other_snapshot_id')::uuid);
    raise exception 'Cross-account AI context parent accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.meal_detail_templates(user_id,title,normalized_title,details,source_meal_record_id)
      values(v_user,'Test','test','Test',current_setting('velora.test_other_meal_id')::uuid);
    raise exception 'Cross-account meal template parent accepted';
  exception when insufficient_privilege then null;
  end;
  insert into public.check_ins(id,user_id) values(v_check_in,v_user);
  insert into public.workout_coach_results(id,user_id,result_date,result,model,context_key,check_in_id)
    values(v_first_plan,v_user,current_date,'{"plan":"performed"}','test','context-one',v_check_in);
  insert into public.workout_logs(user_id,workout_result_id,status)
    values(v_user,v_first_plan,'completed');
  insert into public.workout_coach_results(id,user_id,result_date,result,model,context_key)
    values(v_second_plan,v_user,current_date,'{"plan":"new"}','test','context-two');
  begin
    update public.workout_coach_results set result = '{"plan":"overwritten"}' where id = v_first_plan;
    raise exception 'Logged plan was mutable';
  exception when check_violation then null;
  end;
  begin
    update public.workout_coach_results set check_in_id = null where id = v_first_plan;
    raise exception 'Logged plan readiness was directly mutable';
  exception when check_violation then null;
  end;
  delete from public.check_ins where id = v_check_in;
  if (select check_in_id from public.workout_coach_results where id = v_first_plan) is not null then
    raise exception 'Deleted readiness check-in did not detach from logged plan';
  end if;
  if (select result ->> 'plan' from public.workout_coach_results where id = v_first_plan) <> 'performed'
    or not exists (select 1 from public.workout_logs where workout_result_id = v_first_plan) then
    raise exception 'New workout version damaged performed-plan history';
  end if;
end;
$$;
reset role;
rollback;
