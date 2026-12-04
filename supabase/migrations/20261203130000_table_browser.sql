-- The table browser and the lobby's head count (Caleb, 2026-12-03: "online tables, table browser, presence"; then "finding
-- tables and hosting a table and looking at the hosted tables and joining"). A host who makes a relay table or a draft
-- room public lists it here, with who has sat down; everyone with a name sees the listed tables with open seats, and
-- how many players were online in the last two minutes (the heartbeat runs every 45 s). Hosts re-list every 30 s, and a
-- listing older than 90 s is no longer shown, so a closed browser or a phone gone to sleep drops out by itself. House
-- rules are the six the draft can leave out of its packs (apps/web/src/core/draft/packDraft.ts HOUSE_RULES); at a game
-- table they are what the players agree to leave out.
--
-- The server's event card also comes from here: mm_app_config returns app_settings 'event' as `event` when it is
-- `{"id", "title", "ends"}` (plus optional "kicker", "starts", "play"), with "ends" in the future.

create table public.open_tables (
  host_id uuid primary key references public.profiles(id) on delete cascade,
  code text not null check (code ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$'),
  kind text not null check (kind in ('game', 'draft')),
  seats integer not null check (seats between 2 and 4),
  open_seats integer not null check (open_seats between 0 and 3),
  bracket integer check (bracket between 1 and 5),
  rules text[] not null default '{}',
  -- The other players seated so far, by name as the host saw them; the lobby shows only names that are real usernames.
  players text[] not null default '{}',
  -- When this code was first listed (kept while the host re-lists it), for how long the table has waited.
  listed_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.open_tables enable row level security;
revoke all on public.open_tables from public, anon, authenticated;

-- Lists (or re-lists) the caller's public table. One per player: a new code replaces the old listing.
create or replace function public.mm_table_publish(p_code text, p_kind text, p_seats integer, p_open_seats integer,
                                                   p_bracket integer default null, p_rules text[] default '{}',
                                                   p_players text[] default '{}') returns void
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
  if coalesce(cardinality(p_rules), 0) > 6 or exists (select 1 from unnest(coalesce(p_rules, '{}')) r
       where r is null or r not in ('landDestruction', 'stax', 'extraTurns', 'combos', 'theft', 'chaos')) then
    raise exception 'invalid_rules' using errcode = '22023';
  end if;
  if coalesce(cardinality(p_players), 0) > 3 or exists (select 1 from unnest(coalesce(p_players, '{}')) n
       where n is null or length(n) not between 1 and 40) then
    raise exception 'invalid_players' using errcode = '22023';
  end if;
  insert into public.open_tables as t (host_id, code, kind, seats, open_seats, bracket, rules, players, listed_at, updated_at)
  values (v_uid, p_code, p_kind, p_seats, p_open_seats, p_bracket,
          (select coalesce(array_agg(distinct r order by r), '{}') from unnest(coalesce(p_rules, '{}')) r), coalesce(p_players, '{}'), now(), now())
  on conflict (host_id) do update set code = excluded.code, kind = excluded.kind, seats = excluded.seats,
    open_seats = excluded.open_seats, bracket = excluded.bracket, rules = excluded.rules, players = excluded.players,
    listed_at = case when t.code = excluded.code then t.listed_at else now() end, updated_at = now();
end $$;

-- Takes the caller's table off the list (it started, filled or closed).
create or replace function public.mm_table_unpublish() returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := public.mm_require_user();
begin
  delete from public.open_tables where host_id = v_uid;
end $$;

-- What the lobby shows: players online now, and the public tables with a seat open (your own left out), newest first,
-- each with its seated players (real usernames only) and how many seconds it has waited.
create or replace function public.mm_lobby() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := public.mm_require_user();
begin
  return jsonb_build_object(
    'online', (select count(*) from public.presence where last_seen_at > now() - interval '2 minutes'),
    'tables', coalesce((
      select jsonb_agg(jsonb_build_object('code', t.code, 'kind', t.kind, 'seats', t.seats, 'openSeats', t.open_seats,
               'bracket', t.bracket, 'rules', to_jsonb(t.rules), 'host', p.username,
               'players', coalesce((select jsonb_agg(n.name order by n.i) from unnest(t.players) with ordinality n(name, i)
                                     where exists (select 1 from public.profiles q where q.username = n.name)), '[]'::jsonb),
               'since', greatest(0, floor(extract(epoch from now() - t.listed_at)))::integer) order by t.updated_at desc)
        from (select * from public.open_tables
               where updated_at > now() - interval '90 seconds' and open_seats > 0 and host_id <> v_uid
               order by updated_at desc limit 40) t
        join public.profiles p on p.id = t.host_id
       where p.username is not null), '[]'::jsonb));
end $$;

revoke all on function public.mm_table_publish(text, text, integer, integer, integer, text[], text[]) from public, anon;
revoke all on function public.mm_table_unpublish() from public, anon;
revoke all on function public.mm_lobby() from public, anon;
grant execute on function public.mm_table_publish(text, text, integer, integer, integer, text[], text[]) to authenticated;
grant execute on function public.mm_table_unpublish() to authenticated;
grant execute on function public.mm_lobby() to authenticated;

-- The event card: app_settings 'event', checked here so the apps get a clean object or nothing.
alter table public.app_settings drop constraint if exists app_settings_key_check;
alter table public.app_settings add constraint app_settings_key_check check (key in ('notice', 'name_fixes', 'switches', 'ai_decks', 'event'));
create or replace function public.mm_app_event() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v jsonb := (select value from public.app_settings where key = 'event');
begin
  if jsonb_typeof(v) <> 'object' or coalesce(v ->> 'id', '') = '' or coalesce(v ->> 'title', '') = ''
     or jsonb_typeof(v -> 'ends') <> 'string' then return null; end if;
  begin
    if (v ->> 'ends')::timestamptz <= now() then return null; end if;
    if jsonb_typeof(v -> 'starts') = 'string' then perform (v ->> 'starts')::timestamptz; end if;
  exception when others then return null;
  end;
  return jsonb_strip_nulls(jsonb_build_object('id', left(v ->> 'id', 80), 'title', left(v ->> 'title', 80),
    'kicker', left(v ->> 'kicker', 40), 'starts', v ->> 'starts', 'ends', v ->> 'ends',
    'play', case when v ->> 'play' in ('quick', 'ranked', 'draft', 'custom') then v ->> 'play' end));
end $$;
revoke all on function public.mm_app_event() from public, anon, authenticated;

-- mm_app_config returns it, patched in place so the function's later changes stay.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_app_config(text, integer)'::regprocedure);
  v_old text := 'return jsonb_build_object(''notice'', v_notice,';
begin
  if position('mm_app_event' in v_def) > 0 then return; end if;
  if position(v_old in v_def) = 0 then raise exception 'mm_app_config changed'; end if;
  execute replace(v_def, v_old, 'return jsonb_build_object(''event'', public.mm_app_event(), ''notice'', v_notice,');
end $$;
