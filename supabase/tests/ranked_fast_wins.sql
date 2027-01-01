-- The fast-win rule (supabase/migrations/*_ranked_fast_wins.sql).
insert into auth.users(id,aud,role,email) values ('da200000-0000-0000-0000-000000000001','authenticated','authenticated','fast1@example.invalid');
insert into public.profiles(id, display_name, username) values ('da200000-0000-0000-0000-000000000001', 'FastOne', 'FastOne');
insert into public.ranked_standings(user_id, season, points, peak_points, wins, losses, placement_left)
values ('da200000-0000-0000-0000-000000000001', public.mm_season_for(now()), 50, 50, 9, 5, 0);

do $t$
declare
  u uuid := 'da200000-0000-0000-0000-000000000001';
  g uuid; r jsonb; n int := 0;
  games constant text[] := array[  -- result, turns, points after
    'win 10 51', 'win 8 52', 'win 9 53',    -- three fast wins pay
    'win 10 53', 'win 11 54', 'win 8 54',   -- the fourth doesn't; a slower one does; the next fast one doesn't
    'loss 6 53'];                           -- a loss costs what it always did
  x text; p text[];
begin
  if public.mm_ranked_record_turns('{"end":"{\"turn\":9}"}') <> 9 or public.mm_ranked_record_turns('{"end":"x"}') is not null
     or public.mm_ranked_record_turns(null) is not null then raise exception 'turns read from a record'; end if;
  -- Off: a fifth fast win still pays.
  for i in 1..5 loop
    insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at, turns)
    values (u, 3, now() - interval '1 day', 'win', 'counted', now() - interval '1 day' + make_interval(secs => i), 8) returning id into g;
    r := public.mm_ranked_apply(u, 'win', 3, 'ai', null, g, false);
  end loop;
  if r->>'pointsAfter' <> '55' or r ? 'fast' then raise exception 'off: %', r; end if;
  delete from public.ranked_ai_games where user_id = u;
  update public.ranked_standings set points = 50 where user_id = u;
  update public.app_settings set value = value || '{"rankedFastWins": true}' where key = 'switches';
  foreach x in array games loop
    p := string_to_array(x, ' '); n := n + 1;
    insert into public.ranked_ai_games(user_id, deck_bracket, created_at, result, settlement, settled_at, turns)
    values (u, 3, now() - interval '1 hour', p[1], 'counted', now() - interval '1 hour' + make_interval(secs => n), p[2]::int) returning id into g;
    r := public.mm_ranked_apply(u, p[1], 3, 'ai', null, g, false);
    if r->>'pointsAfter' <> p[3] or (r ? 'fast') <> (p[1] = 'win' and r->>'pointsAfter' = r->>'pointsBefore') then raise exception 'game % (%): %', n, x, r; end if;
  end loop;
  -- Against a person it always pays, however fast; and so does a game whose turns nobody knows.
  r := public.mm_ranked_apply(u, 'win', 3, 'match', null, null, false);
  if r->>'pointsAfter' <> '54' then raise exception 'against a person: %', r; end if;
  insert into public.ranked_ai_games(user_id, deck_bracket, result, settlement, settled_at) values (u, 3, 'win', 'counted', now()) returning id into g;
  r := public.mm_ranked_apply(u, 'win', 3, 'ai', null, g, false);
  if r->>'pointsAfter' <> '55' then raise exception 'unknown turns: %', r; end if;
  -- Ten slower games later the fast wins are forgotten.
  for i in 1..10 loop
    insert into public.ranked_ai_games(user_id, deck_bracket, result, settlement, settled_at, turns)
    values (u, 3, 'win', 'counted', now() + make_interval(secs => i), 15);
  end loop;
  insert into public.ranked_ai_games(user_id, deck_bracket, result, settlement, settled_at, turns)
  values (u, 3, 'win', 'counted', now() + interval '1 minute', 7) returning id into g;
  r := public.mm_ranked_apply(u, 'win', 3, 'ai', null, g, false);
  if r->>'pointsAfter' <> '56' or r ? 'fast' then raise exception 'forgotten: %', r; end if;
  -- Placements pay as always.
  update public.ranked_standings set placement_left = 2 where user_id = u;
  for i in 1..4 loop
    insert into public.ranked_ai_games(user_id, deck_bracket, result, settlement, settled_at, turns)
    values (u, 3, 'win', 'counted', now() + interval '2 minutes' + make_interval(secs => i), 7) returning id into g;
  end loop;
  r := public.mm_ranked_apply(u, 'win', 3, 'ai', null, g, false);
  if r->>'pointsAfter' <> '64' then raise exception 'placements: %', r; end if;
end $t$;
