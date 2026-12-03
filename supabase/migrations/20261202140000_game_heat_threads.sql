-- Heat reports split Android's "updates" by what its threads do (heat, 2026-12-02): cpuRender (RenderThread, hwui),
-- cpuGC (the garbage collector's threads), cpuWorkers (coroutine workers: card art decoding, poll handling) and cpuEngine
-- (the engine's game thread). Android's updates were 52% of the CPU against iPhone's 6%; these say which part. Only the
-- kept names change; everything else is as in 20261102120000_game_heat.sql.
create or replace function public.mm_game_heat(
  p_client_id uuid, p_played_at timestamptz, p_platform text, p_build integer, p_device text, p_os text, p_mode text,
  p_stats jsonb, p_ai_skill integer default null, p_board text default null, p_table text default null,
  p_motion text default null, p_effects text default null) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := public.mm_require_profile();
  v_name constant text := '^[a-z0-9-]{1,40}$';
  v_stats jsonb;
  v_id bigint;
begin
  if p_client_id is null or p_played_at is null
     or p_played_at > now() + interval '1 day' or p_played_at < now() - interval '1 year'
     or coalesce(p_platform, '') not in ('ios', 'android') or coalesce(p_build, 0) not between 1 and 100000
     or coalesce(btrim(p_device), '') = '' or char_length(p_device) > 40 or p_device ~ '[[:cntrl:]]'
     or char_length(p_os) > 40 or p_os ~ '[[:cntrl:]]'
     or coalesce(p_mode, '') !~ v_name or p_ai_skill not between 0 and 20
     or p_board !~ v_name or p_table !~ v_name or p_motion !~ v_name or p_effects !~ v_name
     or jsonb_typeof(p_stats) is distinct from 'object' then
    raise exception 'invalid_report' using errcode = '22023';
  end if;

  if (select count(*) from public.game_heat where user_id = v_uid and created_at > now() - interval '1 hour') >= 100 then
    raise exception 'too_many_reports' using errcode = 'P0001';
  end if;

  -- Rebuilt from the names we know: nothing else a phone sends is kept.
  select coalesce(jsonb_object_agg(s.name, p_stats -> s.name), '{}'::jsonb) into v_stats
    from (select unnest(array['minutes', 'turns', 'hottest', 'startThermal', 'hotMinutes', 'warmMinutes', 'secondsToWarm',
                              'secondsToHot', 'cpu', 'cpuBoard', 'cpuUpdates', 'cpuAI', 'cpuRender', 'cpuGC', 'cpuWorkers',
                              'cpuEngine', 'slowFrames', 'batteryUsed', 'peakMB', 'lowestHeadroomMB', 'memoryWarnings',
                              'tempStart', 'tempPeak']) as name, 'number' as kind
          union all
          select unnest(array['charging', 'lowPower', 'interrupted']), 'boolean') s
   where jsonb_typeof(p_stats -> s.name) = s.kind;

  insert into public.game_heat (user_id, client_id, played_at, platform, build, device, os, mode, ai_skill, board, table_name,
                                motion, effects, stats)
  values (v_uid, p_client_id, p_played_at, p_platform, p_build, btrim(p_device), nullif(btrim(p_os), ''), p_mode, p_ai_skill,
          p_board, p_table, p_motion, p_effects, v_stats)
  on conflict (user_id, client_id) do nothing
  returning id into v_id;

  if v_id is not null then
    delete from public.game_heat
     where user_id = v_uid
       and id in (select g.id from public.game_heat g where g.user_id = v_uid order by g.played_at desc, g.id desc offset 500);
  end if;
  return v_id is not null;
end $$;
