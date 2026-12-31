-- Fast decks, second try (docs/RANKED_MODEL.md, "Fast decks"). Not applied: move it to supabase/migrations under its own timestamp to use it.
--
-- Caleb, 2026-12-31: "i dont want it to earn no points, that makes the game pointless. I like the idea of just giving them a hard opponent".
-- So the rule that a fourth fast win pays nothing (20261231190455_ranked_fast_wins.sql, never switched on) goes, and every win pays in
-- full. Instead, behind the switch `rankedCounter`, a player who won at least three of their last ten ranked games against the AI by
-- their own turn 5 meets an AI deck 1 Power stronger, and the ticket says `counter: true`, which asks the app for a deck that answers
-- the player's. An app that doesn't know the word brings the stronger deck. `ranked_ai_games.turns` and the code that fills it stay.

-- 1. mm_ranked_apply as it was before.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_apply(uuid, text, integer, text, uuid, uuid, boolean)'::regprocedure);
  v_rule text := '
    elsif p_source = ''ai'' and public.mm_ranked_fast_spent(p_uid, p_ai_game) then
      v_fast := true;';
  v_var text := '
  v_fast boolean := false;';
  v_end text := '
    || case when v_fast then jsonb_build_object(''fast'', true) else ''{}''::jsonb end';
begin
  if position(v_rule in v_def) = 0 or position(v_var in v_def) = 0 or position(v_end in v_def) = 0 then raise exception 'mm_ranked_apply changed'; end if;
  execute replace(replace(replace(v_def, v_rule, ''), v_var, ''), v_end, '');
end $$;
drop function public.mm_ranked_fast_spent(uuid, uuid);
update public.app_settings set value = value - 'rankedFastWins', updated_at = now() where key = 'switches' and value ? 'rankedFastWins';

-- 2. True when at least three of the last ten finished ranked games against the AI were wins by the player's own turn 5 (XMage counts both
-- players' turns, so 10). It looks at the player, not the deck, so changing decks doesn't reset it.
create or replace function public.mm_ranked_fast(p_uid uuid) returns boolean
language sql stable set search_path = '' as $$
  select count(*) filter (where l.result = 'win' and l.turns <= 10) >= 3
    from (select g.result, g.turns from public.ranked_ai_games g
           where g.user_id = p_uid and g.settlement in ('counted', 'abandoned')
           order by g.settled_at desc, g.id limit 10) l $$;
revoke all on function public.mm_ranked_fast(uuid) from public, anon, authenticated;

-- 3. The ticket. Someone who just lost twice is eased and never countered, and placements stay the same for everybody.
alter table public.ranked_ai_games add column if not exists countered boolean;

do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_ticket_ai(uuid)'::regprocedure);
  v_var text := 'v_power numeric;';
  v_eased text := 'v_eased := coalesce(public.mm_ranked_eased(p_uid, s.season), false);';
  v_less text := 'round(greatest(v_power - case when v_eased then 1.3 else 0 end, 1), 2)';
  v_out text := '''eased'', v_eased);';
begin
  if position(v_var in v_def) = 0 or position(v_eased in v_def) = 0 or position(v_less in v_def) = 0 or position(v_out in v_def) = 0 then
    raise exception 'mm_ranked_ticket_ai changed';
  end if;
  v_def := replace(v_def, v_var, v_var || '
  v_counter boolean;');
  v_def := replace(v_def, v_eased, v_eased || '
  v_counter := not v_eased and s.placement_left = 0 and public.mm_ranked_switch(''rankedCounter'') and public.mm_ranked_fast(p_uid);');
  v_def := replace(v_def, v_less, 'round(least(greatest(v_power - case when v_eased then 1.3 when v_counter then -1 else 0 end, 1), 10), 2)');
  -- `counter` is only there when it is true.
  execute replace(v_def, v_out, '''eased'', v_eased) || case when v_counter then jsonb_build_object(''counter'', true) else ''{}''::jsonb end;');
end $$;

do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_ai_start2(integer)'::regprocedure);
  v_old text := 'eased = (v_ai->>''eased'')::boolean';
begin
  if position(v_old in v_def) = 0 then raise exception 'mm_ranked_ai_start2 changed'; end if;
  execute replace(v_def, v_old, v_old || ', countered = (v_ai->>''counter'')::boolean');
end $$;
