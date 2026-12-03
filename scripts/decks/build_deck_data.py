#!/usr/bin/env python3
"""Builds the deck builder's offline data from two bulk files, with no lookups at play time.

Inputs (downloaded by hand, kept outside the repo):
- Scryfall's Oracle Cards bulk file (oracle-cards-*.jsonl.gz, one card per line);
- Commander Spellbook's bulk export (variants.json.gz, https://json.commanderspellbook.com/variants.json.gz).

Writes, for the cards the engine can play (apps/ios/MagicMobile/Resources/ondevice-catalogue.json):
- apps/ios/MagicMobile/Resources/deck-combos.json: combos made only of named cards (no "any sac outlet" templates),
  2 to 4 cards, legal in Commander;
- apps/ios/MagicMobile/Resources/card-prices.json: one USD price per card (Scryfall's chosen printing, in cents),
  dated, for deck estimates and the budget filter;
- apps/site/public/card-support.json: how many Commander-legal cards the engine plays, and the ones it doesn't.

Web and Android copy the two resources (apps/web/scripts/prepare_data.py, scripts/android/prepare_assets.py).
Usage: build_deck_data.py --scryfall oracle-cards.jsonl.gz --spellbook variants.json.gz
"""
import argparse, gzip, json, re, unicodedata
from datetime import date
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
resources = repo / 'apps/ios/MagicMobile/Resources'

# Headline results, best first: the flag names the first one a combo makes.
FEATURE_ORDER = [
    'Win the game', 'Each opponent loses the game', 'Infinite damage to opponents', 'Infinite lifeloss for each opponent',
    'Infinite damage', 'Infinite combat damage', 'Infinite combat phases', 'Infinite turns', 'Infinite mill',
    'Infinite mana', 'Infinite colored mana', 'Infinite colorless mana', 'Infinite tokens', 'Infinite creature tokens',
    'Infinite draw triggers', 'Infinite card draw', 'Infinite lifegain', 'Infinite ETB', 'Infinite storm count',
    'Infinite sacrifice triggers', 'Infinite magnitude',
]
MAX_CARDS = 4
MAX_FEATURES = 3
# Combos found in at least this many decks; two-card combos are kept whatever their count (~2 MB in all).
MIN_DECKS = 10


def json_stream(path, key):
    """Yields each item of the top-level array `key` without loading the whole file (the export is ~760 MB)."""
    decoder = json.JSONDecoder()
    with gzip.open(path, 'rt', encoding='utf-8') as f:
        buf = f.read(1 << 20)
        i = buf.index('[', buf.index(f'"{key}"')) + 1
        while True:
            while True:
                while i < len(buf) and buf[i] in ' \n\r\t,':
                    i += 1
                if i < len(buf):
                    break
                more = f.read(1 << 22)
                if not more:
                    return
                buf, i = buf[i:] + more, 0
            if buf[i] == ']':
                return
            try:
                item, j = decoder.raw_decode(buf, i)
            except json.JSONDecodeError:
                more = f.read(1 << 22)
                if not more:
                    raise
                buf, i = buf[i:] + more, 0
                continue
            yield item
            i = j
            if i > (1 << 22):
                buf, i = buf[i:], 0


def engine_names():
    data = json.loads((resources / 'ondevice-catalogue.json').read_bytes())
    names = {row['name'] for row in data['cards']}
    aliases = data.get('nameAliases') or {}
    return data, names, aliases


def fold(name):
    """XMage spells some names without accents (Lorien Revealed); Scryfall and Spellbook keep them."""
    return unicodedata.normalize('NFKD', name).encode('ascii', 'ignore').decode().lower()


def resolver(names, aliases):
    folded = {}
    for name in list(names) + list(aliases):
        folded.setdefault(fold(name), aliases.get(name, name))

    def canonical(name):
        if name in names:
            return name
        if name in aliases:
            return aliases[name]
        front = name.split(' // ')[0]
        if front in names:
            return front
        return folded.get(fold(name)) or folded.get(fold(front))
    return canonical


