-- Fast decks (docs/RANKED_MODEL.md), applied 2026-12-31 with the switch `rankedFastWins` off: turn it on with the app that explains it.
--
-- Caleb, 2026-12-31: a deck built to win on turn 4 or 5 every time shouldn't climb to Mythic on the AI. Three wins against the AI by the
-- player's own turn 5 in the last ten ranked games are fine; the next such win earns no points. Slower wins, wins against people and
-- placements always pay, and nothing is ever taken away. It looks at the player, not the commander, so changing decks doesn't reset it.
-- The turn comes from the game record the server has just checked (mm_ranked_ai_record_check); XMage counts both players' turns.

alter table public.ranked_ai_games add column if not exists turns smallint;

create or replace function public.mm_ranked_record_turns(p_record jsonb) returns smallint
language plpgsql immutable set search_path = '' as $$
begin
  return ((p_record->>'end')::jsonb->>'turn')::smallint;
exception when others then return null;
end $$;
revoke all on function public.mm_ranked_record_turns(jsonb) from public, anon, authenticated;

-- True when this win was fast and three of the player's ten ranked games against the AI before it were too.
create or replace function public.mm_ranked_fast_spent(p_uid uuid, p_ai_game uuid) returns boolean
language sql stable set search_path = '' as $$
  select public.mm_ranked_switch('rankedFastWins')
     and coalesce((select g.turns <= 10 from public.ranked_ai_games g where g.id = p_ai_game and g.user_id = p_uid), false)
     and (select count(*) from (select g.result, g.turns from public.ranked_ai_games g
                                 where g.user_id = p_uid and g.id <> p_ai_game and g.settlement in ('counted', 'abandoned')
                                 order by g.settled_at desc, g.id limit 10) l
           where l.result = 'win' and l.turns <= 10) >= 3 $$;
revoke all on function public.mm_ranked_fast_spent(uuid, uuid) from public, anon, authenticated;

-- The turn is kept with the game, switch or not, so there is something to look at before it is switched on.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_ai_settle(uuid, uuid, text, jsonb)'::regprocedure);
  v_old text := 'settled_at = now(), record_check = v_check';
begin
  if position(v_old in v_def) = 0 then raise exception 'mm_ranked_ai_settle changed'; end if;
  execute replace(v_def, v_old, v_old || ', turns = case when v_settlement = ''counted'' then public.mm_ranked_record_turns(p_record) end');
end $$;

do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_apply(uuid, text, integer, text, uuid, uuid, boolean)'::regprocedure);
  v_old text := '    v_streak := v_streak + 1;
    if v_placing then
      v_delta := 8;
    else';
  v_end text := '|| case when v_placing then jsonb_build_object(''placementLeft'', s.placement_left - 1) else ''{}''::jsonb end';
begin
  if position(v_old in v_def) = 0 or position(v_end in v_def) = 0 then raise exception 'mm_ranked_apply changed'; end if;
  v_def := replace(v_def, v_old, '    v_streak := v_streak + 1;
    if v_placing then
      v_delta := 8;
    elsif p_source = ''ai'' and public.mm_ranked_fast_spent(p_uid, p_ai_game) then
      v_fast := true;
    else');
  v_def := replace(v_def, 'v_after integer;', 'v_after integer;
  v_fast boolean := false;');
  -- `fast` rides beside `bonuses`, as `crushed` does: an app that doesn''t know it skips it.
  execute replace(v_def, v_end, v_end || '
    || case when v_fast then jsonb_build_object(''fast'', true) else ''{}''::jsonb end');
end $$;
