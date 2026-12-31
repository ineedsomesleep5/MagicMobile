-- PROPOSAL, NOT APPLIED (docs/RANKED_MODEL.md). To use it, move it to supabase/migrations/ under a new timestamp, run
-- `npm run test:ranked-pending --prefix supabase/tests`, and apply it with Caleb's go-ahead. Applying it changes nothing by itself: each part waits
-- for its own switch in app_settings.switches, and a missing switch is off.
--
--   rankedFair            a ranked ticket's AI: placements have a row of their own, and after two straight losses the next deck is 1.3
--                         Power weaker. The numbers live in ranked_fair_tuning, a copy of today's table, so ranked_ai_tuning stays as it is
--                         and switching off brings it straight back.
--   rankedUnderdogToGold  the underdog pip stops at Gold. From Platinum a win is worth one pip, so the bonus doubles it.
--   rankedWiden           person against person: the search starts within half a tier, widens with waiting time, and also looks again
--                         each time a phone polls.
--
-- No app needs an update: the ticket keeps its shape (aiSkill, aiMistakePercent, aiPower) and gains keys old apps skip. The same
-- arithmetic is in scripts/ranked/ranked_model.py (ticket, retune, pair_window), which the season simulator plays.

create or replace function public.mm_ranked_switch(p_name text) returns boolean
language sql stable set search_path = '' as $$
  select coalesce((select value->p_name = 'true'::jsonb from public.app_settings where key = 'switches'), false) $$;
revoke all on function public.mm_ranked_switch(text) from public, anon, authenticated;

-- 1. The numbers: tiers 0 Bronze to 5 Mythic as they are today, and 6 for placements.
create table if not exists public.ranked_fair_tuning (
  tier smallint primary key check (tier between 0 and 6),
  power_low numeric(4, 2) not null check (power_low between 1 and 10),
  power_high numeric(4, 2) not null check (power_high between 1 and 10 and power_high >= power_low),
  mistakes_division_iv smallint not null check (mistakes_division_iv between 0 and 100),
  mistakes_division_i smallint not null check (mistakes_division_i between 0 and 100),
  ai_skill smallint not null check (ai_skill between 1 and 10),
  target numeric(3, 2) not null check (target between 0.30 and 0.90),
  updated_at timestamptz not null default now()
);
alter table public.ranked_fair_tuning enable row level security;
revoke all on public.ranked_fair_tuning from public, anon, authenticated;

insert into public.ranked_fair_tuning (tier, power_low, power_high, mistakes_division_iv, mistakes_division_i, ai_skill, target)
select t.tier, t.power_low, t.power_high, t.mistakes_division_iv, t.mistakes_division_i, coalesce(t.ai_skill, t.tier + 1),
       (array[0.65, 0.65, 0.60, 0.55, 0.55, 0.50])[t.tier + 1]
  from public.ranked_ai_tuning t
on conflict (tier) do nothing;
-- Placements: strong decks played at skill 2. Not skill 3: an app from before TestFlight 63 / Android 41 plays skill 1 there whatever the
-- ticket says, and the record check only forgives one step (mm_ranked_ai_record_check).
insert into public.ranked_fair_tuning (tier, power_low, power_high, mistakes_division_iv, mistakes_division_i, ai_skill, target)
values (6, 8, 8, 15, 15, 2, 0.60)
on conflict (tier) do nothing;

-- Which row a ticket was made from (null while the switch is off), so a week's results can be counted by it.
alter table public.ranked_ai_games add column if not exists fair_tier smallint, add column if not exists eased boolean;

-- True after two straight losses this season. A loss against the AI counts here only when it was reported (not left) and the
-- game lasted three minutes, so conceding at once doesn't buy an easier game.
create or replace function public.mm_ranked_eased(p_uid uuid, p_season text) returns boolean
language sql stable set search_path = '' as $$
  select count(*) = 2 and bool_and(l.outcome = 'loss'
           and (l.ai_game is null or coalesce(g.settlement = 'counted' and g.settled_at - g.created_at >= interval '3 minutes', false)))
    from (select r.outcome, r.ai_game from public.ranked_results r
           where r.user_id = p_uid and r.season = p_season order by r.created_at desc, r.id desc limit 2) l
    left join public.ranked_ai_games g on g.id = l.ai_game $$;
revoke all on function public.mm_ranked_eased(uuid, text) from public, anon, authenticated;

