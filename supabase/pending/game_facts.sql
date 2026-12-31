-- What the game keeps to tune itself (docs/GAME_DATA.md). Not applied. It needs ranked_counter.sql first. After it: supabase/pending/ai_deck_facts.sql (which AI deck is which),
-- then scripts/ranked/game_data.py backfill.
--
-- Caleb, 2026-12-31: "i need a lot of game data in the game so that it can handle decisions like this, so the game setup and ranked system and
-- quick match also can be optimized better over time". Every part waits for its own switch in app_settings.switches; a missing one is off:
--   gameFacts   the apps may send a row for each finished game. Off until the privacy page that says so is live.
--   quickFair   Quick Match's levels come from the server (quick_fair_tuning) instead of the app's file.
--   autoTune    mm_tune(true) may change numbers. Off, it only shows what it would do.

-- 1. One row a finished game, any mode, won or lost.
create table if not exists public.game_facts (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- The app's own id for the game, the same as in player_games: sending one twice stores it once.
  client_id uuid not null,
  played_at timestamptz not null,
  source text not null default 'app' check (source in ('app', 'backfill')),
  platform text check (platform in ('ios', 'android', 'web')),
  build integer check (build between 1 and 1000000),
  mode text not null check (mode in ('quick', 'ranked', 'casual')),
  -- Quick Match's level; null for Advanced.
  level text check (level in ('easy', 'medium', 'hard')),
  result text not null check (result in ('win', 'loss', 'draw')),
  -- How the losing side lost: combat, other damage or life loss, 21 from a commander, poison, an empty library, a card's effect, giving up, or
  -- leaving the game.
  ended text check (ended in ('combat', 'drain', 'commander', 'poison', 'decked', 'effect', 'conceded', 'left')),
  -- Both players' turns counted, as XMage does.
  turns smallint check (turns between 0 and 1000),
  seconds integer check (seconds between 0 and 86400),
  went_first boolean,
  mulligans smallint check (mulligans between 0 and 7),
  life integer check (life between -100000 and 100000),
  foe_life integer check (foe_life between -100000 and 100000),
  opponents smallint not null default 1 check (opponents between 1 and 3),
  against_person boolean not null default false,
  -- The AI: its deck, that deck's file revision and Power, and how it played.
  ai_deck text check (ai_deck ~ '^[a-z0-9-]{1,80}$'),
  deck_file smallint check (deck_file between 0 and 30000),
  ai_power numeric(4, 2) check (ai_power between 1 and 10),
  ai_skill smallint check (ai_skill between 1 and 10),
  ai_mistakes smallint check (ai_mistakes between 0 and 100),
  eased boolean,
  countered boolean,
  -- The player's deck: its commander and bracket, and what it leans on (DeckStyle in the apps).
  commander text check (char_length(commander) <= 160),
  bracket smallint check (bracket between 1 and 5),
  creatures smallint check (creatures between 0 and 250),
  tokens smallint check (tokens between 0 and 250),
  gear smallint check (gear between 0 and 250),
  cheap smallint check (cheap between 0 and 250),
  counterspells smallint check (counterspells between 0 and 250),
  -- A ranked game against the AI: its ticket, the row of ranked_fair_tuning it came from, and whether the server checked the result. Then
  -- the AI's numbers above are the server's, not the app's.
  ticket uuid unique references public.ranked_ai_games (id) on delete set null,
  tier smallint check (tier between 0 and 6),
  checked boolean not null default false,
  created_at timestamptz not null default now(),
  unique (user_id, client_id)
);
create index if not exists game_facts_user_recent on public.game_facts (user_id, created_at desc);
create index if not exists game_facts_played on public.game_facts (played_at desc);
alter table public.game_facts enable row level security;
revoke all on public.game_facts from public, anon, authenticated;

-- A whole number under this name and between these bounds, or null.
create or replace function public.mm_fact_number(p_facts jsonb, p_name text, p_low numeric, p_high numeric) returns numeric
language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(p_facts->p_name) = 'number' then
           case when (p_facts->>p_name)::numeric between p_low and p_high then (p_facts->>p_name)::numeric end end $$;
