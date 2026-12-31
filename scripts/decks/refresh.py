#!/usr/bin/env python3
"""Rebuilds every deck-builder list from the current catalogue, in one go: run it whenever new cards arrive.

Usage: refresh.py --scryfall oracle-cards-YYYYMMDDhhmmss.jsonl.gz --tags oracle-tags.jsonl.gz --spellbook variants.json.gz

New cards need no hand work: their combos, prices, looks and recommendations all come from these files and the card's own
text, types and stats. Tests on the three apps fail while any list was built from an older catalogue.
"""
import argparse, subprocess, sys, time
from pathlib import Path

here = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser()
    for name in ('scryfall', 'tags', 'spellbook'): parser.add_argument('--' + name, type=Path, required=True)
    files = {name: str(path.resolve(strict=True)) for name, path in vars(parser.parse_args()).items()}
    # One after another: the combos come first because the recommendations read them, and the Mac has 8 GB.
    for script, needs in (('build_deck_data.py', ('scryfall', 'spellbook')), ('build_card_faces.py', ('scryfall',)), ('build_recommendations.py', ('scryfall', 'tags'))):
        start = time.time()
        print(f'{script}:', flush=True)
        subprocess.run([sys.executable, str(here / script), *(part for name in needs for part in ('--' + name, files[name]))], check=True)
        print(f'  {time.time() - start:.0f} s', flush=True)


if __name__ == '__main__':
    main()