-- The AI of a player's next ranked ticket. With the switch off it is exactly mm_ranked_ai_tuning_for.
create or replace function public.mm_ranked_ticket_ai(p_uid uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  s public.ranked_standings%rowtype := public.mm_ranked_current(p_uid);
  t public.ranked_fair_tuning%rowtype;
  v_step integer := public.mm_rank_points_step(s.points);
  v_flat boolean := s.placement_left > 0 or v_step >= 20;
  v_eased boolean;
  v_power numeric;
begin
  if not public.mm_ranked_switch('rankedFair') then return public.mm_ranked_ai_tuning_for(s.points); end if;
  select * into t from public.ranked_fair_tuning where tier = case when s.placement_left > 0 then 6 else v_step / 4 end;
  if not found then return public.mm_ranked_ai_tuning_for(s.points); end if;
  v_eased := coalesce(public.mm_ranked_eased(p_uid, s.season), false);
  v_power := case when v_flat then (t.power_low + t.power_high) / 2
                  else t.power_low + (t.power_high - t.power_low) * ((v_step % 4) + 0.5) / 4 end;
  return jsonb_build_object(
    'aiSkill', t.ai_skill::int,
    'aiMistakePercent', case when v_flat then t.mistakes_division_iv::int
      else round(t.mistakes_division_iv + (t.mistakes_division_i - t.mistakes_division_iv) * (v_step % 4) / 3.0)::int end,
    'aiPower', round(greatest(v_power - case when v_eased then 1.3 else 0 end, 1), 2),
    'fairTier', t.tier::int, 'eased', v_eased);
end $$;
revoke all on function public.mm_ranked_ticket_ai(uuid) from public, anon, authenticated;

-- The ticket asks it. Edited in place, so whatever else mm_ranked_ai_start2 does by then stays; it stops if the lines are gone.
do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_ai_start2(integer)'::regprocedure);
  v_old text := 'public.mm_ranked_ai_tuning_for((public.mm_ranked_current(v_uid)).points)';
  v_store text := 'ai_power = (v_ai->>''aiPower'')::numeric';
begin
  if position(v_old in v_def) = 0 or position(v_store in v_def) = 0 then raise exception 'mm_ranked_ai_start2 changed'; end if;
  v_def := replace(v_def, v_old, 'public.mm_ranked_ticket_ai(v_uid)');
  execute replace(v_def, v_store, v_store || ', fair_tier = (v_ai->>''fairTier'')::smallint, eased = (v_ai->>''eased'')::boolean');
end $$;

-- 2. The weekly step. Reads the last seven days of games made from ranked_fair_tuning and moves each band half of the way to its
-- target, one Power at most, on 200 games or more. `mm_ranked_fair_retune(false)` only shows what it would do. Nothing calls it by itself.
create table if not exists public.ranked_fair_changes (
  id bigint generated always as identity primary key,
  tier smallint not null, games integer not null, won integer not null,
  old_low numeric(4, 2) not null, old_high numeric(4, 2) not null, new_low numeric(4, 2) not null, new_high numeric(4, 2) not null,
  created_at timestamptz not null default now()
);
alter table public.ranked_fair_changes enable row level security;
revoke all on public.ranked_fair_changes from public, anon, authenticated;

create or replace function public.mm_ranked_fair_retune(p_apply boolean default false)
returns table (tier integer, games integer, won integer, target numeric, old_low numeric, old_high numeric, new_low numeric, new_high numeric)
language plpgsql security definer set search_path = '' as $$
declare
  t public.ranked_fair_tuning%rowtype;
  v_seen double precision;
  v_target double precision;
  v_width numeric;
  v_below numeric;
begin
  for t in select * from public.ranked_fair_tuning f order by f.tier loop
    select count(*)::int, (count(*) filter (where g.result = 'win'))::int into games, won
      from public.ranked_ai_games g
     where g.fair_tier = t.tier and g.settlement in ('counted', 'abandoned') and g.result in ('win', 'loss')
       and g.settled_at > now() - interval '7 days';
    tier := t.tier; target := t.target; old_low := t.power_low; old_high := t.power_high;
    v_width := t.power_high - t.power_low;
    new_low := t.power_low;
    if games >= 200 then
      v_seen := least(greatest(won::double precision / games, 0.05), 0.95);
      v_target := t.target;
      -- Half the distance in log-odds, at 0.27 a Power point.
      new_low := new_low + least(greatest((ln(v_seen / (1 - v_seen)) - ln(v_target / (1 - v_target))) / 0.27 / 2, -1), 1)::numeric;
    end if;
    if t.tier between 1 and 5 then new_low := greatest(new_low, v_below); end if;
    new_low := round(least(greatest(new_low, 1), 10 - v_width), 2);
    new_high := new_low + v_width;
    v_below := new_low;
    if p_apply and new_low <> old_low then
      update public.ranked_fair_tuning f set power_low = new_low, power_high = new_high, updated_at = now() where f.tier = t.tier;
      insert into public.ranked_fair_changes (tier, games, won, old_low, old_high, new_low, new_high)
      values (t.tier, games, won, old_low, old_high, new_low, new_high);
    end if;
    return next;
  end loop;
end $$;
revoke all on function public.mm_ranked_fair_retune(boolean) from public, anon, authenticated;

-- 3. The underdog pip stops at Gold (v_tier: 0 Bronze to 5 Mythic).
do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_apply(uuid, text, integer, text, uuid, uuid, boolean)'::regprocedure);
  v_old text := 'p_deck_bracket < public.mm_rank_min_bracket(s.points) then';
begin
  if position(v_old in v_def) = 0 then raise exception 'mm_ranked_apply changed'; end if;
  execute replace(v_def, v_old, 'p_deck_bracket < public.mm_rank_min_bracket(s.points)
         and (v_tier <= 2 or not public.mm_ranked_switch(''rankedUnderdogToGold'')) then');
end $$;

-- 4. Person against person: how far apart two players may be, by how long the first of them has waited. Off: today's one tier and
-- one bracket.
create or replace function public.mm_ranked_may_pair(p_step_a integer, p_step_b integer, p_bracket_a integer, p_bracket_b integer,
                                                     p_since timestamptz) returns boolean
language sql stable set search_path = '' as $$
  select case
    when not public.mm_ranked_switch('rankedWiden') then abs(p_step_a - p_step_b) <= 4 and abs(p_bracket_a - p_bracket_b) <= 1
    when w.waited < 6 then abs(p_step_a - p_step_b) <= 2 and abs(p_bracket_a - p_bracket_b) <= 1
    when w.waited < 12 then abs(p_step_a - p_step_b) <= 4 and abs(p_bracket_a - p_bracket_b) <= 1
    when w.waited < 18 then abs(p_step_a - p_step_b) <= 6 and abs(p_bracket_a - p_bracket_b) <= 2
    else abs(p_step_a - p_step_b) <= 8 end
  from (select extract(epoch from now() - p_since) as waited) w $$;
revoke all on function public.mm_ranked_may_pair(integer, integer, integer, integer, timestamptz) from public, anon, authenticated;

do $$
declare
  v_def text := pg_get_functiondef('public.mm_ranked_enqueue(text, integer, integer)'::regprocedure);
  v_old text := 'abs(q.rank_step - p_rank_step) <= 4 and abs(q.deck_bracket - p_deck_bracket) <= 1';
begin
  if position(v_old in v_def) = 0 then raise exception 'mm_ranked_enqueue changed'; end if;
  execute replace(v_def, v_old, 'public.mm_ranked_may_pair(q.rank_step, p_rank_step, q.deck_bracket, p_deck_bracket, q.created_at)');
end $$;

-- A poll also looks for someone who came into reach meanwhile; the one who finds the other hosts, as in mm_ranked_enqueue. Two phones
-- polling at the same moment skip each other's locked ticket and meet on the next poll, two seconds later.
create or replace function public.mm_ranked_poll(p_ticket uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := public.mm_require_user();
  v_mine public.ranked_queue%rowtype;
  v_other public.ranked_queue%rowtype;
  v_match uuid;
begin
  update public.ranked_queue set heartbeat_at = now() where id = p_ticket and user_id = v_uid and status = 'waiting' returning * into v_mine;
  if found and public.mm_ranked_switch('rankedWiden') then
    select q.* into v_other from public.ranked_queue q
     where q.status = 'waiting' and q.protocol = v_mine.protocol and q.user_id <> v_uid
       and public.mm_ranked_may_pair(q.rank_step, v_mine.rank_step, q.deck_bracket, v_mine.deck_bracket, least(q.created_at, v_mine.created_at))
       and q.heartbeat_at > now() - interval '20 seconds'
       and not exists (select 1 from public.blocks b
                        where (b.blocker = v_uid and b.blocked = q.user_id) or (b.blocker = q.user_id and b.blocked = v_uid))
     order by abs(q.rank_step - v_mine.rank_step), q.created_at
     limit 1
     for update skip locked;
    if found then
      insert into public.ranked_matches (host, guest) values (v_uid, v_other.user_id) returning id into v_match;
      update public.ranked_queue set status = 'matched', match_id = v_match where id in (v_other.id, v_mine.id);
    end if;
  end if;
  return coalesce(public.mm_ranked_ticket(v_uid, p_ticket), jsonb_build_object('status', 'cancelled'));
end $$;

-- To watch it live (service role): win rate, crushing losses and eased games by row for the last week.
create or replace view public.ranked_fair_week with (security_invoker = true) as
  select g.fair_tier, count(*) as games, round(avg((g.result = 'win')::int), 3) as people_won, t.target,
         round(avg((g.eased is true)::int), 3) as eased, round(avg((g.ai_life_left >= 30)::int) filter (where g.result = 'loss'), 3) as crushing,
         count(distinct g.user_id) as players
    from public.ranked_ai_games g join public.ranked_fair_tuning t on t.tier = g.fair_tier
   where g.settlement in ('counted', 'abandoned') and g.result in ('win', 'loss') and g.settled_at > now() - interval '7 days'
   group by g.fair_tier, t.target;
revoke all on public.ranked_fair_week from public, anon, authenticated;
