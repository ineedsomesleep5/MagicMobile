-- Game facts, Quick Match's levels and the weekly step (supabase/pending/game_facts.sql).
insert into auth.users(id,aud,role,email) select ('da5000' || lpad(n::text, 2, '0') || '-0000-0000-0000-000000000001')::uuid,'authenticated','authenticated','facts' || n || '@example.invalid' from generate_series(1, 14) n;
insert into public.profiles(id, display_name, username) select ('da5000' || lpad(n::text, 2, '0') || '-0000-0000-0000-000000000001')::uuid, 'Facts' || n, 'Facts' || n from generate_series(1, 14) n;
insert into public.ranked_ai_games(id, user_id, deck_bracket, created_at, result, settlement, settled_at, turns, ai_skill, ai_mistakes, fair_tier, eased, countered) values
 ('da500000-0000-0000-0000-0000000000a1', 'da500001-0000-0000-0000-000000000001', 3, now() - interval '20 minutes', 'win', 'counted', now(), 9, 4, 2, 3, false, true),
 ('da500000-0000-0000-0000-0000000000a2', 'da500002-0000-0000-0000-000000000001', 3, now() - interval '20 minutes', 'win', 'counted', now(), 9, 4, 2, 3, false, null);

set local role authenticated;
select set_config('request.jwt.claim.sub','da500001-0000-0000-0000-000000000001',true);
do $t$ declare c uuid := 'da500000-0000-0000-0000-0000000000c1'; begin
  -- Off: refused with the word the apps take as "not yet".
  begin perform public.mm_game_facts(c, now(), 'ios', 91, 'quick', 'win', '{}'); raise exception 'collected while off';
  exception when others then if sqlerrm <> 'feature_unavailable' then raise; end if; end;
  if public.mm_app_config('ios', 91) ? 'quickMatch' then raise exception 'levels while off'; end if;
end $t$;
reset role;
update public.app_settings set value = value || '{"gameFacts": true, "quickFair": true}' where key = 'switches';

set local role authenticated;
select set_config('request.jwt.claim.sub','da500001-0000-0000-0000-000000000001',true);
do $t$ declare c uuid := 'da500000-0000-0000-0000-0000000000c1'; n int := 0; bad text; begin
  if not public.mm_game_facts(c, now(), 'ios', 91, 'quick', 'loss', '{"level": "hard", "ended": "commander", "turns": 14, "seconds": 640, "wentFirst": false,
      "mulligans": 1, "life": 12, "foeLife": 31, "aiDeck": "grave-danger", "deckFile": 3, "aiPower": 5.1, "aiSkill": 5, "aiMistakes": 0, "commander": "Krenko, Mob Boss",
      "bracket": 3, "creatures": 30, "tokens": 12, "gear": 1, "cheap": 28, "counterspells": 0, "email": "me@example.com"}') then raise exception 'refused'; end if;
  if public.mm_game_facts(c, now(), 'ios', 91, 'quick', 'loss', '{}') then raise exception 'stored twice'; end if;
  -- Bad values are left out, the game stays; another player's ticket is not taken.
  if not public.mm_game_facts('da500000-0000-0000-0000-0000000000c2', now(), 'web', null, 'ranked', 'win', '{"level": "hard", "ended": "magic", "turns": "nine", "life": 1e9,
      "aiDeck": "Robert; drop table", "aiSkill": 44, "commander": "a\u0007b", "ticket": "da500000-0000-0000-0000-0000000000a2"}') then raise exception 'refused with bad values'; end if;
  -- The player's own ticket: the server's numbers win.
  if not public.mm_game_facts('da500000-0000-0000-0000-0000000000c3', now(), 'android', 61, 'ranked', 'win', '{"turns": 99, "aiSkill": 1, "aiMistakes": 50, "aiDeck": "grave-danger",
      "ticket": "da500000-0000-0000-0000-0000000000a1"}') then raise exception 'refused with a ticket'; end if;
  foreach bad in array array['{"p":"switch"}', '{"m":"party"}', '{"r":"tie"}', '{"f":[]}'] loop
    begin
      perform public.mm_game_facts(gen_random_uuid(), now(), coalesce(bad::jsonb->>'p', 'ios'), 91, coalesce(bad::jsonb->>'m', 'quick'), coalesce(bad::jsonb->>'r', 'win'), coalesce(bad::jsonb->'f', '{}'));
      raise exception 'took %', bad;
    exception when others then if sqlerrm <> 'invalid_report' then raise; end if; end;
  end loop;
  begin perform 1 from public.game_facts; raise exception 'a player read the facts'; exception when insufficient_privilege then null; end;
  begin perform 1 from public.game_facts_by_place; raise exception 'a player read a view'; exception when insufficient_privilege then null; end;
  begin perform 1 from public.tuning_steps; raise exception 'a player read the steps'; exception when insufficient_privilege then null; end;
  begin perform public.mm_tune(true); raise exception 'a player may tune'; exception when insufficient_privilege then null; end;
  if public.mm_app_config('ios', 91)->'quickMatch' <> '{"easy": {"power": 3.50, "skill": 2}, "medium": {"power": 5.50, "skill": 3}, "hard": {"power": 7.50, "skill": 5}}'::jsonb
     or not public.mm_app_config('ios', 91) ? 'switches' then raise exception 'levels: %', public.mm_app_config('ios', 91); end if;
