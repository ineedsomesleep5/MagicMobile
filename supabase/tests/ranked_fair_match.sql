-- The ranked proposal (supabase/pending/ranked_fair_match.sql, docs/RANKED_MODEL.md), run by `verify-ranked.mjs --pending`.
-- The expected numbers are the ones scripts/ranked/test_ranked_model.py checks in Python.
insert into auth.users(id,aud,role,email) values
 ('da100000-0000-0000-0000-000000000001','authenticated','authenticated','fair1@example.invalid'),
 ('da100000-0000-0000-0000-000000000002','authenticated','authenticated','fair2@example.invalid');
insert into public.profiles(id, display_name, username) values
 ('da100000-0000-0000-0000-000000000001', 'FairOne', 'FairOne'), ('da100000-0000-0000-0000-000000000002', 'FairTwo', 'FairTwo');
-- Known numbers, whatever the suites before this one left in the table.
update public.ranked_fair_tuning set power_low = v.low, power_high = v.high, mistakes_division_iv = v.m4, mistakes_division_i = v.m1, ai_skill = v.skill
  from (values (0, 3, 4, 15, 15, 1), (1, 4, 5, 15, 15, 2), (2, 6, 7, 5, 2, 3), (3, 6.75, 7.75, 2, 0, 4), (4, 8, 9, 0, 0, 6), (5, 8.75, 9.75, 0, 0, 6))
       v(tier, low, high, m4, m1, skill)
 where ranked_fair_tuning.tier = v.tier;
-- FairOne is in Gold IV and placed, FairTwo in Platinum IV.
insert into public.ranked_standings(user_id, season, points, peak_points, wins, losses, placement_left) values
 ('da100000-0000-0000-0000-000000000001', public.mm_season_for(now()), 32, 32, 9, 5, 0),
 ('da100000-0000-0000-0000-000000000002', public.mm_season_for(now()), 48, 48, 9, 5, 0);

do $t$ declare one uuid := 'da100000-0000-0000-0000-000000000001'; two uuid := 'da100000-0000-0000-0000-000000000002'; r jsonb; g uuid; begin
  -- Off: the ticket, the underdog pip and the pairing are today's.
  if public.mm_ranked_ticket_ai(one) <> public.mm_ranked_ai_tuning_for(32) then raise exception 'off: %', public.mm_ranked_ticket_ai(one); end if;
  if not public.mm_ranked_may_pair(8, 12, 2, 3, now()) or public.mm_ranked_may_pair(8, 13, 2, 2, now() - interval '1 minute') then raise exception 'off: pairing'; end if;
  r := public.mm_ranked_apply(two, 'win', 2, 'ai', null, null, false);
  if r->>'pointsAfter' <> '50' then raise exception 'off: underdog %', r; end if;

  update public.app_settings set value = value || '{"rankedFair": true, "rankedUnderdogToGold": true, "rankedWiden": true}' where key = 'switches';
  -- On: the same place, from the new table.
  r := public.mm_ranked_ticket_ai(one);
  if r <> '{"aiSkill":3,"aiMistakePercent":5,"aiPower":6.13,"fairTier":2,"eased":false}'::jsonb then raise exception 'on: %', r; end if;
  -- Platinum's underdog win is one pip now, Gold's still pays the bonus.
  r := public.mm_ranked_apply(two, 'win', 2, 'ai', null, null, false);
  if r->>'pointsAfter' <> '51' or r->'bonuses' <> '[]'::jsonb then raise exception 'underdog in platinum: %', r; end if;
  r := public.mm_ranked_apply(one, 'win', 1, 'ai', null, null, false);
  if r->>'pointsAfter' <> '35' then raise exception 'underdog in gold: %', r; end if;
  -- Two real losses: 1.3 Power easier. Two quick concessions: not.
  for i in 1..2 loop
    insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at)
    values (one, 2, now() - interval '10 minutes', 'loss', 'counted', now()) returning id into g;
    perform public.mm_ranked_apply(one, 'loss', 2, 'ai', null, g, false);
  end loop;
  r := public.mm_ranked_ticket_ai(one);
  if r->>'eased' <> 'true' or r->>'aiPower' <> '4.83' then raise exception 'eased: %', r; end if;
  update public.ranked_ai_games set created_at = settled_at - interval '20 seconds' where user_id = one;
  if public.mm_ranked_ticket_ai(one)->>'eased' <> 'false' then raise exception 'conceding at once eased the next game'; end if;
  -- Placements have their own row, whatever the hidden climb says.
  update public.ranked_standings set placement_left = 3 where user_id = one;
  r := public.mm_ranked_ticket_ai(one);
  if r->>'aiSkill' <> '2' or r->>'aiPower' <> '8.00' or r->>'fairTier' <> '6' then raise exception 'placements: %', r; end if;
  -- Pairing widens: half a tier at once, two tiers after 18 seconds.
  if public.mm_ranked_may_pair(8, 12, 2, 2, now()) or not public.mm_ranked_may_pair(8, 10, 2, 3, now())
     or not public.mm_ranked_may_pair(8, 12, 2, 3, now() - interval '7 seconds') or public.mm_ranked_may_pair(8, 14, 2, 2, now() - interval '7 seconds')
     or not public.mm_ranked_may_pair(8, 14, 2, 4, now() - interval '13 seconds') or not public.mm_ranked_may_pair(8, 16, 2, 5, now() - interval '19 seconds')
     or public.mm_ranked_may_pair(8, 17, 2, 2, now() - interval '39 seconds') then raise exception 'widening'; end if;
