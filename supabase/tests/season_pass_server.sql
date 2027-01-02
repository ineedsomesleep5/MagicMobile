-- The pass counted on the server (20270102051747_season_pass_server.sql): each season's XP for the signed-in player, XP given by
-- hand on top of it, and the trophy that follows.
insert into auth.users(id,aud,role,email) values
 ('da900000-0000-0000-0000-000000000001','authenticated','authenticated','server-pass@example.invalid'),
 ('da900000-0000-0000-0000-000000000002','authenticated','authenticated','other-pass@example.invalid'),
 ('da900000-0000-0000-0000-000000000003','authenticated','authenticated','no-name@example.invalid');
insert into public.profiles(id, display_name, username) values
 ('da900000-0000-0000-0000-000000000001', 'Server', 'ServerPass'),
 ('da900000-0000-0000-0000-000000000002', 'Other', 'OtherPass');
insert into public.player_games (user_id, client_id, played_at, mode, result) values
 ('da900000-0000-0000-0000-000000000001', gen_random_uuid(), '2026-10-30 12:00+00', 'quick', 'win'),
 ('da900000-0000-0000-0000-000000000001', gen_random_uuid(), '2026-11-03 12:00+00', 'quick', 'win'),
 ('da900000-0000-0000-0000-000000000001', gen_random_uuid(), '2026-12-02 12:00+00', 'quick', 'loss');

-- Games before the pass began don't count, and seasons without XP aren't listed.
do $t$ declare answer jsonb; begin
  perform set_config('request.jwt.claim.sub', 'da900000-0000-0000-0000-000000000001', true);
  perform set_config('request.jwt.claims', '{"sub": "da900000-0000-0000-0000-000000000001", "role": "authenticated"}', true);
  answer := public.mm_my_pass();
  if answer <> '[{"season": "2026-11", "points": 3}]'::jsonb then raise exception 'my pass: %', answer; end if;
  perform set_config('request.jwt.claim.sub', 'da900000-0000-0000-0000-000000000002', true);
  perform set_config('request.jwt.claims', '{"sub": "da900000-0000-0000-0000-000000000002", "role": "authenticated"}', true);
  if public.mm_my_pass() <> '[]'::jsonb then raise exception 'another player''s pass: %', public.mm_my_pass(); end if;
end $t$;

-- Given XP adds to the games; a second gift replaces the first, and the trophy follows at 100.
do $t$ declare u uuid := 'da900000-0000-0000-0000-000000000001'; begin
  if public.mm_pass_grant('serverpass', 40, 'a test', '2026-11') <> 43 then raise exception 'gift of 40'; end if;
  if exists (select 1 from public.player_awards where user_id = u and award_id = 'pass-2026-11') then raise exception 'trophy at 43 XP'; end if;
  if public.mm_pass_grant('ServerPass', 100, 'a test', '2026-11') <> 103 then raise exception 'gift of 100'; end if;
  if not exists (select 1 from public.player_awards where user_id = u and award_id = 'pass-2026-11') then raise exception 'no trophy at 103 XP'; end if;
  if (select count(*) from public.pass_grants where user_id = u) <> 1 then raise exception 'two gifts for one season'; end if;
  if exists (select 1 from public.player_awards where user_id = 'da900000-0000-0000-0000-000000000002') then raise exception 'the other player got something'; end if;
end $t$;

-- Without a season it is this one.
do $t$ begin
  perform public.mm_pass_grant('OtherPass', 5);
  if (select season from public.pass_grants where user_id = 'da900000-0000-0000-0000-000000000002')
     <> to_char(date_trunc('month', now() at time zone 'UTC') - interval '1 month' * ((extract(month from now() at time zone 'UTC')::integer + 1) % 3), 'YYYY-MM') then
    raise exception 'default season: %', (select season from public.pass_grants where user_id = 'da900000-0000-0000-0000-000000000002'); end if;
end $t$;

-- Players read only their own pass, and only the server gives.
do $t$ begin
  if not has_function_privilege('authenticated', 'public.mm_my_pass()', 'execute') then raise exception 'my pass not callable'; end if;
  if has_function_privilege('anon', 'public.mm_my_pass()', 'execute') then raise exception 'my pass open to anon'; end if;
  if has_function_privilege('authenticated', 'public.mm_pass_grant(text, integer, text, text)', 'execute') then raise exception 'players can give'; end if;
  if has_table_privilege('authenticated', 'public.pass_grants', 'select') or has_table_privilege('anon', 'public.pass_grants', 'select') then raise exception 'gifts readable'; end if;
end $t$;