end $t$;
reset role;

do $t$ declare f public.game_facts; begin
  select * into f from public.game_facts where client_id = 'da500000-0000-0000-0000-0000000000c1';
  if (f.level, f.ended, f.turns, f.went_first, f.mulligans, f.life, f.foe_life, f.ai_deck, f.ai_power, f.commander, f.tokens, f.checked, f.tier is null)
     is distinct from ('hard'::text, 'commander'::text, 14::smallint, false, 1::smallint, 12, 31, 'grave-danger'::text, 5.10::numeric(4,2), 'Krenko, Mob Boss'::text, 12::smallint, false, true) then raise exception 'quick: %', row_to_json(f); end if;
  select * into f from public.game_facts where client_id = 'da500000-0000-0000-0000-0000000000c2';
  if num_nonnulls(f.level, f.ended, f.turns, f.life, f.ai_deck, f.ai_skill, f.commander, f.ticket, f.tier, f.countered) <> 0 or f.checked then raise exception 'bad values kept: %', row_to_json(f); end if;
  select * into f from public.game_facts where client_id = 'da500000-0000-0000-0000-0000000000c3';
  if (f.turns, f.ai_skill, f.ai_mistakes, f.tier, f.checked, f.countered) is distinct from (9::smallint, 4::smallint, 2::smallint, 3::smallint, true, true) then raise exception 'ticket: %', row_to_json(f); end if;
  -- The hourly limit, then the newest 2,000.
  insert into public.game_facts(user_id, client_id, played_at, mode, result) select 'da500002-0000-0000-0000-000000000001', gen_random_uuid(), now(), 'casual', 'win' from generate_series(1, 100);
  perform set_config('request.jwt.claim.sub', 'da500002-0000-0000-0000-000000000001', true);
  begin perform public.mm_game_facts(gen_random_uuid(), now(), 'ios', 91, 'quick', 'win', '{}'); raise exception 'no rate limit';
  exception when others then if sqlerrm <> 'too_many_reports' then raise; end if; end;
  insert into public.game_facts(user_id, client_id, played_at, mode, result, created_at)
    select 'da500003-0000-0000-0000-000000000001', gen_random_uuid(), now() - make_interval(hours => n), 'casual', 'win', now() - interval '1 day' from generate_series(1, 2000) n;
  perform set_config('request.jwt.claim.sub', 'da500003-0000-0000-0000-000000000001', true);
  perform public.mm_game_facts(gen_random_uuid(), now(), 'ios', 91, 'casual', 'win', '{}');
  if (select count(*) from public.game_facts where user_id = 'da500003-0000-0000-0000-000000000001') <> 2000 then raise exception 'kept more than 2,000'; end if;
  -- It goes with the profile.
  delete from public.profiles where id = 'da500003-0000-0000-0000-000000000001';
  if exists (select 1 from public.game_facts where user_id = 'da500003-0000-0000-0000-000000000001') then raise exception 'facts outlived the profile'; end if;
  delete from public.game_facts;
end $t$;

-- The views.
insert into public.ai_deck_facts values ('t-wall', 'Wall', 'A', 2, 5, 2, 0, 0, -1), ('t-rush', 'Rush', 'B', 2, 5, -1, 0, 0, 2) on conflict do nothing;
insert into public.deck_style_norms values ('creatures', 30, 5), ('tokens', 7, 5), ('gear', 3, 3), ('cheap', 25, 8), ('counterspells', 1, 2) on conflict (style) do update set mean = excluded.mean, spread = excluded.spread;
insert into public.game_facts(user_id, client_id, played_at, mode, level, result, ai_deck, creatures, tokens, gear, cheap, counterspells, went_first)
select 'da500001-0000-0000-0000-000000000001', gen_random_uuid(), now() - interval '20 days', 'quick', 'easy', case when n <= 3 then 'win' else 'loss' end, 't-wall', 14, 1, 17, 20, 0, n <= 5 from generate_series(1, 10) n;
do $t$ declare r record; begin
  select * into r from public.game_facts_by_shape where ai_has_most = 'removal';
  if (r.mode, r.leans_on, r.games, r.won) is distinct from ('quick'::text, 'gear'::text, 10::bigint, 0.30::numeric) or r.low <> 0.11 or r.high <> 0.60 then raise exception 'shape: %', row_to_json(r); end if;
  select * into r from public.game_facts_by_place where place = 'easy';
  if r.won_going_first <> 0.60 or r.won_going_second <> 0 then raise exception 'place: %', row_to_json(r); end if;
  if (select name from public.game_facts_by_ai_deck where ai_deck = 't-wall') <> 'Wall' then raise exception 'by deck'; end if;
end $t$;
delete from public.game_facts;

