-- Host tags and a bracket range on the table browser (Caleb, 2026-12-30: "tags like casual, bracket 3 only, and like
-- whoever the host sets, and then people can join those tables"). The tags are a fixed list (TableBrowser.swift TableTag,
-- tableBrowser.ts TABLE_TAGS), so tables filter and there is no text to moderate. The range is which deck brackets the
-- table takes; the joiner's app checks the deck against it.
--
-- `commander` is the host's commander, a card name the lobby looks up for the table's art and never prints.
--
-- Builds from before this publish without the new arguments (their defaults) and don't read the new keys of mm_lobby.

alter table public.open_tables
  add column if not exists tags text[] not null default '{}',
  add column if not exists bracket_min integer check (bracket_min between 1 and 5),
  add column if not exists bracket_max integer check (bracket_max between 1 and 5),
  add column if not exists commander text check (char_length(commander) between 1 and 141);
alter table public.open_tables drop constraint if exists open_tables_brackets_check;
alter table public.open_tables add constraint open_tables_brackets_check
  check ((bracket_min is null) = (bracket_max is null) and (bracket_min is null or bracket_min <= bracket_max));

-- One function, not an overload: PostgREST could not choose between two for an older build's call.
drop function if exists public.mm_table_publish(text, text, integer, integer, integer, text[], text[]);
create or replace function public.mm_table_publish(p_code text, p_kind text, p_seats integer, p_open_seats integer,
                                                   p_bracket integer default null, p_rules text[] default '{}',
                                                   p_players text[] default '{}', p_tags text[] default '{}',
                                                   p_bracket_min integer default null, p_bracket_max integer default null,
                                                   p_commander text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := public.mm_require_user();
begin
  if not exists (select 1 from public.profiles where id = v_uid and username is not null) then return; end if;
  if p_code is null or p_code !~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$' then raise exception 'invalid_code' using errcode = '22023'; end if;
  if p_kind is null or p_kind not in ('game', 'draft') then raise exception 'invalid_kind' using errcode = '22023'; end if;
  if p_seats is null or p_seats not between 2 and 4 or p_open_seats is null or p_open_seats < 0 or p_open_seats > p_seats - 1 then
    raise exception 'invalid_seats' using errcode = '22023';
  end if;
  if p_bracket is not null and p_bracket not between 1 and 5 then raise exception 'invalid_bracket' using errcode = '22023'; end if;
  if (p_bracket_min is null) <> (p_bracket_max is null)
     or (p_bracket_min is not null and (p_bracket_min < 1 or p_bracket_max > 5 or p_bracket_min > p_bracket_max)) then
    raise exception 'invalid_bracket' using errcode = '22023';
  end if;
  if coalesce(cardinality(p_rules), 0) > 6 or exists (select 1 from unnest(coalesce(p_rules, '{}')) r
       where r is null or r not in ('landDestruction', 'stax', 'extraTurns', 'combos', 'theft', 'chaos')) then
    raise exception 'invalid_rules' using errcode = '22023';
  end if;
  if coalesce(cardinality(p_tags), 0) > 7 or exists (select 1 from unnest(coalesce(p_tags, '{}')) t
       where t is null or t not in ('casual', 'highPower', 'cedh', 'precons', 'newPlayers', 'noRush', 'voice')) then
    raise exception 'invalid_tags' using errcode = '22023';
  end if;
  if p_commander is not null and (char_length(p_commander) not between 1 and 141 or p_commander ~ '[[:cntrl:]]') then
    raise exception 'invalid_commander' using errcode = '22023';
  end if;
  if coalesce(cardinality(p_players), 0) > 3 or exists (select 1 from unnest(coalesce(p_players, '{}')) n
       where n is null or length(n) not between 1 and 40) then
    raise exception 'invalid_players' using errcode = '22023';
  end if;
  insert into public.open_tables as t (host_id, code, kind, seats, open_seats, bracket, rules, players, tags, bracket_min, bracket_max,
                                       commander, listed_at, updated_at)
  values (v_uid, p_code, p_kind, p_seats, p_open_seats, p_bracket,
          (select coalesce(array_agg(distinct r order by r), '{}') from unnest(coalesce(p_rules, '{}')) r), coalesce(p_players, '{}'),
          (select coalesce(array_agg(distinct g order by g), '{}') from unnest(coalesce(p_tags, '{}')) g), p_bracket_min, p_bracket_max,
          p_commander, now(), now())
  on conflict (host_id) do update set code = excluded.code, kind = excluded.kind, seats = excluded.seats,
    open_seats = excluded.open_seats, bracket = excluded.bracket, rules = excluded.rules, players = excluded.players,
    tags = excluded.tags, bracket_min = excluded.bracket_min, bracket_max = excluded.bracket_max, commander = excluded.commander,
    listed_at = case when t.code = excluded.code then t.listed_at else now() end, updated_at = now();
end $$;

create or replace function public.mm_lobby() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := public.mm_require_user();
begin
  return jsonb_build_object(
    'online', (select count(*) from public.presence where last_seen_at > now() - interval '2 minutes'),
    'tables', coalesce((
      select jsonb_agg(jsonb_build_object('code', t.code, 'kind', t.kind, 'seats', t.seats, 'openSeats', t.open_seats,
               'bracket', t.bracket, 'rules', to_jsonb(t.rules), 'host', p.username,
               'tags', to_jsonb(t.tags), 'bracketMin', t.bracket_min, 'bracketMax', t.bracket_max, 'commander', t.commander,
               'players', coalesce((select jsonb_agg(n.name order by n.i) from unnest(t.players) with ordinality n(name, i)
                                     where exists (select 1 from public.profiles q where q.username = n.name)), '[]'::jsonb),
               'since', greatest(0, floor(extract(epoch from now() - t.listed_at)))::integer) order by t.updated_at desc)
        from (select * from public.open_tables
               where updated_at > now() - interval '90 seconds' and open_seats > 0 and host_id <> v_uid
               order by updated_at desc limit 40) t
        join public.profiles p on p.id = t.host_id
       where p.username is not null), '[]'::jsonb));
end $$;

revoke all on function public.mm_table_publish(text, text, integer, integer, integer, text[], text[], text[], integer, integer, text) from public, anon;
revoke all on function public.mm_lobby() from public, anon;
grant execute on function public.mm_table_publish(text, text, integer, integer, integer, text[], text[], text[], integer, integer, text) to authenticated;
grant execute on function public.mm_lobby() to authenticated;