def build_prices_and_support(scryfall, canonical, catalogue):
    cents, legal, supported, missing, top = {}, 0, 0, [], [0, 0]
    with gzip.open(scryfall, 'rt', encoding='utf-8') as f:
        for line in f:
            line = line.strip().rstrip(',')
            if not line.startswith('{'):
                continue
            card = json.loads(line)
            if card.get('layout') in ('token', 'double_faced_token', 'emblem', 'art_series', 'vanguard', 'scheme', 'planar'):
                continue
            name = canonical(card['name'])
            prices = card.get('prices') or {}
            usd = prices.get('usd') or prices.get('usd_foil') or prices.get('usd_etched')
            basic = 'Basic' in (card.get('type_line') or '')
            if name and usd and not basic:
                cents[name] = min(cents.get(name, 10 ** 9), round(float(usd) * 100))
            if (card.get('legalities') or {}).get('commander') != 'legal':
                continue
            legal += 1
            rank = card.get('edhrec_rank')
            if rank and rank <= 1000:
                top[0] += 1
            if name:
                supported += 1
                if rank and rank <= 1000:
                    top[1] += 1
            else:
                missing.append({'name': card['name'], 'set': (card.get('set') or '').upper(),
                                'released': card.get('released_at') or '', 'type': card.get('type_line') or '',
                                'rank': rank})
    missing.sort(key=lambda m: (m['rank'] is None, m['rank'] or 0, m['name']))
    support = {
        'schemaVersion': 1, 'asOf': date.today().isoformat(), 'upstreamCommit': catalogue['upstreamCommit'],
        'commanderLegal': legal, 'supported': supported, 'top1000': top[0], 'top1000Supported': top[1],
        'missing': missing,
    }
    return cents, support


def build_combos(spellbook, canonical):
    cards, card_index, features, feature_index, combos = [], {}, [], {}, []
    timestamp, kept, seen = None, 0, 0
    rank = {name: i for i, name in enumerate(FEATURE_ORDER)}

    def index_of(table, lookup, value):
        if value not in lookup:
            lookup[value] = len(table)
            table.append(value)
        return lookup[value]

    for variant in json_stream(spellbook, 'variants'):
        seen += 1
        if variant.get('status') != 'OK' or variant.get('spoiler') or variant.get('requires'):
            continue
        if not (variant.get('legalities') or {}).get('commander'):
            continue
        uses = variant.get('uses') or []
        if not 2 <= len(uses) <= MAX_CARDS:
            continue
        names = [canonical(use['card']['name']) for use in uses]
        if any(n is None for n in names) or len(set(names)) != len(names):
            continue
        produced = [p['feature']['name'] for p in variant.get('produces') or []]
        if not produced:
            continue
        decks = variant.get('popularity') or 0
        if decks < MIN_DECKS and len(uses) > 2:
            continue
        produced.sort(key=lambda n: (rank.get(n, len(rank)), n))
        combos.append((decks, [
            variant['id'],
            [index_of(cards, card_index, n) for n in names],
            [index_of(features, feature_index, n) for n in produced[:MAX_FEATURES]],
            variant.get('manaValueNeeded') or 0,
        ]))
        kept += 1
    # Most played first, so a deck's flags come out in a stable, useful order.
    combos.sort(key=lambda c: (-c[0], len(c[1][1]), c[1][0]))
    combos = [c for _, c in combos]
    return {
        'schemaVersion': 1, 'source': 'Commander Spellbook', 'sourceURL': 'https://commanderspellbook.com',
        'builtAt': date.today().isoformat(),
        'fields': ['id', 'cards', 'results', 'manaValue'],
        'cards': cards, 'results': features, 'combos': combos,
    }, seen, kept


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--scryfall', type=Path, required=True)
    parser.add_argument('--spellbook', type=Path, required=True)
    args = parser.parse_args()
    catalogue, names, aliases = engine_names()
    canonical = resolver(names, aliases)
    stamp = re.search(r'(\d{8})', args.scryfall.name)
    as_of = f'{stamp[1][:4]}-{stamp[1][4:6]}-{stamp[1][6:]}' if stamp else date.today().isoformat()

    cents, support = build_prices_and_support(args.scryfall, canonical, catalogue)
    prices = {'schemaVersion': 1, 'source': 'Scryfall', 'currency': 'USD', 'pricesAsOf': as_of,
              'catalogueHash': catalogue['catalogueHash'], 'cents': dict(sorted(cents.items()))}
    (resources / 'card-prices.json').write_text(json.dumps(prices, separators=(',', ':'), ensure_ascii=False))
    site = repo / 'apps/site/public'
    site.mkdir(parents=True, exist_ok=True)
    support['asOf'] = as_of
    (site / 'card-support.json').write_text(json.dumps(support, separators=(',', ':'), ensure_ascii=False))

    combos, seen, kept = build_combos(args.spellbook, canonical)
    combos['catalogueHash'] = catalogue['catalogueHash']
    (resources / 'deck-combos.json').write_text(json.dumps(combos, separators=(',', ':'), ensure_ascii=False))

    print(f'prices: {len(cents)} cards as of {as_of}')
    print(f"support: {support['supported']}/{support['commanderLegal']} Commander-legal "
          f"({support['supported'] / support['commanderLegal']:.1%}); top 1,000: "
          f"{support['top1000Supported']}/{support['top1000']}; missing {len(support['missing'])}")
    print(f'combos: kept {kept} of {seen}, {len(combos["cards"])} cards, {len(combos["results"])} results')


if __name__ == '__main__':
    main()