-- The weekly step. test_week fills one level's week: `p_won` of `p_games`, over twelve players, as if last week's step was seven days ago.
create function public.test_week(p_level text, p_won integer, p_games integer, p_players integer default 12) returns text language plpgsql as $f$
declare v text; begin
  delete from public.game_facts;
  update public.tuning_steps set created_at = created_at - interval '7 days';
  insert into public.game_facts(user_id, client_id, played_at, mode, level, result, source)
  select ('da5000' || lpad((case when n % p_players = 2 then 13 else n % p_players + 1 end)::text, 2, '0') || '-0000-0000-0000-000000000001')::uuid, gen_random_uuid(), now() - interval '1 day', 'quick', p_level,
         case when n <= p_won then 'win' else 'loss' end, 'app' from generate_series(1, p_games) n;
  select t.verdict || ' ' || t.new_power into v from public.mm_tune(true) t where t.what = 'quick' and t.key = p_level;
  return v;
end $f$;
do $t$ declare v text; begin
  delete from public.ranked_ai_games where fair_tier is not null;
  -- autoTune off: it says what it would do and does nothing.
  v := public.test_week('medium', 210, 300);
  if v <> 'move 6.32' or exists (select 1 from public.tuning_steps) or (select power from public.quick_fair_tuning where level = 'medium') <> 5.5 then raise exception 'off: %', v; end if;
  update public.app_settings set value = value || '{"autoTune": true}' where key = 'switches';
  -- 70% where 60% is wanted is 0.82 Power; 98% would be far more than the one it may move.
  v := public.test_week('medium', 190, 199); if v <> 'few games 5.50' then raise exception 'few games: %', v; end if;
  v := public.test_week('medium', 280, 300, 9); if v not like 'few games%' then raise exception 'few players: %', v; end if;
  v := public.test_week('medium', 295, 300); if v <> 'move 6.50' then raise exception 'one Power at most: %', v; end if;
  if (select t.verdict from public.mm_tune(true) t where t.key = 'medium') <> 'this week' then raise exception 'twice in a week'; end if;
  -- Hard started at 7.5, still above medium; medium is on its target now.
  v := public.test_week('medium', 180, 300); if v <> 'on target 6.50' then raise exception 'on target: %', v; end if;
  -- Harder AI, yet people win more, twice: stopped, and it stays so until somebody looks.
  v := public.test_week('medium', 200, 300); if v not like 'move%' then raise exception 'first: %', v; end if;
  v := public.test_week('medium', 220, 300); if v not like 'move%' then raise exception 'worse once: %', v; end if;
  v := public.test_week('medium', 240, 300); if v not like 'stopped%' then raise exception 'worse twice: %', v; end if;
  v := public.test_week('medium', 250, 300); if v not like 'stopped%' then raise exception 'stays stopped: %', v; end if;
  if (select count(*) from public.tuning_steps where key = 'medium') <> 4 then raise exception 'steps: %', (select count(*) from public.tuning_steps); end if;
  update public.tuning_steps set released = true where id = (select max(id) from public.tuning_steps where key = 'medium');
  v := public.test_week('medium', 250, 300); if v not like 'move%' then raise exception 'released: %', v; end if;
  -- One person's 300 games count as 30.
  v := public.test_week('easy', 300, 300, 1); if v not like 'few games%' then raise exception 'one player tunes for all: %', v; end if;
  -- Easy climbing past medium lifts it.
  update public.quick_fair_tuning set power = 5 where level = 'medium'; update public.quick_fair_tuning set power = 4.6 where level = 'easy';
  update public.tuning_steps set created_at = created_at - interval '7 days';
  v := public.test_week('easy', 295, 300);
  if v <> 'move 5.60' or (select power from public.quick_fair_tuning where level = 'medium') <> 5.6 then raise exception 'lifted: % %', v, (select power from public.quick_fair_tuning where level = 'medium'); end if;
  -- Ranked rows come from the server's tickets, never from what an app says.
  insert into public.ranked_ai_games(user_id, deck_bracket, result, settlement, settled_at, fair_tier, countered)
  select ('da5000' || lpad((case when n % 12 = 2 then 13 else n % 12 + 1 end)::text, 2, '0') || '-0000-0000-0000-000000000001')::uuid, 2, case when n <= 210 then 'win' else 'loss' end, 'counted', now(), 2, n > 300 from generate_series(1, 330) n;
  if (select (w.games, w.won) from public.tuning_week w where w.what = 'ranked' and w.key = '2') is distinct from (300, 210) then raise exception 'ranked week: %', (select row_to_json(w) from public.tuning_week w where w.what = 'ranked' and w.key = '2'); end if;
  if (select t.verdict from public.mm_tune(false) t where t.what = 'ranked' and t.key = '2') <> 'move' then raise exception 'ranked step'; end if;
end $t$;
drop function public.test_week(text, integer, integer, integer);
delete from public.ranked_ai_games where user_id::text like 'da5000%';
delete from public.profiles where id::text like 'da5000%';
update public.app_settings set value = value - 'gameFacts' - 'quickFair' - 'autoTune' where key = 'switches';
