-- Ranked trust (Caleb, 2026-12-01: "ranked trust fixes"), server only, for the ranked games against the AI:
--
-- 1. The underdog pip is the server's call. A win's game record carries the player's deck, so the bonus counts the deck's
--    bracket by the same lists the apps use (commander-brackets.json, rules of 2026-02-09): any Game Changer is
--    Upgraded, four or more Optimized, mass land denial or 3+ extra turns or an early two-card combo Optimized, a
--    late combo Upgraded. The higher of that and the bracket the app claimed decides the bonus.
-- 2. Leaving costs a loss. An app that got its ticket in time says so when the game begins (mm_ranked_ai_begin); a begun
--    game with no result half an hour later counts as a loss at the player's next ranked start, as heavy as conceding at
--    full AI life. A ticket that came back too late is never begun, so it is never counted (no phantom losses), and apps
--    that predate this never begin a ticket, so nothing changes for them.
--
-- Keep the card lists in step with apps/ios/MagicMobile/Resources/commander-brackets.json, regenerating both inserts from it.

create table if not exists public.ranked_bracket_cards (
  name text primary key,
  kind text not null check (kind in ('game_changer', 'mass_land_denial', 'extra_turn'))
);
create table if not exists public.ranked_bracket_combos (
  cards text[] primary key,
  early boolean not null
);
alter table public.ranked_bracket_cards enable row level security;
alter table public.ranked_bracket_combos enable row level security;
revoke all on public.ranked_bracket_cards, public.ranked_bracket_combos from public, anon, authenticated;

