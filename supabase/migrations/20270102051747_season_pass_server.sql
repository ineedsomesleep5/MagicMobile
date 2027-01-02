-- The season pass counted on the server (Caleb, 2027-01-01: "pass progress can be server side"). The app's looks are won on the pass
-- now, so a player who signs in on a new phone must find them again, and XP can be given by hand. XP is counted from the saved games
-- as mm_award_pass_xp already counts them for the trophy; pass_grants adds to it. docs/SERVER_CONTROLS.md "Season pass".

-- XP given by hand, per season.
create table public.pass_grants (
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- RankLadder.season: the quarter's first month, November 2026 on.
  season text not null check (season ~ '^20[0-9]{2}-(02|05|08|11)$'),
  points integer not null check (points between 1 and 1000),
  note text check (char_length(note) <= 80),
  granted_at timestamptz not null default now(),
  primary key (user_id, season)
);
alter table public.pass_grants enable row level security;
revoke all on public.pass_grants from public, anon, authenticated;

-- A player's pass XP in [from, to): their saved games, and what was given for a season that starts in it.
create or replace function public.mm_award_pass_xp(p_user uuid, p_rule jsonb) returns integer
language sql stable security definer set search_path = '' as $$
  with doubled as (
    select coalesce((select (s.value ->> 'doubleWeekends')::boolean from public.app_settings s where s.key = 'switches'), true) as on
  ), played as (
    select coalesce(sum(
             (case when g.result = 'win' then 2 else 1 end)
           * (case when d.on and (
                     extract(isodow from g.played_at at time zone 'UTC') in (6, 7)
                  or (extract(isodow from g.played_at at time zone 'UTC') = 5 and extract(hour from g.played_at at time zone 'UTC') >= 12)
                  or (extract(isodow from g.played_at at time zone 'UTC') = 1 and extract(hour from g.played_at at time zone 'UTC') < 12))
                   then 2 else 1 end)), 0)::integer as points
      from public.player_games g, doubled d
     where g.user_id = p_user
       and g.played_at >= (p_rule ->> 'from')::timestamptz
       and g.played_at < (p_rule ->> 'to')::timestamptz
  ), given as (
    select coalesce(sum(p.points), 0)::integer as points
      from public.pass_grants p
     where p.user_id = p_user
       and (p.season || '-01T00:00:00Z')::timestamptz >= (p_rule ->> 'from')::timestamptz
       and (p.season || '-01T00:00:00Z')::timestamptz < (p_rule ->> 'to')::timestamptz
  )
  select played.points + given.points from played, given
$$;
revoke all on function public.mm_award_pass_xp(uuid, jsonb) from public, anon, authenticated;

-- The signed-in player's XP of each season they earned any in, the last twelve at most: [{"season": "2026-11", "points": 54}].
create function public.mm_my_pass() returns jsonb
language sql stable security definer set search_path = '' as $$
  with me as (select public.mm_require_profile() as id), quarters as (
    select start at time zone 'UTC' as opens, (start + interval '3 months') at time zone 'UTC' as closes, to_char(start, 'YYYY-MM') as season
      from generate_series(timestamp '2026-11-01', now() at time zone 'UTC', interval '3 months') as start
     order by start desc limit 12
  ), counted as (
    select q.season, public.mm_award_pass_xp(me.id, jsonb_build_object('from', q.opens, 'to', q.closes)) as points from me, quarters q
  )
  select coalesce(jsonb_agg(jsonb_build_object('season', season, 'points', points) order by season), '[]'::jsonb) from counted where points > 0
$$;
revoke all on function public.mm_my_pass() from public, anon;
grant execute on function public.mm_my_pass() to authenticated;

-- Gives XP by hand, by username: select public.mm_pass_grant('name', 100, 'why'). A second gift for the same season replaces the first.
-- This season unless one is named. The season's trophy follows at once when the XP reaches it.
create function public.mm_pass_grant(p_username text, p_points integer, p_note text default null, p_season text default null) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid;
  v_start timestamp := timestamp '2026-11-01'
    + interval '3 months' * floor(((extract(year from now() at time zone 'UTC') - 2026) * 12 + extract(month from now() at time zone 'UTC') - 11) / 3)::integer;
  v_season text := coalesce(p_season, to_char(v_start, 'YYYY-MM'));
  v_from timestamp := to_date(v_season || '-01', 'YYYY-MM-DD');
begin
  select id into v_user from public.profiles where lower(username) = lower(p_username);
  if v_user is null then raise exception 'no player named %', p_username; end if;
  insert into public.pass_grants (user_id, season, points, note) values (v_user, v_season, p_points, left(p_note, 80))
    on conflict (user_id, season) do update set points = excluded.points, note = excluded.note, granted_at = now();
  perform public.mm_awards_check(v_user);
  return public.mm_award_pass_xp(v_user, jsonb_build_object('from', v_from at time zone 'UTC', 'to', (v_from + interval '3 months') at time zone 'UTC'));
end $$;
revoke all on function public.mm_pass_grant(text, integer, text, text) from public, anon, authenticated;
