-- Host tags, a bracket range and the host's commander on the table browser (20261230180000_table_tags.sql).
begin;
insert into auth.users(id,aud,role,email) values
 ('d9920000-0000-0000-0000-000000000001','authenticated','authenticated','tag-host@example.invalid'),
 ('d9920000-0000-0000-0000-000000000002','authenticated','authenticated','tag-browse@example.invalid');
insert into public.profiles(id, display_name, username) values
 ('d9920000-0000-0000-0000-000000000001', 'Host', 'TagHost'), ('d9920000-0000-0000-0000-000000000002', 'Browse', 'TagBrowser');
set local role authenticated;
select set_config('request.jwt.claim.sub', 'd9920000-0000-0000-0000-000000000001', true);

-- PostgREST calls by name: a build from before tags sends the seven old arguments, a newer one all eleven.
do $t$ begin
  perform public.mm_table_publish(p_code => 'ABC234', p_kind => 'game', p_seats => 4, p_open_seats => 2, p_bracket => 3,
                                  p_rules => array['stax'], p_players => '{}');
end $t$;
select set_config('request.jwt.claim.sub', 'd9920000-0000-0000-0000-000000000002', true);
do $t$ declare t jsonb := public.mm_lobby() -> 'tables' -> 0; begin
  if t ->> 'code' <> 'ABC234' or t -> 'tags' <> '[]'::jsonb or t -> 'bracketMin' <> 'null'::jsonb or t -> 'commander' <> 'null'::jsonb
    then raise exception 'older build: %', t; end if;
end $t$;
select set_config('request.jwt.claim.sub', 'd9920000-0000-0000-0000-000000000001', true);
do $t$ begin
  perform public.mm_table_publish(p_code => 'ABC234', p_kind => 'game', p_seats => 4, p_open_seats => 2, p_bracket => 3,
                                  p_rules => array['stax'], p_players => '{}', p_tags => array['voice', 'casual', 'voice'],
                                  p_bracket_min => 2, p_bracket_max => 3, p_commander => 'Oloro, Ageless Ascetic');
  begin perform public.mm_table_publish(p_code => 'ABC234', p_kind => 'game', p_seats => 4, p_open_seats => 2, p_tags => array['buy gold']);
    raise exception 'free text tag'; exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish(p_code => 'ABC234', p_kind => 'game', p_seats => 4, p_open_seats => 2, p_bracket_min => 3);
    raise exception 'half a range'; exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish(p_code => 'ABC234', p_kind => 'game', p_seats => 4, p_open_seats => 2, p_bracket_min => 4, p_bracket_max => 2);
    raise exception 'backwards range'; exception when sqlstate '22023' then null; end;
  begin perform public.mm_table_publish(p_code => 'ABC234', p_kind => 'game', p_seats => 4, p_open_seats => 2, p_commander => repeat('x', 142));
    raise exception 'long commander'; exception when sqlstate '22023' then null; end;
end $t$;
select set_config('request.jwt.claim.sub', 'd9920000-0000-0000-0000-000000000002', true);
do $t$ declare t jsonb := public.mm_lobby() -> 'tables' -> 0; begin
  if t -> 'tags' <> '["casual", "voice"]'::jsonb or (t ->> 'bracketMin')::int <> 2 or (t ->> 'bracketMax')::int <> 3
     or t ->> 'commander' <> 'Oloro, Ageless Ascetic' then raise exception 'terms: %', t; end if;
end $t$;
reset role;
do $t$ begin
  if (select count(*) from pg_proc where proname = 'mm_table_publish') <> 1 then raise exception 'two mm_table_publish'; end if;
  if has_function_privilege('anon', 'public.mm_lobby()', 'execute') then raise exception 'anon lobby'; end if;
  if exists (select 1 from pg_proc p where proname = 'mm_table_publish' and has_function_privilege('anon', p.oid, 'execute')) then raise exception 'anon publish'; end if;
end $t$;
delete from public.open_tables where host_id = 'd9920000-0000-0000-0000-000000000001';
commit;
