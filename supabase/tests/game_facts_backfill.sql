-- scripts/ranked/game_data.py backfill, run between the two halves by verify-ranked.mjs. First half: what is there already.
insert into auth.users(id,aud,role,email) values ('da600000-0000-0000-0000-000000000001','authenticated','authenticated','backfill@example.invalid');
insert into public.profiles(id, display_name, username) values ('da600000-0000-0000-0000-000000000001', 'Backfill', 'Backfill');
insert into public.player_games(user_id, client_id, played_at, mode, result, deck_name, commanders, colors, opponents, turns, duration_seconds)
select 'da600000-0000-0000-0000-000000000001', ('da600000-0000-0000-0000-0000000000c' || n)::uuid, now() - make_interval(hours => 10 - n), v.mode, v.result, 'Mine', array['Krenko, Mob Boss'], array['R'],
       v.foes::jsonb, 12, 600
  from (values (1, 'ranked', 'win', '[{"name": "Grave Danger", "commander": "Gisa and Geralf", "ai": true}]'), (2, 'quick', 'loss', '[{"name": "First Flight", "commander": null, "ai": true}]'),
               (3, 'ranked', 'win', '[{"name": "Somebody", "commander": null, "ai": false}]'), (4, 'casual', 'win', '[{"name": "Grave Danger", "ai": true}, {"name": "First Flight", "ai": true}]'),
               (5, 'casual', 'loss', '[{"name": "A Drafted Deck", "ai": true}]')) v(n, mode, result, foes);
insert into public.ranked_ai_games(id, user_id, deck_bracket, created_at, result, settlement, settled_at, turns, ai_skill, ai_mistakes)
values ('da600000-0000-0000-0000-0000000000a1', 'da600000-0000-0000-0000-000000000001', 3, now() - interval '9 hours 12 minutes', 'win', 'counted', now() - interval '8 hours 59 minutes', 11, 3, 5),
       ('da600000-0000-0000-0000-0000000000a2', 'da600000-0000-0000-0000-000000000001', 3, now() - interval '9 hours 12 minutes', 'win', 'counted', now() - interval '8 hours 55 minutes', 7, 6, 0);
insert into public.ranked_results(user_id, season, source, ai_game, outcome, points_before, points_after)
values ('da600000-0000-0000-0000-000000000001', '2026-11', 'ai', 'da600000-0000-0000-0000-0000000000a1', 'win', 34, 36);
insert into public.ranked_ai_records(game_id, head, engine_build, record) select 'da600000-0000-0000-0000-0000000000a1', '', null, record from public.test_records where name = 'valid';
-- Second half
do $t$ declare f public.game_facts; begin
  if (select count(*) from public.game_facts where user_id = 'da600000-0000-0000-0000-000000000001') <> 3 then raise exception 'rows: %', (select count(*) from public.game_facts where user_id = 'da600000-0000-0000-0000-000000000001'); end if;
  select * into f from public.game_facts where client_id = 'da600000-0000-0000-0000-0000000000c1';
  if (f.source, f.ai_deck, f.turns, f.ai_skill, f.tier, f.checked, f.life, f.foe_life, f.commander, f.bracket) is distinct from
     ('backfill'::text, 'grave-danger'::text, 11::smallint, 3::smallint, 2::smallint, true, 31, 0, 'Krenko, Mob Boss'::text, 3::smallint) then raise exception 'ranked: %', row_to_json(f); end if;
  select * into f from public.game_facts where client_id = 'da600000-0000-0000-0000-0000000000c2';
  if (f.mode, f.ai_deck, f.ticket is null, f.checked, f.seconds) is distinct from ('quick'::text, 'first-flight'::text, true, false, 600) then raise exception 'quick: %', row_to_json(f); end if;
  select * into f from public.game_facts where client_id = 'da600000-0000-0000-0000-0000000000c5';
  if f.ai_deck is not null then raise exception 'a drafted deck got an id'; end if;
end $t$;
delete from public.profiles where id = 'da600000-0000-0000-0000-000000000001';