create or replace function public.mm_fact_flag(p_facts jsonb, p_name text) returns boolean
language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(p_facts->p_name) = 'boolean' then (p_facts->>p_name)::boolean end $$;
create or replace function public.mm_fact_word(p_facts jsonb, p_name text, p_pattern text) returns text
language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(p_facts->p_name) = 'string' and (p_facts->>p_name) ~ p_pattern then p_facts->>p_name end $$;
revoke all on function public.mm_fact_number(jsonb, text, numeric, numeric), public.mm_fact_flag(jsonb, text), public.mm_fact_word(jsonb, text, text)
  from public, anon, authenticated;

-- Called by an app after a finished game, on the same terms as mm_record_game. True when stored, false when it was already there. A value that is
-- missing or out of bounds is left out, and a name that isn't here is dropped: only the game itself has to be right.
create or replace function public.mm_game_facts(p_client_id uuid, p_played_at timestamptz, p_platform text, p_build integer, p_mode text,
                                                p_result text, p_facts jsonb) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := public.mm_require_profile();
  g public.ranked_ai_games%rowtype;
  v_ticket text := public.mm_fact_word(p_facts, 'ticket', '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');
  v_commander text := left(btrim(public.mm_fact_word(p_facts, 'commander', '^[^[:cntrl:]]+$')), 160);
  v_id bigint;
begin
  if not public.mm_ranked_switch('gameFacts') then raise exception 'feature_unavailable' using errcode = 'P0001'; end if;
  if p_client_id is null or p_played_at is null or p_played_at > now() + interval '1 day' or p_played_at < now() - interval '1 year'
     or coalesce(p_platform, '') not in ('ios', 'android', 'web') or p_build not between 1 and 1000000
     or coalesce(p_mode, '') not in ('quick', 'ranked', 'casual') or coalesce(p_result, '') not in ('win', 'loss', 'draw')
     or jsonb_typeof(p_facts) is distinct from 'object' or octet_length(p_facts::text) > 4096 then
    raise exception 'invalid_report' using errcode = '22023';
  end if;
  if (select count(*) from public.game_facts where user_id = v_uid and created_at > now() - interval '1 hour') >= 100 then
    raise exception 'too_many_reports' using errcode = 'P0001';
  end if;
  -- The server's own account of a ranked game against the AI wins over the app's.
  if p_mode = 'ranked' and v_ticket is not null then
    select * into g from public.ranked_ai_games r where r.id = v_ticket::uuid and r.user_id = v_uid and r.result = p_result
       and not exists (select 1 from public.game_facts f where f.ticket = r.id);
  end if;
  insert into public.game_facts (user_id, client_id, played_at, platform, build, mode, level, result, ended, turns, seconds, went_first, mulligans,
    life, foe_life, opponents, against_person, ai_deck, deck_file, ai_power, ai_skill, ai_mistakes, eased, countered, commander, bracket,
    creatures, tokens, gear, cheap, counterspells, ticket, tier, checked)
  values (v_uid, p_client_id, p_played_at, p_platform, p_build, p_mode,
    case when p_mode = 'quick' then public.mm_fact_word(p_facts, 'level', '^(easy|medium|hard)$') end, p_result,
    public.mm_fact_word(p_facts, 'ended', '^(combat|drain|commander|poison|decked|effect|conceded|left)$'),
    coalesce(g.turns, public.mm_fact_number(p_facts, 'turns', 0, 1000)), public.mm_fact_number(p_facts, 'seconds', 0, 86400),
    public.mm_fact_flag(p_facts, 'wentFirst'), public.mm_fact_number(p_facts, 'mulligans', 0, 7),
    public.mm_fact_number(p_facts, 'life', -100000, 100000), public.mm_fact_number(p_facts, 'foeLife', -100000, 100000),
    coalesce(public.mm_fact_number(p_facts, 'opponents', 1, 3), 1), coalesce(public.mm_fact_flag(p_facts, 'person'), false),
    public.mm_fact_word(p_facts, 'aiDeck', '^[a-z0-9-]{1,80}$'), public.mm_fact_number(p_facts, 'deckFile', 0, 30000),
    public.mm_fact_number(p_facts, 'aiPower', 1, 10),
    coalesce(g.ai_skill, public.mm_fact_number(p_facts, 'aiSkill', 1, 10)), coalesce(g.ai_mistakes, public.mm_fact_number(p_facts, 'aiMistakes', 0, 100)),
    g.eased, case when g.fair_tier is not null then coalesce(g.countered, false) end, v_commander, public.mm_fact_number(p_facts, 'bracket', 1, 5),
    public.mm_fact_number(p_facts, 'creatures', 0, 250), public.mm_fact_number(p_facts, 'tokens', 0, 250), public.mm_fact_number(p_facts, 'gear', 0, 250),
    public.mm_fact_number(p_facts, 'cheap', 0, 250), public.mm_fact_number(p_facts, 'counterspells', 0, 250),
    g.id, g.fair_tier, coalesce(g.settlement = 'counted', false))
  on conflict (user_id, client_id) do nothing returning id into v_id;
  if v_id is not null then
    delete from public.game_facts where user_id = v_uid
       and id in (select f.id from public.game_facts f where f.user_id = v_uid order by f.played_at desc, f.id desc offset 2000);
  end if;
  return v_id is not null;
