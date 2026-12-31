#!/usr/bin/env python3
"""Builds card-faces.json: what the showcase card look writes on a card that the catalogue doesn't hold, its power and
toughness (or loyalty, or defense) and the artist of the picture the app shows by default.

The picture is Scryfall's own choice of printing for a name (api.scryfall.com/cards/named), and its Oracle Cards bulk file
holds the same choice, so the credit matches the art. A card drawn from a printing the player chose shows as printed.

Usage: build_card_faces.py --scryfall oracle-cards.jsonl.gz
"""
import argparse, gzip, json
from pathlib import Path

from build_deck_data import engine_names, repo, resolver, resources


def stats(face):
    if face.get('power') is not None: return f"{face['power']}/{face['toughness']}"
    return face.get('loyalty') or face.get('defense') or ''


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--scryfall', type=Path, required=True)
    data, names, aliases = engine_names()
    canonical = resolver(names, aliases)
    artists, index, cards = [], {}, {}
    with gzip.open(parser.parse_args().scryfall, 'rt', encoding='utf-8') as f:
        for line in f:
            line = line.strip().rstrip(',')
            if not line.startswith('{'): continue
            card = json.loads(line)
            if card.get('layout') in ('token', 'double_faced_token', 'emblem', 'art_series', 'vanguard', 'scheme', 'planar'): continue
            name = canonical(card['name'])
            if not name or name in cards: continue
            face = (card.get('card_faces') or [card])[0]
            artist = face.get('artist') or card.get('artist') or ''
            if artist not in index: index[artist] = len(artists); artists.append(artist)
            cards[name] = [index[artist], stats(face) or stats(card)]
    out = {'schemaVersion': 1, 'source': 'Scryfall', 'catalogueHash': data['catalogueHash'], 'artists': artists, 'cards': dict(sorted(cards.items()))}
    text = json.dumps(out, ensure_ascii=False, separators=(',', ':'))
    (resources / 'card-faces.json').write_text(text)
    print(f'{len(cards)} of {len(names)} cards, {len(artists)} artists, {len(text) / 1e6:.2f} MB')


if __name__ == '__main__':
    main()