end $t$;

-- The ticket itself carries and stores it.
set local role authenticated;
select set_config('request.jwt.claim.sub','da100000-0000-0000-0000-000000000001',true);
do $t$ declare r jsonb; begin
  r := public.mm_ranked_ai_start2(2);
  if r->>'fairTier' <> '6' or r->>'seed' is null then raise exception 'ticket: %', r; end if;
  begin perform public.mm_ranked_fair_retune(true); raise exception 'a player may retune';
  exception when insufficient_privilege then null; end;
  begin perform 1 from public.ranked_fair_tuning; raise exception 'table readable';
  exception when insufficient_privilege then null; end;
end $t$;
reset role;

-- The weekly step: Gold won 700 of 1,000 against a target of 60%: half of the 0.44 log-odds is 0.82 Power. Silver's 50 games are too few.
do $t$ declare r record; begin
  if (select count(*) from public.ranked_ai_games where fair_tier = 6 and eased is false) <> 1 then raise exception 'ticket not stored'; end if;
  insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at, fair_tier)
  select 'da100000-0000-0000-0000-000000000002', 2, now() - interval '1 hour', case when n <= 700 then 'win' else 'loss' end, 'counted', now(), 2
    from generate_series(1, 1000) n;
  insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at, fair_tier)
  select 'da100000-0000-0000-0000-000000000002', 2, now() - interval '1 hour', 'loss', 'counted', now(), 1 from generate_series(1, 50) n;
  select * into r from public.mm_ranked_fair_retune(false) x where x.tier = 2;
  if r.new_low <> 6.82 or r.new_high <> 7.82 or r.games <> 1000 then raise exception 'retune: %', r; end if;
  if (select f.power_low from public.ranked_fair_tuning f where f.tier = 2) <> 6 then raise exception 'a preview changed the table'; end if;
  perform public.mm_ranked_fair_retune(true);
  if (select f.power_low from public.ranked_fair_tuning f where f.tier = 2) <> 6.82 or (select f.power_low from public.ranked_fair_tuning f where f.tier = 1) <> 4
     -- Platinum's 6.75 would now start below Gold: it is lifted to it.
     or (select f.power_low from public.ranked_fair_tuning f where f.tier = 3) <> 6.82 then raise exception 'retune not applied'; end if;
  if (select people_won from public.ranked_fair_week where fair_tier = 2) <> 0.7 then raise exception 'week view'; end if;
end $t$;

-- Two people a tier and a half apart: not at once, but on a poll after twelve seconds; the one who polls hosts.
set local role authenticated;
select set_config('request.jwt.claim.sub','da100000-0000-0000-0000-000000000001',true);
select set_config('test.fair1', public.mm_ranked_enqueue('fair-proto', 8, 2)->>'ticket', true);
select set_config('request.jwt.claim.sub','da100000-0000-0000-0000-000000000002',true);
do $t$ declare r jsonb; begin
  r := public.mm_ranked_enqueue('fair-proto', 14, 2);
  if r->>'status' <> 'waiting' then raise exception 'paired too early: %', r; end if;
  perform set_config('test.fair2', r->>'ticket', true);
end $t$;
reset role;
update public.ranked_queue set created_at = now() - interval '14 seconds' where protocol = 'fair-proto';
set local role authenticated;
select set_config('request.jwt.claim.sub','da100000-0000-0000-0000-000000000002',true);
do $t$ declare r jsonb; begin
  r := public.mm_ranked_poll(current_setting('test.fair2')::uuid);
  if r->>'status' <> 'matched' or r->>'role' <> 'host' then raise exception 'poll did not pair: %', r; end if;
end $t$;
select set_config('request.jwt.claim.sub','da100000-0000-0000-0000-000000000001',true);
do $t$ declare r jsonb; begin
  r := public.mm_ranked_poll(current_setting('test.fair1')::uuid);
  if r->>'status' <> 'matched' or r->>'role' <> 'guest' then raise exception 'the other side: %', r; end if;
end $t$;
reset role;
update public.app_settings set value = value - 'rankedFair' - 'rankedUnderdogToGold' - 'rankedWiden' where key = 'switches';