delete from public.ranked_bracket_cards;
insert into public.ranked_bracket_cards (name, kind) values
  ('Ad Nauseam', 'game_changer'),
  ('Ancient Tomb', 'game_changer'),
  ('Aura Shards', 'game_changer'),
  ('Biorhythm', 'game_changer'),
  ('Bolas''s Citadel', 'game_changer'),
  ('Braids, Cabal Minion', 'game_changer'),
  ('Chrome Mox', 'game_changer'),
  ('Coalition Victory', 'game_changer'),
  ('Consecrated Sphinx', 'game_changer'),
  ('Crop Rotation', 'game_changer'),
  ('Cyclonic Rift', 'game_changer'),
  ('Demonic Tutor', 'game_changer'),
  ('Drannith Magistrate', 'game_changer'),
  ('Enlightened Tutor', 'game_changer'),
  ('Farewell', 'game_changer'),
  ('Field of the Dead', 'game_changer'),
  ('Fierce Guardianship', 'game_changer'),
  ('Force of Will', 'game_changer'),
  ('Gaea''s Cradle', 'game_changer'),
  ('Gamble', 'game_changer'),
  ('Gifts Ungiven', 'game_changer'),
  ('Glacial Chasm', 'game_changer'),
  ('Grand Arbiter Augustin IV', 'game_changer'),
  ('Grim Monolith', 'game_changer'),
  ('Humility', 'game_changer'),
  ('Imperial Seal', 'game_changer'),
  ('Intuition', 'game_changer'),
  ('Jeska''s Will', 'game_changer'),
  ('Lion''s Eye Diamond', 'game_changer'),
  ('Mana Vault', 'game_changer'),
  ('Mishra''s Workshop', 'game_changer'),
  ('Mox Diamond', 'game_changer'),
  ('Mystical Tutor', 'game_changer'),
  ('Narset, Parter of Veils', 'game_changer'),
  ('Natural Order', 'game_changer'),
  ('Necropotence', 'game_changer'),
  ('Notion Thief', 'game_changer'),
  ('Opposition Agent', 'game_changer'),
  ('Orcish Bowmasters', 'game_changer'),
  ('Panoptic Mirror', 'game_changer'),
  ('Rhystic Study', 'game_changer'),
  ('Seedborn Muse', 'game_changer'),
  ('Serra''s Sanctum', 'game_changer'),
  ('Smothering Tithe', 'game_changer'),
  ('Survival of the Fittest', 'game_changer'),
  ('Teferi''s Protection', 'game_changer'),
  ('Tergrid, God of Fright', 'game_changer'),
  ('Thassa''s Oracle', 'game_changer'),
  ('The One Ring', 'game_changer'),
  ('The Tabernacle at Pendrell Vale', 'game_changer'),
  ('Underworld Breach', 'game_changer'),
  ('Vampiric Tutor', 'game_changer'),
  ('Worldly Tutor', 'game_changer'),
  ('Apocalypse', 'mass_land_denial'),
  ('Armageddon', 'mass_land_denial'),
  ('Back to Basics', 'mass_land_denial'),
  ('Blood Moon', 'mass_land_denial'),
  ('Boom // Bust', 'mass_land_denial'),
  ('Burning of Xinye', 'mass_land_denial'),
  ('Cataclysm', 'mass_land_denial'),
  ('Catastrophe', 'mass_land_denial'),
  ('Contamination', 'mass_land_denial'),
  ('Death Cloud', 'mass_land_denial'),
  ('Decree of Annihilation', 'mass_land_denial'),
  ('Desolation Angel', 'mass_land_denial'),
  ('Destructive Force', 'mass_land_denial'),
  ('Devastation', 'mass_land_denial'),
  ('Epicenter', 'mass_land_denial'),
  ('Global Ruin', 'mass_land_denial'),
  ('Hokori, Dust Drinker', 'mass_land_denial'),
  ('Impending Disaster', 'mass_land_denial'),
  ('Jokulhaups', 'mass_land_denial'),
  ('Keldon Firebombers', 'mass_land_denial'),
  ('Magus of the Moon', 'mass_land_denial'),
  ('Mana Vortex', 'mass_land_denial'),
  ('Myojin of Infinite Rage', 'mass_land_denial'),
  ('Obliterate', 'mass_land_denial'),
  ('Ravages of War', 'mass_land_denial'),
  ('Rising Waters', 'mass_land_denial'),
  ('Ruination', 'mass_land_denial'),
  ('Stasis', 'mass_land_denial'),
  ('Static Orb', 'mass_land_denial'),
  ('Sunder', 'mass_land_denial'),
  ('Tectonic Break', 'mass_land_denial'),
  ('Thoughts of Ruin', 'mass_land_denial'),
  ('Upheaval', 'mass_land_denial'),
  ('Wake of Destruction', 'mass_land_denial'),
  ('Wildfire', 'mass_land_denial'),
  ('Winter Orb', 'mass_land_denial'),
  ('Worldfire', 'mass_land_denial'),
  ('Alchemist''s Gambit', 'extra_turn'),
  ('Alrund''s Epiphany', 'extra_turn'),
  ('Beacon of Tomorrows', 'extra_turn'),
  ('Capture of Jingzhou', 'extra_turn'),
  ('Chance for Glory', 'extra_turn'),
  ('Emrakul, the Aeons Torn', 'extra_turn'),
  ('Emrakul, the Promised End', 'extra_turn'),
  ('Eon Frolicker', 'extra_turn'),
  ('Expropriate', 'extra_turn'),
  ('Final Fortune', 'extra_turn'),
  ('Gonti''s Aether Heart', 'extra_turn'),
  ('Ichormoon Gauntlet', 'extra_turn'),
  ('Kang the Conqueror', 'extra_turn'),
  ('Karn''s Temporal Sundering', 'extra_turn'),
  ('Last Chance', 'extra_turn'),
  ('Lighthouse Chronologist', 'extra_turn'),
  ('Lost Isle Calling', 'extra_turn'),
  ('Magistrate''s Scepter', 'extra_turn'),
  ('Magosi, the Waterveil', 'extra_turn'),
  ('Medomai the Ageless', 'extra_turn'),
  ('Mu Yanling', 'extra_turn'),
  ('Nexus of Fate', 'extra_turn'),
  ('Notorious Throng', 'extra_turn'),
  ('Part the Waterveil', 'extra_turn'),
  ('Perch Protection', 'extra_turn'),
  ('Plea for Power', 'extra_turn'),
  ('Ral Zarek', 'extra_turn'),
  ('Regenerations Restored', 'extra_turn'),
  ('Rise of the Eldrazi', 'extra_turn'),
  ('Sage of Hours', 'extra_turn'),
  ('Savor the Moment', 'extra_turn'),
  ('Search the City', 'extra_turn'),
  ('Second Chance', 'extra_turn'),
  ('Seedtime', 'extra_turn'),
  ('Stitch in Time', 'extra_turn'),
  ('Teferi, Master of Time', 'extra_turn'),
  ('Teferi, Timebender', 'extra_turn'),
  ('Temporal Extortion', 'extra_turn'),
  ('Temporal Manipulation', 'extra_turn'),
  ('Temporal Mastery', 'extra_turn'),
  ('Temporal Trespass', 'extra_turn'),
  ('Time Sieve', 'extra_turn'),
  ('Time Stretch', 'extra_turn'),
  ('Time Vault', 'extra_turn'),
  ('Time Walk', 'extra_turn'),
  ('Time Warp', 'extra_turn'),
  ('Timesifter', 'extra_turn'),
  ('Timestream Navigator', 'extra_turn'),
  ('Twice Upon a Time', 'extra_turn'),
  ('Ugin''s Nexus', 'extra_turn'),
  ('Walk the Aeons', 'extra_turn'),
  ('Wanderwine Prophets', 'extra_turn'),
  ('Warrior''s Oath', 'extra_turn'),
  ('Wormfang Manta', 'extra_turn');
