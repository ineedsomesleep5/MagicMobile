-- Commander Brackets as updated on December 14, 2026: the ranked server's card lists and its reading of a deck in a game
-- record (mm_ranked_record_bracket), which only decides the underdog pip. Apps on the old rules claim a bracket too and the
-- higher of the two counts, so they keep working.
--
-- Both inserts come from scripts/ranked/build_bracket_rules.py --sql.

alter table public.ranked_bracket_cards drop constraint if exists ranked_bracket_cards_kind_check;
delete from public.ranked_bracket_cards;
alter table public.ranked_bracket_cards add constraint ranked_bracket_cards_kind_check
  check (kind in ('game_changer', 'fast_mana', 'mass_land_denial', 'extra_turn'));
delete from public.ranked_bracket_combos;
alter table public.ranked_bracket_combos drop column if exists early;

insert into public.ranked_bracket_cards (name, kind) values
  ('Ad Nauseam', 'game_changer'),
  ('Aura Shards', 'game_changer'),
  ('Bolas''s Citadel', 'game_changer'),
  ('Braids, Cabal Minion', 'game_changer'),
  ('Crop Rotation', 'game_changer'),
  ('Cyclonic Rift', 'game_changer'),
  ('Demonic Consultation', 'game_changer'),
  ('Demonic Tutor', 'game_changer'),
  ('Displacer Kitten', 'game_changer'),
  ('Drannith Magistrate', 'game_changer'),
  ('Enlightened Tutor', 'game_changer'),
  ('Entomb', 'game_changer'),
  ('Farewell', 'game_changer'),
  ('Field of the Dead', 'game_changer'),
  ('Fierce Guardianship', 'game_changer'),
  ('Force of Will', 'game_changer'),
  ('Gamble', 'game_changer'),
  ('Gifts Ungiven', 'game_changer'),
  ('Glacial Chasm', 'game_changer'),
  ('Grand Arbiter Augustin IV', 'game_changer'),
  ('Griselbrand', 'game_changer'),
  ('Humility', 'game_changer'),
  ('Imperial Seal', 'game_changer'),
  ('Intuition', 'game_changer'),
  ('Jeska''s Will', 'game_changer'),
  ('Mana Drain', 'game_changer'),
  ('Mystical Tutor', 'game_changer'),
  ('Narset, Parter of Veils', 'game_changer'),
  ('Natural Order', 'game_changer'),
  ('Necropotence', 'game_changer'),
  ('Notion Thief', 'game_changer'),
  ('Opposition Agent', 'game_changer'),
  ('Orcish Bowmasters', 'game_changer'),
  ('Rhystic Study', 'game_changer'),
  ('Seedborn Muse', 'game_changer'),
  ('Smothering Tithe', 'game_changer'),
  ('Survival of the Fittest', 'game_changer'),
  ('Sylvan Primordial', 'game_changer'),
  ('Tainted Pact', 'game_changer'),
  ('Teferi''s Protection', 'game_changer'),
  ('Tergrid, God of Fright', 'game_changer'),
  ('Thassa''s Oracle', 'game_changer'),
  ('The One Ring', 'game_changer'),
  ('The Tabernacle at Pendrell Vale', 'game_changer'),
  ('Underworld Breach', 'game_changer'),
  ('Vampiric Tutor', 'game_changer'),
  ('Worldly Tutor', 'game_changer'),
  ('Ancient Tomb', 'fast_mana'),
  ('Chrome Mox', 'fast_mana'),
  ('Gaea''s Cradle', 'fast_mana'),
  ('Gemstone Caverns', 'fast_mana'),
  ('Grim Monolith', 'fast_mana'),
  ('Lion''s Eye Diamond', 'fast_mana'),
  ('Mana Vault', 'fast_mana'),
  ('Mishra''s Workshop', 'fast_mana'),
  ('Mox Amber', 'fast_mana'),
  ('Mox Diamond', 'fast_mana'),
  ('Mox Opal', 'fast_mana'),
  ('Serra''s Sanctum', 'fast_mana'),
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
  ('H.M.S. Bounty, Unlikely Timeship', 'extra_turn'),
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
insert into public.ranked_bracket_combos (cards) values
  (array['Animate Dead', 'Worldgorger Dragon']),
  (array['Animation Module', 'Leonin Relic-Warder']),
  (array['Auriok Salvagers', 'Lion''s Eye Diamond']),
  (array['Basalt Monolith', 'Kinnan, Bonder Prodigy']),
  (array['Basalt Monolith', 'Power Artifact']),
  (array['Basalt Monolith', 'Rings of Brighthearth']),
  (array['Bloodchief Ascension', 'Mindcrank']),
  (array['Brain Freeze', 'Underworld Breach']),
  (array['Cephalid Illusionist', 'Nomads en-Kor']),
  (array['Cephalid Illusionist', 'Shuko']),
  (array['Curiosity', 'Niv-Mizzet, Parun']),
  (array['Curiosity', 'Niv-Mizzet, the Firemind']),
  (array['Dance of the Dead', 'Worldgorger Dragon']),
  (array['Deadeye Navigator', 'Palinchron']),
  (array['Deadeye Navigator', 'Peregrine Drake']),
  (array['Deceiver Exarch', 'Kiki-Jiki, Mirror Breaker']),
  (array['Deceiver Exarch', 'Splinter Twin']),
  (array['Demonic Consultation', 'Jace, Wielder of Mysteries']),
  (array['Demonic Consultation', 'Laboratory Maniac']),
  (array['Demonic Consultation', 'Thassa''s Oracle']),
  (array['Devoted Druid', 'Vizier of Remedies']),
  (array['Doomsday', 'Thassa''s Oracle']),
  (array['Dramatic Reversal', 'Isochron Scepter']),
  (array['Dualcaster Mage', 'Heat Shimmer']),
  (array['Dualcaster Mage', 'Twinflame']),
  (array['Eternal Scourge', 'Food Chain']),
  (array['Exquisite Blood', 'Sanguine Bond']),
  (array['Exquisite Blood', 'Vito, Thorn of the Dusk Rose']),
  (array['Ezuri, Claw of Progress', 'Sage of Hours']),
  (array['Felidar Guardian', 'Kiki-Jiki, Mirror Breaker']),
  (array['Felidar Guardian', 'Saheeli Rai']),
  (array['Food Chain', 'Misthollow Griffin']),
  (array['Food Chain', 'Squee, the Immortal']),
  (array['Godo, Bandit Warlord', 'Helm of the Host']),
  (array['Grand Architect', 'Pili-Pala']),
  (array['Grim Monolith', 'Power Artifact']),
  (array['Grindstone', 'Painter''s Servant']),
  (array['Heliod, Sun-Crowned', 'Walking Ballista']),
  (array['Hermit Druid', 'Thassa''s Oracle']),
  (array['Kiki-Jiki, Mirror Breaker', 'Pestermite']),
  (array['Kiki-Jiki, Mirror Breaker', 'Restoration Angel']),
  (array['Kiki-Jiki, Mirror Breaker', 'Zealous Conscripts']),
  (array['Mikaeus, the Unhallowed', 'Triskelion']),
  (array['Mikaeus, the Unhallowed', 'Walking Ballista']),
  (array['Necromancy', 'Worldgorger Dragon']),
  (array['Palinchron', 'Temur Sabertooth']),
  (array['Pestermite', 'Splinter Twin']),
  (array['Sword of the Meek', 'Thopter Foundry']),
  (array['Tainted Pact', 'Thassa''s Oracle']);

-- The lowest bracket the human seat's deck in a game record can be (1 when the record has no deck to read). Permanent fast
-- mana ('fast_mana') is a Game Changer too.
create or replace function public.mm_ranked_record_bracket(p_record jsonb) returns integer
language plpgsql stable set search_path = '' as $$
declare
  v_setup jsonb;
  v_names text[];
  v_changers integer;
  v_fast integer;
  v_denial integer;
  v_turns integer;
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
  select count(*) filter (where kind in ('game_changer', 'fast_mana')), count(*) filter (where kind = 'fast_mana'),
         count(*) filter (where kind = 'mass_land_denial'), count(*) filter (where kind = 'extra_turn')
    into v_changers, v_fast, v_denial, v_turns
    from public.ranked_bracket_cards where split_part(name, ' // ', 1) = any (v_names);
  if v_denial > 0 or v_changers > 6 or v_fast > 3 then return 5; end if;
  if v_changers > 3 or v_fast > 0 or v_turns > 1 or exists (select 1 from public.ranked_bracket_combos where cards <@ v_names) then
    return 4;
  end if;
  return case when v_changers > 0 then 3 else 1 end;
end $$;
revoke all on function public.mm_ranked_record_bracket(jsonb) from public, anon, authenticated;
