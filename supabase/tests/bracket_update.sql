-- The bracket update (20261230120000_bracket_update.sql): the lowest bracket read from a record's deck, the same cases as
-- ranked-cases.json (the server says 1 where the apps say 2: it cannot tell them apart and only the higher claim counts).
do $t$
declare c record; got integer;
begin
  for c in select * from (values
    ('a plain list is Battlecruiser', array['Sol Ring', 'Llanowar Elves', 'Forest'], 1),
    ('one Game Changer is Clash', array['Rhystic Study', 'Sol Ring'], 3),
    ('three Game Changers still fit Clash', array['Rhystic Study', 'Smothering Tithe', 'Cyclonic Rift'], 3),
    ('four Game Changers are High-Power', array['Rhystic Study', 'Demonic Tutor', 'Smothering Tithe', 'Cyclonic Rift'], 4),
    ('one fast mana Game Changer is High-Power', array['Mana Vault', 'Rhystic Study'], 4),
    ('seven Game Changers are Unlimited', array['Cyclonic Rift', 'Demonic Tutor', 'Enlightened Tutor', 'Farewell', 'Gamble', 'Humility', 'Intuition'], 5),
    ('four fast mana Game Changers are Unlimited', array['Mana Vault', 'Chrome Mox', 'Mox Opal', 'Ancient Tomb'], 5),
    ('mass land denial is Unlimited', array['Armageddon', 'Forest'], 5),
    ('a split card counts', array['Boom // Bust'], 5),
    ('one extra-turn card stays Battlecruiser', array['Time Warp'], 1),
    ('two extra-turn cards are High-Power', array['Time Warp', 'Temporal Manipulation'], 4),
    ('a two-card combo is High-Power', array['Exquisite Blood', 'Sanguine Bond', 'Swamp'], 4),
    ('a commander stays when its combo goes', array['Basalt Monolith', 'Kinnan, Bonder Prodigy'], 4),
    ('a combo of Game Changers goes once', array['Thassa''s Oracle', 'Demonic Consultation'], 4),
    ('no longer Game Changers', array['Consecrated Sphinx', 'Biorhythm', 'Coalition Victory', 'Panoptic Mirror'], 1),
    ('unbanned, and Game Changers', array['Griselbrand', 'Sylvan Primordial'], 3)
  ) v(name, cards, bracket) loop
    got := public.mm_ranked_record_bracket(jsonb_build_object('setup', jsonb_build_object('seats', jsonb_build_array(
      jsonb_build_object('controller', 'human', 'deck', jsonb_build_object('main',
        (select jsonb_agg(jsonb_build_object('name', n)) from unnest(c.cards) n))),
      jsonb_build_object('controller', 'ai', 'deck', jsonb_build_object('main', '[{"name":"Armageddon"}]'::jsonb))))::text));
    if got <> c.bracket then raise exception '%: % instead of %', c.name, got, c.bracket; end if;
  end loop;
  if public.mm_ranked_record_bracket('{}') <> 1 then raise exception 'an empty record has a bracket'; end if;
end $t$;