delete from public.ranked_bracket_combos;
insert into public.ranked_bracket_combos (cards, early) values
  (array['Animate Dead', 'Worldgorger Dragon'], false),
  (array['Animation Module', 'Leonin Relic-Warder'], true),
  (array['Auriok Salvagers', 'Lion''s Eye Diamond'], true),
  (array['Basalt Monolith', 'Kinnan, Bonder Prodigy'], true),
  (array['Basalt Monolith', 'Power Artifact'], true),
  (array['Basalt Monolith', 'Rings of Brighthearth'], true),
  (array['Bloodchief Ascension', 'Mindcrank'], true),
  (array['Brain Freeze', 'Underworld Breach'], true),
  (array['Cephalid Illusionist', 'Nomads en-Kor'], true),
  (array['Cephalid Illusionist', 'Shuko'], true),
  (array['Curiosity', 'Niv-Mizzet, Parun'], false),
  (array['Curiosity', 'Niv-Mizzet, the Firemind'], false),
  (array['Dance of the Dead', 'Worldgorger Dragon'], false),
  (array['Deadeye Navigator', 'Palinchron'], false),
  (array['Deadeye Navigator', 'Peregrine Drake'], false),
  (array['Deceiver Exarch', 'Kiki-Jiki, Mirror Breaker'], false),
  (array['Deceiver Exarch', 'Splinter Twin'], false),
  (array['Demonic Consultation', 'Jace, Wielder of Mysteries'], true),
  (array['Demonic Consultation', 'Laboratory Maniac'], true),
  (array['Demonic Consultation', 'Thassa''s Oracle'], true),
  (array['Devoted Druid', 'Vizier of Remedies'], true),
  (array['Doomsday', 'Thassa''s Oracle'], true),
  (array['Dramatic Reversal', 'Isochron Scepter'], true),
  (array['Dualcaster Mage', 'Heat Shimmer'], true),
  (array['Dualcaster Mage', 'Twinflame'], true),
  (array['Eternal Scourge', 'Food Chain'], true),
  (array['Exquisite Blood', 'Sanguine Bond'], false),
  (array['Exquisite Blood', 'Vito, Thorn of the Dusk Rose'], false),
  (array['Ezuri, Claw of Progress', 'Sage of Hours'], true),
  (array['Felidar Guardian', 'Kiki-Jiki, Mirror Breaker'], false),
  (array['Felidar Guardian', 'Saheeli Rai'], false),
  (array['Food Chain', 'Misthollow Griffin'], false),
  (array['Food Chain', 'Squee, the Immortal'], true),
  (array['Godo, Bandit Warlord', 'Helm of the Host'], false),
  (array['Grand Architect', 'Pili-Pala'], true),
  (array['Grim Monolith', 'Power Artifact'], true),
  (array['Grindstone', 'Painter''s Servant'], true),
  (array['Heliod, Sun-Crowned', 'Walking Ballista'], true),
  (array['Hermit Druid', 'Thassa''s Oracle'], true),
  (array['Kiki-Jiki, Mirror Breaker', 'Pestermite'], false),
  (array['Kiki-Jiki, Mirror Breaker', 'Restoration Angel'], false),
  (array['Kiki-Jiki, Mirror Breaker', 'Zealous Conscripts'], false),
  (array['Mikaeus, the Unhallowed', 'Triskelion'], false),
  (array['Mikaeus, the Unhallowed', 'Walking Ballista'], true),
  (array['Necromancy', 'Worldgorger Dragon'], false),
  (array['Palinchron', 'Temur Sabertooth'], false),
  (array['Pestermite', 'Splinter Twin'], false),
  (array['Sword of the Meek', 'Thopter Foundry'], true),
  (array['Tainted Pact', 'Thassa''s Oracle'], true);

