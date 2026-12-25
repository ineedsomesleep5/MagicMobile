-- The season pass's trophy (Caleb, 2026-12-03: "longer track + trophy"): reaching 100 XP in a season puts that season's
-- trophy on the profile shelf. XP as the apps count it (apps/web/src/core/seasonPass.ts, iOS SeasonPass.swift): 2 for a win,
-- 1 for a loss or draw, twice that on a weekend while the `doubleWeekends` switch is on (on unless set false). The server
-- can't know a player's time zone, so its weekend runs Friday 12:00 to Monday 12:00 UTC, which holds Saturday and Sunday
-- everywhere: the trophy can come a little before the app shows 100 XP, never after. Each season gets its own row with
-- `{"kind": "pass_xp", "count": 100, "from": ..., "to": ...}` (docs/SERVER_CONTROLS.md "Trophies").

-- A player's pass XP from their saved games in [from, to).
create or replace function public.mm_award_pass_xp(p_user uuid, p_rule jsonb) returns integer
language sql stable security definer set search_path = '' as $$
  with doubled as (
    select coalesce((select (s.value ->> 'doubleWeekends')::boolean from public.app_settings s where s.key = 'switches'), true) as on
  )
  select coalesce(sum(
           (case when g.result = 'win' then 2 else 1 end)
         * (case when d.on and (
                   extract(isodow from g.played_at at time zone 'UTC') in (6, 7)
                or (extract(isodow from g.played_at at time zone 'UTC') = 5 and extract(hour from g.played_at at time zone 'UTC') >= 12)
                or (extract(isodow from g.played_at at time zone 'UTC') = 1 and extract(hour from g.played_at at time zone 'UTC') < 12))
                 then 2 else 1 end)), 0)::integer
    from public.player_games g, doubled d
   where g.user_id = p_user
     and g.played_at >= (p_rule ->> 'from')::timestamptz
     and g.played_at < (p_rule ->> 'to')::timestamptz
$$;
revoke all on function public.mm_award_pass_xp(uuid, jsonb) from public, anon, authenticated;

-- mm_awards_check learns the new kind. Patched in place, as 20261101180000_trophies.sql patched mm_my_awards, so any
-- later change to the function stays.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_awards_check(uuid, text, timestamptz)'::regprocedure);
  v_old text := 'when ''placement_wins'' then';
begin
  if position('''pass_xp''' in v_def) > 0 then return; end if;
  if position(v_old in v_def) = 0 then raise exception 'mm_awards_check changed'; end if;
  execute replace(v_def, v_old,
    'when ''pass_xp'' then public.mm_award_pass_xp(p_user, a.rule) >= (a.rule ->> ''count'')::integer' || chr(10) || '      ' || v_old);
end $$;

-- This season's trophy: Hearthfire, November 2026 through January 2027 (RankLadder.season "2026-11").
insert into public.awards (id, name, description, image_url, tint, rarity, rule, shelf, shelf_order)
values ('pass-2026-11', 'Hearthfire Pass', 'Reach 100 XP on the Hearthfire 2026–27 season pass.',
        'https://raw.githubusercontent.com/ineedsomesleep5/MagicMobile/main/design/awards/pass-2026-11.png', '#E8B955', 3,
        '{"kind": "pass_xp", "count": 100, "from": "2026-11-01T00:00:00Z", "to": "2027-02-01T00:00:00Z"}', true, 5)
on conflict (id) do nothing;
select public.mm_awards_backfill('pass-2026-11');
