#!/usr/bin/env python3
"""Builds ai-decks.json: the AI opponents' decks for Quick Match and Ranked, one pool per bracket.

Each deck starts from EDHREC's average deck for a commander at that bracket (Exhibition to High-Power). Commanders were picked for what the XMage AI plays well: proactive creature
decks rather than stax, storm or stack tricks. Cards this XMage build doesn't have are dropped and
the gap is refilled from the same commander's other brackets, then with basic lands. A deck is then
checked against commander-brackets.json: a card that would push it above its bracket is swapped
out the same way, so every deck's computed bracket is at most its label.

Usage: build_ai_decks.py [repo] [--offline] [--rebuild]   (EDHREC pages are cached in scripts/ranked/.edhrec-cache;
       decks already in ai-decks.json are kept unless --rebuild)
"""
import json, re, sys, time, urllib.request
from pathlib import Path

COMMANDERS = [
    # slug, commander, colors, deck names per bracket, subtitle
    ("krenko-mob-boss", "Krenko, Mob Boss", "R",
     {1: "Goblin Rabble", 2: "Goblin Mob", 3: "Goblin Warband", 4: "Goblin Horde"}, "Mono-red goblin swarm"),
    ("gishath-suns-avatar", "Gishath, Sun's Avatar", "RGW",
     {1: "Dinosaur Stampede", 2: "Sun's Avatar", 3: "Primal Thunder", 4: "Apex Predators"}, "Naya dinosaurs"),
    ("lathril-blade-of-the-elves", "Lathril, Blade of the Elves", "BG",
     {1: "Elven Patrol", 2: "Elven Blades", 3: "Elf Court", 4: "Elven Empire"}, "Golgari elves"),
    ("edgar-markov", "Edgar Markov", "RWB",
     {2: "Blood Court", 3: "Vampire Lords", 4: "Eternal Night"}, "Mardu vampires"),
    ("the-ur-dragon", "The Ur-Dragon", "WUBRG",
     {2: "Dragon Hoard", 3: "Dragonstorm", 4: "Elder Dragons"}, "Five-color dragons"),
    ("wilhelt-the-rotcleaver", "Wilhelt, the Rotcleaver", "UB",
     {2: "Rotting Dead", 3: "Zombie Tide", 4: "Necropolis"}, "Dimir zombies"),
    # Added 2026-10-24 to widen the Power range (docs/DECK_POWER.md): stronger decks for Diamond and Mythic,
    # gentler ones for Bronze (plans the AI plays weakly with one opponent).
    ("kaalia-of-the-vast", "Kaalia of the Vast", "RWB", {2: "Vast Court", 4: "Vast Host"}, "Mardu angels, demons and dragons"),
    ("winota-joiner-of-forces", "Winota, Joiner of Forces", "RW", {4: "Joined Forces"}, "Boros humans"),
    # The First Sliver (added 2026-10-24) was dropped 2026-10-25: the weakest deck at skill 3, without mistakes and at
    # skill 5 (docs/cloud/reports/power-2.md).
    ("miirym-sentinel-wyrm", "Miirym, Sentinel Wyrm", "GUR", {2: "Wyrm Nest", 4: "Wyrm Hoard"}, "Temur dragons"),
    ("marisi-breaker-of-the-coil", "Marisi, Breaker of the Coil", "RGW", {1: "Coil Brawl", 2: "Coil Riot"}, "Naya goad"),
    ("kynaios-and-tiro-of-meletis", "Kynaios and Tiro of Meletis", "RGWU", {1: "Island Feast"}, "Four-color group hug"),
    ("tormod-the-desecrator", "Tormod, the Desecrator", "B", {2: "Desecrated Crypt"}, "Mono-black graveyard"),
    # Added 2026-10-25 for about five decks per rank (docs/DECK_POWER.md).
    ("tiamat", "Tiamat", "WUBRG", {2: "Chromatic Brood"}, "Five-color dragons"),
    ("lathliss-dragon-queen", "Lathliss, Dragon Queen", "R", {2: "Queen's Clutch"}, "Mono-red dragons"),
    ("old-gnawbone", "Old Gnawbone", "G", {2: "Gnawbone's Hoard"}, "Mono-green stompy"),
    ("phelddagrif", "Phelddagrif", "GWU", {2: "Hippo Diplomacy"}, "Bant group hug"),
    ("zedruu-the-greathearted", "Zedruu the Greathearted", "RWU", {2: "Generous Gifts"}, "Jeskai donate"),
    ("karador-ghost-chieftain", "Karador, Ghost Chieftain", "WBG", {2: "Ghost Council"}, "Abzan graveyard"),
    ("meren-of-clan-nel-toth", "Meren of Clan Nel Toth", "BG", {1: "Nel Toth Wake", 2: "Nel Toth Rites"}, "Golgari graveyard"),
    # Added 2026-10-25 for Silver (Power 4-5): ground tribal decks with little evasion (docs/DECK_POWER.md).
    ("kumena-tyrant-of-orazca", "Kumena, Tyrant of Orazca", "GU", {2: "Orazca Tide"}, "Simic merfolk"),
    ("hakbal-of-the-surging-soul", "Hakbal of the Surging Soul", "GU", {2: "Surging Soul"}, "Simic merfolk explore"),
    ("marrow-gnawer", "Marrow-Gnawer", "B", {2: "Rat Pack"}, "Mono-black rats"),
    ("arahbo-roar-of-the-world", "Arahbo, Roar of the World", "GW", {2: "Pride of Arahbo"}, "Selesnya cats"),
    ("syr-gwyn-hero-of-ashvale", "Syr Gwyn, Hero of Ashvale", "RWB", {2: "Ashvale Knights"}, "Mardu knights and equipment"),
    # Added 2026-10-29 so Platinum, Diamond and Mythic stop meeting the same dragon and token decks (Caleb): other plans
    # that still work with one opponent (Y'shtola was left out for that). Core aims at Platinum, Upgraded at Diamond,
    # Optimized at Mythic; games set the real Power.
    ("teysa-karlov", "Teysa Karlov", "WB", {2: "Karlov Estate"}, "Orzhov sacrifice"),
    ("arcades-the-strategist", "Arcades, the Strategist", "GWU", {2: "Wall of Arcades"}, "Bant walls that attack"),
    ("isshin-two-heavens-as-one", "Isshin, Two Heavens as One", "RWB", {2: "Two Heavens"}, "Mardu attack triggers"),
    ("sythis-harvests-hand", "Sythis, Harvest's Hand", "GW", {2: "Harvest Grove"}, "Selesnya enchantments"),
    ("lord-windgrace", "Lord Windgrace", "BRG", {2: "Windgrace Lands"}, "Jund lands"),
    ("kinnan-bonder-prodigy", "Kinnan, Bonder Prodigy", "GU", {3: "Bonder's Bounty", 4: "Prodigy's Engine"}, "Simic big mana"),
    ("atraxa-praetors-voice", "Atraxa, Praetors' Voice", "WUBG", {3: "Praetors' Voice"}, "Four-color counters"),
    ("muldrotha-the-gravetide", "Muldrotha, the Gravetide", "BGU", {3: "Gravetide"}, "Sultai graveyard"),
    ("rafiq-of-the-many", "Rafiq of the Many", "GWU", {3: "The Many"}, "Bant exalted champion"),
    ("prosper-tome-bound", "Prosper, Tome-Bound", "BR", {3: "Tome-Bound"}, "Rakdos exile and treasure"),
    ("korvold-fae-cursed-king", "Korvold, Fae-Cursed King", "BRG", {4: "Fae-Cursed Court"}, "Jund sacrifice"),
    ("omnath-locus-of-creation", "Omnath, Locus of Creation", "WURG", {4: "Locus of Creation"}, "Four-color landfall"),
    ("tergrid-god-of-fright", "Tergrid, God of Fright", "B", {4: "God of Fright"}, "Mono-black theft"),
]
VARIANTS = {1: "exhibition", 2: "core", 3: "upgraded", 4: "optimized"}
BASICS = {"W": "Plains", "U": "Island", "B": "Swamp", "R": "Mountain", "G": "Forest"}


