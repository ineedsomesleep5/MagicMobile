#!/usr/bin/env python3
"""Builds commander-brackets.json: the data every app uses to place a deck in a Commander bracket.

The rules are Wizards' Commander Brackets update of December 14, 2026
(https://magic.wizards.com/en/news/announcements/commander-brackets-beta-update-december-14-2026):

  1 Exhibition, 2 Battlecruiser: no Game Changers, no two-card combos, no mass land denial, one extra-turn card at most.
  3 Clash: the same, with up to three Game Changers, none of them fast mana.
  4 High-Power: up to six Game Changers, three of them fast mana; no mass land denial.
  5 Unlimited: anything legal (cEDH included).

What a decklist alone can show is checked; intent (1 vs 2, 4 vs 5) is the player's call. A name missing from the bundled
XMage catalogue is dropped with a note. Extra-turn cards come from the catalogue's own rules text.

Usage: build_bracket_rules.py [repo]         writes apps/ios/MagicMobile/Resources/commander-brackets.json
       build_bracket_rules.py [repo] --sql   prints the same lists as inserts for the ranked server's tables
"""
import json, re, sys
from pathlib import Path

# Permanent Fast Mana, one of the five kinds of Game Changer: never in Bracket 3, three at most in Bracket 4.
FAST_MANA = [
    "Ancient Tomb", "Chrome Mox", "Gaea's Cradle", "Gemstone Caverns", "Grim Monolith", "Lion's Eye Diamond", "Mana Vault",
    "Mishra's Workshop", "Mox Amber", "Mox Diamond", "Mox Opal", "Serra's Sanctum",
]

GAME_CHANGERS = FAST_MANA + [
    # Colorless
    "The One Ring",
    # White
    "Drannith Magistrate", "Enlightened Tutor", "Farewell", "Humility", "Smothering Tithe", "Teferi's Protection",
    # Blue
    "Cyclonic Rift", "Displacer Kitten", "Force of Will", "Fierce Guardianship", "Gifts Ungiven", "Intuition", "Mana Drain",
    "Mystical Tutor", "Narset, Parter of Veils", "Rhystic Study", "Thassa's Oracle",
    # Black
    "Ad Nauseam", "Bolas's Citadel", "Braids, Cabal Minion", "Demonic Consultation", "Demonic Tutor", "Entomb", "Griselbrand",
    "Imperial Seal", "Necropotence", "Opposition Agent", "Orcish Bowmasters", "Tainted Pact", "Tergrid, God of Fright",
    "Vampiric Tutor",
    # Red
    "Gamble", "Jeska's Will", "Underworld Breach",
    # Green
    "Crop Rotation", "Natural Order", "Seedborn Muse", "Survival of the Fittest", "Sylvan Primordial", "Worldly Tutor",
    # Multicolored
    "Aura Shards", "Grand Arbiter Augustin IV", "Notion Thief",
    # Lands
    "Field of the Dead", "Glacial Chasm", "The Tabernacle at Pendrell Vale",
]

# What each bracket allows; None is no limit.
BRACKETS = [
    {"level": 1, "name": "Exhibition", "maxGameChangers": 0, "maxFastMana": 0, "maxExtraTurns": 1, "combos": False, "massLandDenial": False},
    {"level": 2, "name": "Battlecruiser", "maxGameChangers": 0, "maxFastMana": 0, "maxExtraTurns": 1, "combos": False, "massLandDenial": False},
    {"level": 3, "name": "Clash", "maxGameChangers": 3, "maxFastMana": 0, "maxExtraTurns": 1, "combos": False, "massLandDenial": False},
    {"level": 4, "name": "High-Power", "maxGameChangers": 6, "maxFastMana": 3, "maxExtraTurns": None, "combos": True, "massLandDenial": False},
    {"level": 5, "name": "Unlimited", "maxGameChangers": None, "maxFastMana": None, "maxExtraTurns": None, "combos": True, "massLandDenial": True},
]

# Cards that destroy, exile or bounce most lands, keep them tapped, or change the mana four or more
# lands make, without replacing them.
MASS_LAND_DENIAL = [
    "Armageddon", "Ravages of War", "Catastrophe", "Decree of Annihilation", "Jokulhaups", "Obliterate", "Ruination",
    "Wildfire", "Destructive Force", "Sunder", "Impending Disaster", "Devastation", "Global Ruin", "Cataclysm",
    "Winter Orb", "Static Orb", "Rising Waters", "Hokori, Dust Drinker", "Back to Basics", "Blood Moon",
    "Magus of the Moon", "Contamination", "Epicenter", "Keldon Firebombers", "Upheaval", "Worldfire", "Apocalypse",
    "Myojin of Infinite Rage", "Burning of Xinye", "Thoughts of Ruin", "Desolation Angel", "Tectonic Break",
    "Stasis", "Mana Vortex", "Ravages of War", "Boom // Bust", "Death Cloud", "Wake of Destruction",
]