-- The lowest bracket the human seat's deck in a game record can be (1 when the record has no deck to read).
create or replace function public.mm_ranked_record_bracket(p_record jsonb) returns integer
language plpgsql stable set search_path = '' as $$
declare
  v_setup jsonb;
  v_names text[];
  v_changers integer;
  v_bracket integer := 1;
begin
  begin
    v_setup := (p_record->>'setup')::jsonb;
  exception when others then return 1;
  end;
  select array_agg(distinct n) into v_names
    from (select coalesce(nullif(split_part(c->>'name', ' // ', 1), ''), c->>'name') as n
            from jsonb_array_elements(v_setup->'seats') s,
                 jsonb_array_elements(coalesce(s->'deck'->'main', '[]'::jsonb) || coalesce(s->'deck'->'commanders', '[]'::jsonb)) c
           where s->>'controller' = 'human') cards;
  if v_names is null then return 1; end if;
  select count(*) into v_changers from public.ranked_bracket_cards where kind = 'game_changer' and name = any (v_names);
  if v_changers > 3 then v_bracket := 4; elsif v_changers > 0 then v_bracket := 3; end if;
  if exists (select 1 from public.ranked_bracket_cards where kind = 'mass_land_denial' and name = any (v_names))
     or (select count(*) from public.ranked_bracket_cards where kind = 'extra_turn' and name = any (v_names)) >= 3
     or exists (select 1 from public.ranked_bracket_combos where early and cards <@ v_names) then
    v_bracket := 4;
  elsif exists (select 1 from public.ranked_bracket_combos where not early and cards <@ v_names) then
    v_bracket := greatest(v_bracket, 3);
  end if;
  return v_bracket;
end $$;

revoke all on function public.mm_ranked_record_bracket(jsonb) from public, anon, authenticated;

alter table public.ranked_ai_games add column if not exists begun_at timestamptz;

