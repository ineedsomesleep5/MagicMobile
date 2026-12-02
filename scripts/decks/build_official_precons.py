#!/usr/bin/env python3
"""Builds official-precons.json: Wizards' Commander precons that this XMage build can play, as decks a player picks.

Source: MTGJSON's deck files (https://mtgjson.com/api/v5/decks/<file>.json.gz, listed in DeckList.json, set names from
SetList.json), downloaded once into a folder:

    build_official_precons.py <mtgjson-folder> [repo]

The folder holds DeckList.json, SetList.json and decks/<fileName>.json.gz. A deck is kept when it has one commander,
comes to 100 cards and every card is in the pinned catalogue (ondevice-catalogue.json names and aliases); the rest are
listed as skipped with why. Collector's editions repeat their deck and are left out. Each deck's bracket is the lowest
commander-brackets.json allows (at least Core). Writes apps/ios/MagicMobile/Resources/official-precons.json; the web
copies it (apps/web/scripts/prepare_data.py) and the website builds a page for each (apps/site/scripts/build-decks.mjs).
These are players' decks only: the AI opponents stay the precons and bracket decks it was tuned with.
"""
import gzip, json, re, sys, unicodedata
from pathlib import Path

folder = Path(sys.argv[1])
repo = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parents[2]
resources = repo / 'apps/ios/MagicMobile/Resources'

catalogue = json.loads((resources / 'ondevice-catalogue.json').read_bytes())
aliases = catalogue.get('nameAliases') or {}
names = {row['name'] for row in catalogue['cards']}
rules = json.loads((resources / 'commander-brackets.json').read_bytes())
changers, denial, turns = set(rules['gameChangers']), set(rules['massLandDenial']), set(rules['extraTurns'])
combos = [(set(c['cards']), c['early']) for c in rules['combos']]
sets = {s['code']: s['name'] for s in json.loads((folder / 'SetList.json').read_bytes())['data']}
listed = [d for d in json.loads((folder / 'DeckList.json').read_bytes())['data']
          if d['type'] == 'Commander Deck' and 'Collector' not in d['name']]

def playable(name):
    """The catalogue's name for a card, or None: split and double-faced cards may be known by their front face."""
    plain = lambda text: unicodedata.normalize('NFKD', text).encode('ascii', 'ignore').decode()
    for candidate in (name, name.split(' // ')[0], plain(name), plain(name.split(' // ')[0])):
        if candidate in names:
            return candidate
        if candidate in aliases:
            return aliases[candidate]
    return None

def bracket(names):
    gc = len(names & changers)
    b = 4 if gc > 3 else 3 if gc else 2
    if names & denial or len(names & turns) >= rules['chainedExtraTurns'] or any(c <= names and early for c, early in combos):
        b = 4
    elif any(c <= names for c, _ in combos):
        b = max(b, 3)
    return b

def slug(text):
    return re.sub(r'[^a-z0-9]+', '-', text.lower()).strip('-')

decks, skipped, ids = [], [], set()
for item in sorted(listed, key=lambda d: (d['releaseDate'], d['name']), reverse=True):
    path = folder / 'decks' / f"{item['fileName']}.json.gz"
    if not path.exists():
        skipped.append((item['name'], 'not downloaded'))
        continue
    deck = json.load(gzip.open(path))['data']
    commanders = deck.get('commander') or []
    if len(commanders) != 1:
        skipped.append((item['name'], f'{len(commanders)} commanders'))
        continue
    cards = [(c['name'], c['count']) for c in deck['mainBoard']]
    total = commanders[0]['count'] + sum(n for _, n in cards)
    if total != 100:
        skipped.append((item['name'], f'{total} cards'))
        continue
    missing = sorted({name for name, _ in cards + [(commanders[0]['name'], 1)] if playable(name) is None})
    if missing:
        skipped.append((item['name'], 'not in XMage: ' + ', '.join(missing[:4]) + (' …' if len(missing) > 4 else '')))
        continue
    commander = playable(commanders[0]['name'])
    merged = {}
    for name, count in cards:
        merged[playable(name)] = merged.get(playable(name), 0) + count
    ident = slug(f"{item['name']} {item['code']}")
    if ident in ids:
        skipped.append((item['name'], 'duplicate'))
        continue
    ids.add(ident)
    colours = ''.join(c for c in 'WUBRG' if c in commanders[0].get('colorIdentity', []))
    decks.append({
        'id': ident, 'name': item['name'], 'subtitle': f"{sets.get(item['code'], item['code'])}, {item['releaseDate'][:4]}",
        'colors': colours, 'commander': commander, 'set': item['code'], 'released': item['releaseDate'],
        'bracket': bracket(set(merged) | {commander}),
        'entries': [{'name': commander, 'quantity': 1, 'section': 'commanders'}]
                   + [{'name': n, 'quantity': q, 'section': 'deck'} for n, q in sorted(merged.items())],
    })

out = resources / 'official-precons.json'
out.write_text(json.dumps({'schemaVersion': 1, 'source': 'MTGJSON', 'catalogueHash': catalogue['catalogueHash'], 'decks': decks},
                          ensure_ascii=False, separators=(',', ':')) + '\n')
print(f'{len(decks)} precons kept, {len(skipped)} skipped -> {out}')
for name, why in skipped:
    print(f'  skipped {name}: {why}')
