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