-- The app's word that this ticket's game is on the board.
create or replace function public.mm_ranked_ai_begin(p_game uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  update public.ranked_ai_games set begun_at = coalesce(begun_at, now())
   where id = p_game and user_id = public.mm_require_profile() and settled_at is null;
  return found;
end $$;
revoke all on function public.mm_ranked_ai_begin(uuid) from public, anon;
grant execute on function public.mm_ranked_ai_begin(uuid) to authenticated;

-- Begun games left without a result for half an hour: each a loss, as heavy as conceding at full AI life. Returns how many.
create or replace function public.mm_ranked_ai_forfeit(p_uid uuid) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  g public.ranked_ai_games%rowtype;
  v_count integer := 0;
begin
  for g in select * from public.ranked_ai_games
            where user_id = p_uid and settled_at is null and begun_at is not null and begun_at < now() - interval '30 minutes'
            order by created_at for update loop
    update public.ranked_ai_games set result = 'loss', settlement = 'abandoned', settled_at = now() where id = g.id;
    -- Platinum's crushing loss costs one pip, as in mm_ranked_ai_settle.
    perform public.mm_ranked_apply(p_uid, 'loss', g.deck_bracket, 'ai', null, g.id,
                                   public.mm_rank_points_step((public.mm_ranked_current(p_uid)).points) / 4 <> 3);
    v_count := v_count + 1;
  end loop;
  return v_count;
end $$;
revoke all on function public.mm_ranked_ai_forfeit(uuid) from public, anon, authenticated;

-- A new ticket first settles the games this player left; `forfeited` says how many, so the app can say so.
create or replace function public.mm_ranked_ai_start2(p_deck_bracket integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := public.mm_require_profile();
  v_forfeited integer := public.mm_ranked_ai_forfeit(v_uid);
  v_id uuid := public.mm_ranked_ai_start(p_deck_bracket);
  -- 64 bits from gen_random_uuid's strong randomness.
  v_seed bigint := ('x' || left(md5(gen_random_uuid()::text || gen_random_uuid()::text), 16))::bit(64)::bigint;
  v_ai jsonb := public.mm_ranked_ai_tuning_for((public.mm_ranked_current(v_uid)).points);
begin
  update public.ranked_ai_games
     set seed = v_seed, ai_skill = (v_ai->>'aiSkill')::int, ai_mistakes = (v_ai->>'aiMistakePercent')::int,
         ai_power = (v_ai->>'aiPower')::numeric
   where id = v_id;
  return jsonb_build_object('id', v_id, 'seed', v_seed::text) || v_ai
    || case when v_forfeited > 0 then jsonb_build_object('forfeited', v_forfeited) else '{}'::jsonb end;
end $$;

-- As before, but a counted win's bracket is the higher of the claim and its record's deck.
create or replace function public.mm_ranked_ai_settle(p_uid uuid, p_game uuid, p_result text, p_record jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  g public.ranked_ai_games%rowtype;
  v_settlement text := 'counted';
  v_check text;
  v_build text;
  v_change jsonb;
  v_ai_life integer;
  v_platinum boolean;
  v_bracket integer;
begin
  if p_result not in ('win', 'loss', 'draw') then raise exception 'invalid_result' using errcode = '22023'; end if;
  select * into g from public.ranked_ai_games where id = p_game and user_id = p_uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0002'; end if;
  if g.settled_at is null then
    -- Only tickets without a seed (older builds, no game record to count turns from) keep a clock floor.
    if p_result = 'win' and g.seed is null and g.created_at > now() - interval '2 minutes' then
      v_settlement := 'too_soon';
    elsif p_result = 'win' and g.seed is not null then
      v_check := public.mm_ranked_ai_record_check(g, p_record);
      if v_check is not null then v_settlement := 'unverified'; end if;
    end if;
    if p_result = 'win' and p_record is not null and octet_length(p_record::text) <= 524288 then
      begin
        v_build := left((p_record->>'setup')::jsonb->'engine'->>'engineBuild', 80);
      exception when others then v_build := null;
      end;
      insert into public.ranked_ai_records (game_id, head, engine_build, record)
      values (p_game, left(coalesce(p_record->>'head', ''), 64), v_build, p_record)
      on conflict (game_id) do nothing;
    end if;
    update public.ranked_ai_games set result = p_result, settlement = v_settlement, settled_at = now(), record_check = v_check
     where id = p_game;
    if p_result = 'loss' then
      v_ai_life := public.mm_ranked_ai_life_left(g, p_record);
      update public.ranked_ai_games set ai_life_left = v_ai_life where id = p_game;
    end if;
    if v_settlement = 'counted' then
      v_bracket := g.deck_bracket;
      if p_result = 'win' and p_record is not null then
        v_bracket := greatest(coalesce(g.deck_bracket, 1), public.mm_ranked_record_bracket(p_record));
      end if;
      -- Platinum (steps 12–15) wins earn one pip, so a crushing loss there costs one too.
      v_platinum := public.mm_rank_points_step((public.mm_ranked_current(p_uid)).points) / 4 = 3;
      v_change := public.mm_ranked_apply(p_uid, p_result, v_bracket, 'ai', null, p_game,
                                         coalesce(v_ai_life >= 30, false) and not v_platinum);
    end if;
  else
    v_settlement := g.settlement;
    v_check := g.record_check;
  end if;
  -- `check` says why a win settled unverified (too_short, no_record, …), so the app can tell the player.
  return public.mm_ranked_standing() || jsonb_build_object('settlement', v_settlement, 'change', v_change, 'check', v_check);
end $$;