def fetch(cache: Path, slug: str, variant: str, offline: bool):
    path = cache / f"{slug}-{variant}.json"
    if not path.exists():
        if offline: raise SystemExit(f"missing cached EDHREC page {path.name}")
        url = f"https://json.edhrec.com/pages/average-decks/{slug}/{variant}.json"
        request = urllib.request.Request(url, headers={"User-Agent": "MagicMobile deck builder (one-off)"})
        with urllib.request.urlopen(request, timeout=30) as response: path.write_bytes(response.read())
        time.sleep(0.6)
    deck = json.loads(path.read_text())["deck"]
    cards = []
    for group in deck["cards"].values():
        for name, quantity in group: cards.append((name, int(quantity)))
    return deck["commander"][0], cards


class Rules:
    """commander-brackets.json's rules on a list of card names, as CommanderBrackets.swift applies them."""
    def __init__(self, data):
        self.rows = {row["level"]: row for row in data["brackets"]}
        self.gc, self.fast, self.mld, self.turns = (set(data[k]) for k in ("gameChangers", "fastMana", "massLandDenial", "extraTurns"))
        self.combos = [set(c) for c in data["combos"]]

    def offenders(self, names, bracket, commander=None):
        """Cards to swap out so the deck fits `bracket` (never the commander)."""
        names = set(names) | {n.split(" // ")[0] for n in names}; row = self.rows[bracket]; out = set()
        def trim(cards, most):
            left = sorted(cards - out)
            if most is not None and len(left) > most:
                out.update([c for c in left if c != commander][most - len(left):])
        if not row["massLandDenial"]: trim(names & self.mld, 0)
        trim(names & self.fast, row["maxFastMana"])
        if not row["combos"]:
            for combo in self.combos:
                if combo <= names and not combo & out: out.add([c for c in sorted(combo) if c != commander][-1])
        trim(names & self.gc, row["maxGameChangers"])
        trim(names & self.turns, row["maxExtraTurns"])
        return out

    def bracket(self, names):
        """The lowest bracket the list allows (Battlecruiser at least)."""
        return next(level for level in (2, 3, 4, 5) if not self.offenders(names, level))