# Well-known two-card infinite or game-winning combos: Bracket 4 and up.
COMBOS = [
    ("Thassa's Oracle", "Demonic Consultation"), ("Thassa's Oracle", "Tainted Pact"),
    ("Laboratory Maniac", "Demonic Consultation"), ("Jace, Wielder of Mysteries", "Demonic Consultation"),
    ("Isochron Scepter", "Dramatic Reversal"), ("Kiki-Jiki, Mirror Breaker", "Zealous Conscripts"),
    ("Kiki-Jiki, Mirror Breaker", "Pestermite"), ("Kiki-Jiki, Mirror Breaker", "Deceiver Exarch"),
    ("Kiki-Jiki, Mirror Breaker", "Restoration Angel"), ("Kiki-Jiki, Mirror Breaker", "Felidar Guardian"),
    ("Splinter Twin", "Pestermite"), ("Splinter Twin", "Deceiver Exarch"),
    ("Exquisite Blood", "Sanguine Bond"), ("Exquisite Blood", "Vito, Thorn of the Dusk Rose"),
    ("Heliod, Sun-Crowned", "Walking Ballista"), ("Mikaeus, the Unhallowed", "Triskelion"),
    ("Mikaeus, the Unhallowed", "Walking Ballista"), ("Devoted Druid", "Vizier of Remedies"),
    ("Basalt Monolith", "Rings of Brighthearth"), ("Power Artifact", "Grim Monolith"),
    ("Power Artifact", "Basalt Monolith"), ("Dualcaster Mage", "Twinflame"), ("Dualcaster Mage", "Heat Shimmer"),
    ("Niv-Mizzet, Parun", "Curiosity"), ("Niv-Mizzet, the Firemind", "Curiosity"),
    ("Worldgorger Dragon", "Animate Dead"), ("Worldgorger Dragon", "Necromancy"), ("Worldgorger Dragon", "Dance of the Dead"),
    ("Food Chain", "Squee, the Immortal"), ("Food Chain", "Eternal Scourge"), ("Food Chain", "Misthollow Griffin"),
    ("Bloodchief Ascension", "Mindcrank"), ("Sword of the Meek", "Thopter Foundry"), ("Painter's Servant", "Grindstone"),
    ("Pili-Pala", "Grand Architect"), ("Kinnan, Bonder Prodigy", "Basalt Monolith"), ("Godo, Bandit Warlord", "Helm of the Host"),
    ("Saheeli Rai", "Felidar Guardian"), ("Sage of Hours", "Ezuri, Claw of Progress"), ("Cephalid Illusionist", "Shuko"),
    ("Cephalid Illusionist", "Nomads en-Kor"), ("Peregrine Drake", "Deadeye Navigator"), ("Palinchron", "Deadeye Navigator"),
    ("Temur Sabertooth", "Palinchron"), ("Auriok Salvagers", "Lion's Eye Diamond"), ("Underworld Breach", "Brain Freeze"),
    ("Doomsday", "Thassa's Oracle"), ("Hermit Druid", "Thassa's Oracle"), ("Leonin Relic-Warder", "Animation Module"),
    ("Sanguine Bond", "Exquisite Blood"),
]
EXTRA_TURN = re.compile(r"\btakes? (?:an|two) extra turns?\b", re.I)


def sql(rules):
    """ranked_bracket_cards and ranked_bracket_combos (supabase/migrations/20261230120000_bracket_update.sql)."""
    quote = lambda text: "'" + text.replace("'", "''") + "'"
    fast = set(rules["fastMana"])
    kinds = [("game_changer", [n for n in rules["gameChangers"] if n not in fast]), ("fast_mana", rules["fastMana"]),
             ("mass_land_denial", rules["massLandDenial"]), ("extra_turn", rules["extraTurns"])]
    cards = ",\n".join(f"  ({quote(n)}, '{kind}')" for kind, names in kinds for n in names)
    combos = ",\n".join(f"  (array[{', '.join(map(quote, c))}])" for c in rules["combos"])
    print(f"insert into public.ranked_bracket_cards (name, kind) values\n{cards};\n"
          f"insert into public.ranked_bracket_combos (cards) values\n{combos};")


def main():
    args = [a for a in sys.argv[1:] if a != "--sql"]
    repo = Path(args[0]) if args else Path(__file__).resolve().parents[2]
    catalogue = json.loads((repo / "apps/ios/MagicMobile/Resources/ondevice-catalogue.json").read_text())
    meta = catalogue["cardMetadata"]
    known = {card["name"] for card in catalogue["cards"]}

    def check(names, label):
        missing = sorted({n for n in names if n not in known})
        return [f"{label}: {n}" for n in missing]

    unique = lambda names: sorted(set(names))
    problems = check(GAME_CHANGERS, "game changer") + check(MASS_LAND_DENIAL, "mass land denial")
    combos, seen = [], set()
    for pair in COMBOS:
        key = tuple(sorted(pair))
        if key in seen: continue
        seen.add(key)
        problems += check(pair, "combo")
        if all(n in known for n in pair):
            combos.append(list(key))
    # A card missing from this XMage build can never be in a deck the app plays; drop it, but say so.
    for line in problems: print("not in this catalogue, skipped:", line, file=sys.stderr)
    extra_turns = sorted(n for n, m in meta.items() if n in known and EXTRA_TURN.search(m.get("oracleText") or ""))
    out = {
        "schemaVersion": 2,
        "rulesDate": "2026-12-14",
        "catalogueHash": catalogue["catalogueHash"],
        "brackets": BRACKETS,
        "fastMana": unique(n for n in FAST_MANA if n in known),
        "gameChangers": unique(n for n in GAME_CHANGERS if n in known),
        "massLandDenial": unique(n for n in MASS_LAND_DENIAL if n in known),
        "extraTurns": extra_turns,
        "combos": sorted(combos),
    }
    if "--sql" in sys.argv: return sql(out)
    target = repo / "apps/ios/MagicMobile/Resources/commander-brackets.json"
    target.write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
    print(f"wrote {target.relative_to(repo)}: {len(out['gameChangers'])} game changers, "
          f"{len(out['massLandDenial'])} mass land denial, {len(extra_turns)} extra turns, {len(combos)} combos")


if __name__ == "__main__":
    main()