end $$;
revoke all on function public.mm_game_facts(uuid, timestamptz, text, integer, text, text, jsonb) from public, anon;
grant execute on function public.mm_game_facts(uuid, timestamptz, text, integer, text, text, jsonb) to authenticated;

-- 2. Full records of lost ranked games too, a player's newest twenty: the apps already send them (they decide the crushing loss), and the server
-- threw them away. Wins are kept as before.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_ai_settle(uuid, uuid, text, jsonb)'::regprocedure);
  v_old text := 'if p_result = ''win'' and p_record is not null and octet_length(p_record::text) <= 524288 then';
  v_bracket text := '    if p_result = ''loss'' then';
begin
  if position(v_old in v_def) = 0 or position(v_bracket in v_def) = 0 then raise exception 'mm_ranked_ai_settle changed'; end if;
  v_def := replace(v_def, v_old, 'if (p_result = ''win'' or (p_result = ''loss'' and public.mm_ranked_switch(''gameFacts'')))
       and p_record is not null and octet_length(p_record::text) <= 524288 then');
  execute replace(v_def, v_bracket, '    if p_result = ''loss'' then
      delete from public.ranked_ai_records r using (select l.id from public.ranked_ai_games l join public.ranked_ai_records k on k.game_id = l.id
        where l.user_id = p_uid and l.result = ''loss'' order by l.settled_at desc, l.id offset 20) stale where r.game_id = stale.id;');
end $$;

-- 3. Which AI deck is which, so a query can say more than an id. Filled by scripts/ranked/game_data.py decks after every change to the decks.
create table if not exists public.ai_deck_facts (
  ai_deck text primary key check (ai_deck ~ '^[a-z0-9-]{1,80}$'),
  name text not null, commander text not null, bracket smallint not null, power numeric(4, 2),
  -- Spreads from the average AI deck (power.counter in ai-decks.json).
  removal numeric(4, 2) not null, wipes numeric(4, 2) not null, counterspells numeric(4, 2) not null, speed numeric(4, 2) not null
);
create table if not exists public.deck_style_norms (style text primary key, mean numeric not null, spread numeric not null check (spread > 0));
alter table public.ai_deck_facts enable row level security;
alter table public.deck_style_norms enable row level security;
revoke all on public.ai_deck_facts, public.deck_style_norms from public, anon, authenticated;

-- 4. Quick Match's levels on the server: today's numbers, and how often a person should win.
create table if not exists public.quick_fair_tuning (
  level text primary key check (level in ('easy', 'medium', 'hard')),
  power numeric(4, 2) not null check (power between 1 and 10),
  ai_skill smallint not null check (ai_skill between 1 and 10),
  target numeric(3, 2) not null check (target between 0.20 and 0.95),
  updated_at timestamptz not null default now()
);
alter table public.quick_fair_tuning enable row level security;
revoke all on public.quick_fair_tuning from public, anon, authenticated;
insert into public.quick_fair_tuning (level, power, ai_skill, target) values ('easy', 3.5, 2, 0.75), ('medium', 5.5, 3, 0.60), ('hard', 7.5, 5, 0.45)
on conflict (level) do nothing;

-- The app config carries them while the switch is on; an app that finds none uses its own.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_app_config(text, integer)'::regprocedure);
  v_old text := 'return jsonb_build_object(';
begin
  if array_length(string_to_array(v_def, v_old), 1) <> 2 then raise exception 'mm_app_config changed'; end if;
  execute replace(v_def, v_old, 'return case when public.mm_ranked_switch(''quickFair'') then jsonb_build_object(''quickMatch'',
    (select jsonb_object_agg(q.level, jsonb_build_object(''power'', q.power, ''skill'', q.ai_skill)) from public.quick_fair_tuning q)) else ''{}''::jsonb end
    || jsonb_build_object(');
end $$;

-- 5. The weekly step, for Ranked and Quick Match alike. It replaces mm_ranked_fair_retune.
drop function if exists public.mm_ranked_fair_retune(boolean);
do $$ begin
  if to_regclass('public.ranked_fair_changes') is not null and not exists (select 1 from public.ranked_fair_changes) then drop table public.ranked_fair_changes; end if;
end $$;
create table if not exists public.tuning_steps (
  id bigint generated always as identity primary key,
  what text not null check (what in ('ranked', 'quick')),
  -- ranked_fair_tuning's tier or quick_fair_tuning's level.
  key text not null,
  games integer not null, players integer not null, won integer not null, target numeric(3, 2) not null,
  old_power numeric(4, 2) not null, new_power numeric(4, 2) not null,
  -- How many steps in a row left the result further from its target than before. At two, the row stops until `released` is set.
  wrong smallint not null default 0,
  released boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists tuning_steps_key on public.tuning_steps (what, key, created_at desc, id desc);
alter table public.tuning_steps enable row level security;
revoke all on public.tuning_steps from public, anon, authenticated;

-- Last week's games by row. Ranked comes from the server's own tickets (every app sends those, and a modified one can't invent them), Quick Match
-- from game_facts. A player counts with their newest 30 games a row, so nobody tunes a level for everyone, and countered games are left out:
-- they are meant to be harder.
create or replace view public.tuning_week with (security_invoker = true) as
  with games as (
    select 'ranked' as what, g.fair_tier::text as key, g.user_id, g.result, g.settled_at as at
      from public.ranked_ai_games g
     where g.fair_tier is not null and g.settlement in ('counted', 'abandoned') and g.result in ('win', 'loss') and g.countered is not true
       and g.settled_at > now() - interval '7 days'
    union all
    select 'quick', f.level, f.user_id, f.result, f.played_at
      from public.game_facts f
     where f.mode = 'quick' and f.level is not null and f.source = 'app' and f.opponents = 1 and not f.against_person and f.result in ('win', 'loss')
       and f.played_at > now() - interval '7 days' and f.played_at <= now() + interval '1 hour'),
  newest as (select *, row_number() over (partition by what, key, user_id order by at desc) as n from games)
  select what, key, count(*)::integer as games, count(distinct user_id)::integer as players, (count(*) filter (where result = 'win'))::integer as won
    from newest where n <= 30 group by what, key;
revoke all on public.tuning_week from public, anon, authenticated;

-- What the step says about each row: `move` and `lifted` change it, everything else leaves it and says why.
--   few games    under 200, or fewer than 10 players
--   this week    already moved in the last six days
--   stopped      two steps in a row made it worse; `update tuning_steps set released = true` on the last one starts it again
--   lifted       raised to where the row under it now starts
--   on target    nothing to change, or already at the end of the scale
-- Half the distance to the target in log-odds (0.27 a Power point), one Power at most, and a tier never starts below the one under it.
create or replace function public.mm_tune(p_apply boolean default false)
returns table (what text, key text, verdict text, games integer, players integer, won integer, target numeric, old_power numeric, new_power numeric)
language plpgsql security definer set search_path = '' as $$
declare
  r record;
  l public.tuning_steps%rowtype;
  v_seen double precision;
  v_goal double precision;
  v_off double precision;
  v_before double precision;
  v_below numeric;
  v_wrong smallint;
begin
  -- One at a time: two calls at once would both find nothing moved this week.
  perform pg_advisory_xact_lock(hashtext('mm_tune'));
  for r in
    select 'ranked' as what, t.tier::text as key, t.tier::integer as place, t.power_low as low, t.power_high - t.power_low as width, t.target from public.ranked_fair_tuning t
    union all
    select 'quick', q.level, 10 + array_position(array['easy', 'medium', 'hard'], q.level), q.power, 0, q.target from public.quick_fair_tuning q
    order by 3
  loop
    what := r.what; key := r.key; target := r.target; old_power := r.low; new_power := r.low;
    select w.games, w.players, w.won into games, players, won from public.tuning_week w where w.what = r.what and w.key = r.key;
    games := coalesce(games, 0); players := coalesce(players, 0); won := coalesce(won, 0);
    select * into l from public.tuning_steps s where s.what = r.what and s.key = r.key order by s.created_at desc, s.id desc limit 1;
    v_wrong := 0;
    if games < 200 or players < 10 then
      verdict := 'few games';
    elsif l.created_at > now() - interval '6 days' then
      verdict := 'this week';
    elsif l.wrong >= 2 and not l.released then
      verdict := 'stopped';
    else
      v_goal := ln(r.target::double precision / (1 - r.target));
      v_seen := least(greatest(won::double precision / games, 0.05), 0.95);
      v_off := ln(v_seen / (1 - v_seen)) - v_goal;
      -- Did the last step help? Worse means further off on the same side it tried to correct.
      if l.games >= 200 and l.new_power <> l.old_power then
        v_before := least(greatest(l.won::double precision / l.games, 0.05), 0.95);
        v_before := ln(v_before / (1 - v_before)) - ln(l.target::double precision / (1 - l.target));
        if sign(v_off) = sign(v_before) and abs(v_off) > abs(v_before) then v_wrong := case when l.released then 1 else l.wrong + 1 end; end if;
      end if;
      new_power := r.low + least(greatest(v_off / 0.27 / 2, -1), 1)::numeric;
      new_power := round(least(greatest(new_power, 1), 10 - r.width), 2);
      if v_wrong >= 2 then
        verdict := 'stopped'; new_power := r.low;
      else
        verdict := case when new_power = r.low then 'on target' else 'move' end;
      end if;
    end if;
    -- Bronze to Mythic, and easy to hard: a row never starts below the one under it.
    if (r.place between 1 and 5 or r.place in (12, 13)) and new_power < v_below and verdict in ('few games', 'on target', 'move') then
      verdict := 'lifted'; new_power := round(least(v_below, r.low + 1, 10 - r.width), 2);
      if new_power <= r.low then verdict := 'on target'; new_power := r.low; end if;
    end if;
    if p_apply and public.mm_ranked_switch('autoTune') and (verdict in ('move', 'lifted') or (v_wrong >= 2 and verdict = 'stopped')) then
      insert into public.tuning_steps (what, key, games, players, won, target, old_power, new_power, wrong)
      values (r.what, r.key, games, players, won, r.target, r.low, new_power, v_wrong);
      if r.what = 'ranked' then
        update public.ranked_fair_tuning t set power_low = new_power, power_high = new_power + r.width, updated_at = now() where t.tier = r.place and new_power <> r.low;
      else
        update public.quick_fair_tuning q set power = new_power, updated_at = now() where q.level = r.key and new_power <> r.low;
      end if;
    end if;
    v_below := new_power;
    return next;
  end loop;
end $$;
revoke all on function public.mm_tune(boolean) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then grant execute on function public.mm_tune(boolean) to service_role; end if;
end $$;

-- 6. What to read (SQL editor and the connector only). Won is the person's rate; `low` and `high` hold it 95 times in 100.
create or replace function public.mm_rate_low(p_won bigint, p_games bigint) returns numeric language sql immutable set search_path = '' as $$
  select round(((p_won + 1.92) / (p_games + 3.84) - 1.96 * sqrt(p_won * (p_games - p_won) / p_games::numeric + 0.96) / (p_games + 3.84))::numeric, 2) $$;
create or replace function public.mm_rate_high(p_won bigint, p_games bigint) returns numeric language sql immutable set search_path = '' as $$
  select round(((p_won + 1.92) / (p_games + 3.84) + 1.96 * sqrt(p_won * (p_games - p_won) / p_games::numeric + 0.96) / (p_games + 3.84))::numeric, 2) $$;
revoke all on function public.mm_rate_low(bigint, bigint), public.mm_rate_high(bigint, bigint) from public, anon, authenticated;

-- By ladder place in Ranked, by level in Quick Match.
create or replace view public.game_facts_by_place with (security_invoker = true) as
  select f.mode, case when f.mode = 'ranked' then (array['Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond', 'Mythic', 'Placements'])[f.tier + 1]
                      else coalesce(f.level, 'advanced') end as place,
         count(*) as games, count(distinct f.user_id) as players, round(avg((f.result = 'win')::int), 2) as won,
         public.mm_rate_low(count(*) filter (where f.result = 'win'), count(*)) as low, public.mm_rate_high(count(*) filter (where f.result = 'win'), count(*)) as high,
         round(avg(f.turns), 1) as turns, round(avg((f.result = 'win')::int) filter (where f.went_first), 2) as won_going_first,
         round(avg((f.result = 'win')::int) filter (where not f.went_first), 2) as won_going_second
    from public.game_facts f
   where f.mode in ('ranked', 'quick') and f.opponents = 1 and not f.against_person and f.result <> 'draw'
   group by 1, 2;

-- By AI deck. `ai_power` is what the decks were picked by; a deck whose people win far more or less than its neighbours has a wrong one.
create or replace view public.game_facts_by_ai_deck with (security_invoker = true) as
  select f.mode, f.ai_deck, d.name, d.bracket, round(avg(f.ai_power), 1) as ai_power, count(*) as games, count(distinct f.user_id) as players,
         round(avg((f.result = 'win')::int), 2) as won, public.mm_rate_low(count(*) filter (where f.result = 'win'), count(*)) as low,
         public.mm_rate_high(count(*) filter (where f.result = 'win'), count(*)) as high, round(avg(f.ai_skill), 1) as ai_skill
    from public.game_facts f left join public.ai_deck_facts d using (ai_deck)
   where f.mode in ('ranked', 'quick') and f.ai_deck is not null and f.opponents = 1 and f.result <> 'draw'
   group by f.mode, f.ai_deck, d.name, d.bracket;

-- What the player's deck leans on most (a spread above the average AI deck, or nothing) against what the AI's deck has most of.
create or replace view public.game_facts_by_shape with (security_invoker = true) as
  with shaped as (
    select f.mode, f.result, f.user_id,
           coalesce((select n.style from public.deck_style_norms n
                      cross join lateral (select ((case n.style when 'creatures' then f.creatures when 'tokens' then f.tokens when 'gear' then f.gear
                                                    when 'cheap' then f.cheap else f.counterspells end) - n.mean) / n.spread as lean) l
                     where l.lean >= 1 order by l.lean desc, n.style limit 1), 'nothing') as leans_on,
           (select x.what from (values ('removal', d.removal), ('wipes', d.wipes), ('counterspells', d.counterspells), ('speed', d.speed)) x(what, has)
             order by x.has desc, x.what limit 1) as ai_has_most
      from public.game_facts f join public.ai_deck_facts d using (ai_deck)
     where f.mode in ('ranked', 'quick') and f.creatures is not null and f.opponents = 1 and f.result <> 'draw')
  select mode, leans_on, ai_has_most, count(*) as games, count(distinct user_id) as players, round(avg((result = 'win')::int), 2) as won,
         public.mm_rate_low(count(*) filter (where result = 'win'), count(*)) as low, public.mm_rate_high(count(*) filter (where result = 'win'), count(*)) as high
    from shaped group by mode, leans_on, ai_has_most;

-- How games end, by mode and result: a week of "conceded" on one level says more than its win rate.
create or replace view public.game_facts_endings with (security_invoker = true) as
  select mode, result, coalesce(ended, 'unknown') as ended, count(*) as games, round(avg(turns), 1) as turns, round(avg(seconds) / 60, 1) as minutes
    from public.game_facts group by 1, 2, 3;
revoke all on public.game_facts_by_place, public.game_facts_by_ai_deck, public.game_facts_by_shape, public.game_facts_endings from public, anon, authenticated;
