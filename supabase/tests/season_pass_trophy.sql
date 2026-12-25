-- The season pass's trophy (20261203120000_season_pass_trophy.sql): 100 XP in the season's window, 2 a win and 1 otherwise,
-- doubled Friday noon to Monday noon UTC while the switch is on.
insert into auth.users(id,aud,role,email) values
 ('d9900000-0000-0000-0000-000000000001','authenticated','authenticated','pass@example.invalid'),
 ('d9900000-0000-0000-0000-000000000002','authenticated','authenticated','weekend@example.invalid'),
 ('d9900000-0000-0000-0000-000000000003','authenticated','authenticated','switch@example.invalid');
insert into public.profiles(id, display_name, username) values
 ('d9900000-0000-0000-0000-000000000001', 'Pass', 'Pass'),
 ('d9900000-0000-0000-0000-000000000002', 'Weekend', 'Weekend'),
 ('d9900000-0000-0000-0000-000000000003', 'Switch', 'Switch');

create function public.test_pass_game(p_uid uuid, p_at timestamptz, p_result text) returns void language sql as $f$
  insert into public.player_games (user_id, client_id, played_at, mode, result) values (p_uid, gen_random_uuid(), p_at, 'quick', p_result) $f$;
create function public.test_pass_has(p_uid uuid) returns boolean language sql as $f$
  select exists (select 1 from public.player_awards where user_id = p_uid and award_id = 'pass-2026-11') $f$;

-- The row is on the shelf, and the check knows its kind.
do $t$ begin
  if not exists (select 1 from public.awards where id = 'pass-2026-11' and shelf and rule ->> 'kind' = 'pass_xp') then raise exception 'pass trophy row'; end if;
  if position('pass_xp' in pg_get_functiondef('public.mm_awards_check(uuid, text, timestamptz)'::regprocedure)) = 0 then raise exception 'check not patched'; end if;
end $t$;

-- Weekday XP: 49 wins are 98, a loss 99, another 100. Games before the season don't count.
do $t$ declare u uuid := 'd9900000-0000-0000-0000-000000000001'; i int; begin
  for i in 1..30 loop perform public.test_pass_game(u, '2026-10-28 12:00+00', 'win'); end loop;
  for i in 1..49 loop perform public.test_pass_game(u, '2026-12-02 12:00+00', 'win'); end loop;
  perform public.test_pass_game(u, '2026-12-02 13:00+00', 'loss');
  if public.mm_award_pass_xp(u, (select rule from public.awards where id = 'pass-2026-11')) <> 99 then raise exception 'xp: %', public.mm_award_pass_xp(u, (select rule from public.awards where id = 'pass-2026-11')); end if;
  if public.test_pass_has(u) then raise exception 'trophy at 99 XP'; end if;
  perform public.test_pass_game(u, '2026-12-02 14:00+00', 'draw');
  if not public.test_pass_has(u) then raise exception 'trophy not given at 100 XP'; end if;
end $t$;

-- The weekend runs Friday noon to Monday noon UTC: Friday 13:00, Saturday and Monday 11:00 count twice; Friday 11:00 and
-- Monday 13:00 don't.
do $t$ declare u uuid := 'd9900000-0000-0000-0000-000000000002'; r jsonb := (select rule from public.awards where id = 'pass-2026-11'); begin
  perform public.test_pass_game(u, '2026-12-04 11:00+00', 'win');
  perform public.test_pass_game(u, '2026-12-04 13:00+00', 'win');
  perform public.test_pass_game(u, '2026-12-05 09:00+00', 'loss');
  perform public.test_pass_game(u, '2026-12-07 11:00+00', 'win');
  perform public.test_pass_game(u, '2026-12-07 13:00+00', 'win');
  if public.mm_award_pass_xp(u, r) <> 2 + 4 + 2 + 4 + 2 then raise exception 'weekend xp: %', public.mm_award_pass_xp(u, r); end if;
end $t$;

-- With the switch off, a weekend counts once.
update public.app_settings set value = value || '{"doubleWeekends": false}'::jsonb where key = 'switches';
do $t$ declare u uuid := 'd9900000-0000-0000-0000-000000000003'; i int; begin
  for i in 1..25 loop perform public.test_pass_game(u, '2026-12-05 12:00+00', 'win'); end loop;
  if public.test_pass_has(u) then raise exception 'doubled with the switch off'; end if;
  if public.mm_award_pass_xp(u, (select rule from public.awards where id = 'pass-2026-11')) <> 50 then raise exception 'switch off xp'; end if;
end $t$;
update public.app_settings set value = value - 'doubleWeekends' where key = 'switches';

-- Out of reach of the apps' roles.
do $t$ begin
  if has_function_privilege('authenticated', 'public.mm_award_pass_xp(uuid, jsonb)', 'execute') then raise exception 'pass xp callable'; end if;
end $t$;
