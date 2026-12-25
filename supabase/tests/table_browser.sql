-- The table browser and the event card (20261203130000_table_browser.sql), every call as an authenticated player. One
-- transaction, so now() stands still and the stale-listing check is exact.
begin;
insert into auth.users(id,aud,role,email) values
 ('d9910000-0000-0000-0000-000000000001','authenticated','authenticated','host@example.invalid'),
 ('d9910000-0000-0000-0000-000000000002','authenticated','authenticated','browse@example.invalid'),
 ('d9910000-0000-0000-0000-000000000003','authenticated','authenticated','noname@example.invalid');
insert into public.profiles(id, display_name, username) values
 ('d9910000-0000-0000-0000-000000000001', 'Host', 'TableHost'),
 ('d9910000-0000-0000-0000-000000000002', 'Browse', 'Browser');
insert into public.profiles(id, display_name) values ('d9910000-0000-0000-0000-000000000003', 'Nameless');
insert into public.presence(user_id, last_seen_at) values
 ('d9910000-0000-0000-0000-000000000001', now()), ('d9910000-0000-0000-0000-000000000002', now() - interval '5 minutes');

-- Players seen in the last two minutes (earlier tests' players too); the browser, seen five minutes ago, isn't one.
select set_config('test.online', (select count(*) from public.presence where last_seen_at > now() - interval '2 minutes')::text, true);

set local role authenticated;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000001', true);
do $t$ begin
  perform public.mm_table_publish('ABC234', 'game', 4, 2, 3, array['stax', 'combos', 'stax'], array['Browser', 'Not A Player']);
  -- Bad input is refused.
  begin perform public.mm_table_publish('abc234', 'game', 2, 1); raise exception 'lowercase code';
  exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish('ABC234', 'game', 2, 2); raise exception 'every seat open';
  exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish('ABC234', 'draft', 2, 1, null, array['proxies']); raise exception 'unknown rule';
  exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish('ABC234', 'game', 4, 1, null, '{}', array['A', 'B', 'C', 'D']); raise exception 'too many players';
  exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish('ABC234', 'game', 4, 1, null, '{}', array['']); raise exception 'empty player';
  exception when sqlstate '22023' then null; end;
  -- Your own table isn't in your list.
  if jsonb_array_length(public.mm_lobby() -> 'tables') <> 0 then raise exception 'own table listed'; end if;
end $t$;

select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000002', true);
do $t$ declare r jsonb := public.mm_lobby(); t jsonb := r -> 'tables' -> 0; begin
  if (r ->> 'online')::int <> current_setting('test.online')::int or current_setting('test.online')::int < 1 then raise exception 'online: %', r; end if;
  if jsonb_array_length(r -> 'tables') <> 1 or t ->> 'code' <> 'ABC234' or t ->> 'host' <> 'TableHost' or (t ->> 'openSeats')::int <> 2
     or (t ->> 'bracket')::int <> 3 or t -> 'rules' <> '["combos", "stax"]'::jsonb or t ? 'hostId' then raise exception 'table: %', t; end if;
  -- Only real usernames are shown as seated; the table has only just opened.
  if t -> 'players' <> '["Browser"]'::jsonb or (t ->> 'since')::int <> 0 then raise exception 'players or since: %', t; end if;
  begin perform 1 from public.open_tables; raise exception 'table readable';
  exception when insufficient_privilege then null; end;
end $t$;

-- Re-listing the same code keeps how long it has waited; a new code starts again.
reset role;
update public.open_tables set listed_at = now() - interval '3 minutes';
set local role authenticated;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000001', true);
do $t$ begin perform public.mm_table_publish('ABC234', 'game', 4, 1); end $t$;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000002', true);
do $t$ declare t jsonb := public.mm_lobby() -> 'tables' -> 0; begin
  if (t ->> 'since')::int <> 180 or t -> 'players' <> '[]'::jsonb then raise exception 'kept since: %', t; end if;
end $t$;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000001', true);
do $t$ begin perform public.mm_table_publish('ABD234', 'game', 4, 1); end $t$;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000002', true);
do $t$ declare t jsonb := public.mm_lobby() -> 'tables' -> 0; begin
  if t ->> 'code' <> 'ABD234' or (t ->> 'since')::int <> 0 then raise exception 'new code since: %', t; end if;
end $t$;

-- A player without a name lists nothing.
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000003', true);
do $t$ begin perform public.mm_table_publish('XYZ789', 'draft', 2, 1); end $t$;

-- Full, stale and unlisted tables drop out.
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000001', true);
do $t$ begin perform public.mm_table_publish('ABD234', 'game', 4, 0); end $t$;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000002', true);
do $t$ begin if jsonb_array_length(public.mm_lobby() -> 'tables') <> 0 then raise exception 'full table listed'; end if; end $t$;
reset role;
update public.open_tables set open_seats = 1, updated_at = now() - interval '2 minutes';
set local role authenticated;
do $t$ begin if jsonb_array_length(public.mm_lobby() -> 'tables') <> 0 then raise exception 'stale table listed'; end if; end $t$;
select set_config('request.jwt.claim.sub', 'd9910000-0000-0000-0000-000000000001', true);
do $t$ begin perform public.mm_table_unpublish(); end $t$;
reset role;
do $t$ begin if exists (select 1 from public.open_tables) then raise exception 'unpublish'; end if; end $t$;

-- Anyone signed out can't call any of it.
do $t$ begin
  if has_function_privilege('anon', 'public.mm_lobby()', 'execute') then raise exception 'anon lobby'; end if;
  if has_function_privilege('authenticated', 'public.mm_app_event()', 'execute') then raise exception 'event helper callable'; end if;
end $t$;

-- The event card: shown while it runs, gone once it ends or when malformed.
update public.app_settings set value = jsonb_build_object('id', 'draft-weekend', 'title', 'Draft Weekend', 'kicker', 'Event',
  'starts', to_char(now() + interval '1 day', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'ends', to_char(now() + interval '3 days', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
  'play', 'draft') where key = 'event';
insert into public.app_settings(key, value) select 'event', jsonb_build_object('id', 'draft-weekend', 'title', 'Draft Weekend', 'kicker', 'Event',
  'ends', to_char(now() + interval '3 days', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'play', 'draft')
  where not exists (select 1 from public.app_settings where key = 'event');
do $t$ declare e jsonb := public.mm_app_config('ios', 90) -> 'event'; begin
  if e ->> 'id' <> 'draft-weekend' or e ->> 'play' <> 'draft' or e ->> 'title' <> 'Draft Weekend' then raise exception 'event: %', e; end if;
end $t$;
update public.app_settings set value = value || '{"ends": "2020-01-01T00:00:00Z"}' where key = 'event';
do $t$ begin if public.mm_app_config('ios', 90) -> 'event' <> 'null'::jsonb then raise exception 'ended event shown'; end if; end $t$;
update public.app_settings set value = '{"id": "x", "title": "Bad", "ends": "soon"}' where key = 'event';
do $t$ begin if public.mm_app_config('ios', 90) -> 'event' <> 'null'::jsonb then raise exception 'malformed event shown'; end if; end $t$;
delete from public.app_settings where key = 'event';
commit;