def build(repo: Path, commanders, offline: bool):
    """The decks for these commanders, one per listed bracket (main writes them; deck_power.py rates candidates)."""
    cache = repo / "scripts/ranked/.edhrec-cache"; cache.mkdir(exist_ok=True)
    catalogue = json.loads((repo / "apps/ios/MagicMobile/Resources/ondevice-catalogue.json").read_text())
    meta = catalogue["cardMetadata"]; known = {c["name"] for c in catalogue["cards"]}
    aliases = catalogue.get("nameAliases") or {}
    rules = Rules(json.loads((repo / "apps/ios/MagicMobile/Resources/commander-brackets.json").read_text()))

    def canonical(name):
        if name in known: return name
        if name in aliases: return aliases[name]
        front = name.split(" // ")[0]
        return front if front in known else None

    decks = []
    for slug, commander, colors, names, subtitle in commanders:
        identity = set(colors)
        assert canonical(commander) == commander, f"commander missing: {commander}"
        pages = {b: fetch(cache, slug, VARIANTS[b], offline) for b in names}
        # Fallback pool: every card any of this commander's brackets plays, most-played first.
        votes = {}
        for _, cards in pages.values():
            for name, _q in cards:
                c = canonical(name)
                if c and c not in BASICS.values() and c != commander: votes[c] = votes.get(c, 0) + 1

        def legal(card):
            m = meta.get(card) or {}
            return set(m.get("colorIdentity") or []) <= identity

        for bracket, name in names.items():
            page_commander, cards = pages[bracket]
            assert canonical(page_commander) == commander, (page_commander, commander)
            dropped = []
            singles, basics = [], {}
            for raw, quantity in cards:
                card = canonical(raw)
                if card == commander: continue
                if card is None or not legal(card): dropped.append(raw); continue
                if card in BASICS.values(): basics[card] = basics.get(card, 0) + quantity
                elif card not in singles: singles.append(card)
            # Swap out anything above this bracket, then refill from the fallback pool.
            for _ in range(6):
                bad = rules.offenders(singles + [commander], bracket, commander)
                if not bad: break
                singles = [c for c in singles if c not in bad]
                for candidate in sorted(votes, key=lambda c: (-votes[c], c)):
                    if len(singles) + sum(basics.values()) >= 99: break
                    if candidate in singles or candidate in bad or not legal(candidate): continue
                    if rules.bracket(singles + [commander, candidate]) > max(2, bracket): continue
                    singles.append(candidate)
            for candidate in sorted(votes, key=lambda c: (-votes[c], c)):
                if len(singles) + sum(basics.values()) >= 99: break
                if candidate in singles or not legal(candidate): continue
                if rules.bracket(singles + [commander, candidate]) > max(2, bracket): continue
                singles.append(candidate)
            # Basic lands make up the rest, split over the deck's colors.
            spread = [BASICS[c] for c in colors]
            i = 0
            while len(singles) + sum(basics.values()) < 99:
                land = spread[i % len(spread)]; basics[land] = basics.get(land, 0) + 1; i += 1
            while len(singles) + sum(basics.values()) > 99:
                land = max(basics, key=basics.get); basics[land] -= 1
                if basics[land] == 0: del basics[land]
            computed = rules.bracket(singles + [commander])
            # Bracket 1 differs from 2 by intent only: the list check stops at 2.
            assert computed <= max(2, bracket), (name, computed, bracket)
            entries = [{"name": commander, "quantity": 1, "section": "commander"}]
            entries += [{"name": c, "quantity": 1, "section": "deck"} for c in sorted(singles)]
            entries += [{"name": b, "quantity": q, "section": "deck"} for b, q in sorted(basics.items())]
            assert sum(e["quantity"] for e in entries) == 100
            decks.append({"id": f"ai-{slug}-{VARIANTS[bracket]}", "name": name, "subtitle": subtitle,
                          "colors": colors, "commander": commander, "bracket": bracket,
                          "computedBracket": computed, "entries": entries})
            print(f"{name:20} B{bracket} (computed {computed})  dropped {len(dropped)}: {', '.join(dropped[:6])}")
    return decks, catalogue


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    offline = "--offline" in sys.argv
    repo = Path(args[0]) if args else Path(__file__).resolve().parents[2]
    target = repo / "apps/ios/MagicMobile/Resources/ai-decks.json"
    previous = json.loads(target.read_text()) if target.exists() else {}
    # Decks already shipped stay exactly as they are (EDHREC's averages drift); --rebuild builds every deck again.
    kept = [] if "--rebuild" in sys.argv else previous.get("decks", [])
    # Except their bracket: new bracket rules can lift a list above its old one.
    rules = Rules(json.loads((repo / "apps/ios/MagicMobile/Resources/commander-brackets.json").read_text()))
    for deck in kept:
        deck["computedBracket"] = rules.bracket([e["name"] for e in deck["entries"]])
        deck["bracket"] = max(deck["bracket"], deck["computedBracket"]) if deck["computedBracket"] > 2 else deck["bracket"]
    have = {d["id"] for d in kept}
    missing = [c for c in COMMANDERS if any(f"ai-{c[0]}-{VARIANTS[b]}" not in have for b in c[3])]
    built, catalogue = build(repo, missing, offline)
    decks = kept + [d for d in built if d["id"] not in have]
    out = {"schemaVersion": 1, "revision": previous.get("revision", 1),  # publish_ai_decks.py owns the revision
           "source": "EDHREC average decks by bracket, fetched 2026-10-04 (first six commanders), 2026-10-24 and 2026-10-25, 2026-10-29 (the last thirteen commanders), limited to this XMage catalogue",
           "catalogueHash": catalogue["catalogueHash"], "decks": decks}
    if "power" in previous:
        out["power"] = previous["power"]  # deck_power.py rate --write owns it
    target.write_text(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
    print(f"wrote {target.relative_to(repo)}: {len(decks)} decks")


if __name__ == "__main__":
    main()
