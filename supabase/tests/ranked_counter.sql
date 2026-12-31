-- Fast decks meet a harder AI (supabase/migrations/*_ranked_counter.sql), after the rule before it.
insert into auth.users(id,aud,role,email) values ('da400000-0000-0000-0000-000000000001','authenticated','authenticated','counter@example.invalid');
insert into public.profiles(id, display_name, username) values ('da400000-0000-0000-0000-000000000001', 'Counter', 'Counter');
insert into public.ranked_standings(user_id, season, points, peak_points, wins, losses, placement_left)
values ('da400000-0000-0000-0000-000000000001', public.mm_season_for(now()), 32, 32, 9, 5, 0);

create function public.test_game(p_result text, p_turns integer, p_at integer) returns jsonb language plpgsql as $f$
declare g uuid; begin
  insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at, turns)
  values ('da400000-0000-0000-0000-000000000001', 3, now() - interval '1 hour', p_result, 'counted', now() - interval '30 minutes' + make_interval(secs => p_at), p_turns)
  returning id into g;
  return public.mm_ranked_apply('da400000-0000-0000-0000-000000000001', p_result, 3, 'ai', null, g, false);
end $f$;

do $t$
declare u uuid := 'da400000-0000-0000-0000-000000000001'; r jsonb; v_plain numeric; begin
  if to_regprocedure('public.mm_ranked_fast_spent(uuid, uuid)') is not null
     or exists (select 1 from public.app_settings where key = 'switches' and value ? 'rankedFastWins') then raise exception 'the old rule is still there'; end if;
  update public.app_settings set value = value || '{"rankedFair": true}' where key = 'switches';
  v_plain := (public.mm_ranked_ticket_ai(u)->>'aiPower')::numeric;
  -- Every fast win pays in full, however many, and says nothing about it.
  for i in 1..5 loop r := public.test_game('win', 8, i); end loop;
  if r->>'pointsAfter' <> '42' or r ? 'fast' then raise exception 'fast wins pay: %', r; end if;
  update public.ranked_standings set points = 32 where user_id = u;
  -- Off: the usual ticket, without the word.
  r := public.mm_ranked_ticket_ai(u);
  if r ? 'counter' or (r->>'aiPower')::numeric <> v_plain then raise exception 'off: %', r; end if;
  update public.app_settings set value = value || '{"rankedCounter": true}' where key = 'switches';
  r := public.mm_ranked_ticket_ai(u);
  if r->'counter' <> 'true'::jsonb or (r->>'aiPower')::numeric <> v_plain + 1 or r->'eased' <> 'false'::jsonb then raise exception 'on: % (plain %)', r, v_plain; end if;
  -- Placements are the same for everybody.
  update public.ranked_standings set placement_left = 2 where user_id = u;
  if public.mm_ranked_ticket_ai(u) ? 'counter' then raise exception 'countered in placements'; end if;
  update public.ranked_standings set placement_left = 0 where user_id = u;
  -- Never past 10 Power: Mythic's band moved to the top.
  update public.ranked_standings set points = 90 where user_id = u;
  update public.ranked_fair_tuning set power_low = 9, power_high = 10 where tier = 5;
  if (public.mm_ranked_ticket_ai(u)->>'aiPower')::numeric <> 10 then raise exception 'past ten: %', public.mm_ranked_ticket_ai(u); end if;
  update public.ranked_standings set points = 32 where user_id = u;
  -- Two losses: eased, not countered.
  perform public.test_game('loss', 20, 11), public.test_game('loss', 20, 12);
  update public.ranked_standings set points = 32 where user_id = u;
  r := public.mm_ranked_ticket_ai(u);
  if r ? 'counter' or r->'eased' <> 'true'::jsonb or (r->>'aiPower')::numeric <> v_plain - 1.3 then raise exception 'eased: %', r; end if;
  -- One win later the fast wins count again: five of the last ten.
  perform public.test_game('win', 11, 13);
  update public.ranked_standings set points = 32 where user_id = u;
  if not public.mm_ranked_ticket_ai(u) ? 'counter' then raise exception 'countered after a slow win: %', public.mm_ranked_ticket_ai(u); end if;
  -- Slower games push them out: with eight slow games on top, two fast wins are left in the last ten.
  for i in 14..18 loop perform public.test_game('win', 11, i); end loop;
  update public.ranked_standings set points = 32 where user_id = u;
  if public.mm_ranked_fast(u) or public.mm_ranked_ticket_ai(u) ? 'counter' then raise exception 'forgotten'; end if;
  -- A win whose turns nobody knows isn't fast.
  delete from public.ranked_ai_games where user_id = u;
  for i in 1..4 loop perform public.test_game('win', null, i); end loop;
  if public.mm_ranked_fast(u) then raise exception 'unknown turns count'; end if;
  for i in 5..7 loop perform public.test_game('win', 10, i); end loop;
  update public.ranked_standings set points = 32 where user_id = u;
end $t$;

-- The ticket a player gets carries it, and the game remembers it.
set local role authenticated;
select set_config('request.jwt.claim.sub','da400000-0000-0000-0000-000000000001',true);
do $t$ declare r jsonb; begin
  r := public.mm_ranked_ai_start2(2);
  if r->'counter' <> 'true'::jsonb then raise exception 'ticket: %', r; end if;
  perform set_config('test.countered', r->>'id', true);
  begin perform public.mm_ranked_fast('da400000-0000-0000-0000-000000000001'); raise exception 'a player may ask';
  exception when insufficient_privilege then null; end;
end $t$;
reset role;
do $t$ begin
  if (select countered from public.ranked_ai_games where id = current_setting('test.countered')::uuid) is not true then raise exception 'not stored'; end if;
end $t$;
update public.app_settings set value = value - 'rankedCounter' where key = 'switches';
drop function public.test_game(text, integer, integer);
