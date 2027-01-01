#!/usr/bin/env python3
"""Shares the iOS UI tests out over the Macs of ios-screens.yml: whole classes, the big ones split by test. Prints `shards=<json>`."""
import argparse, json, re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def tests() -> dict:
    found = {}
    for path in sorted((ROOT / 'apps/ios/MagicMobileUITests').glob('*UITests.swift')):
        text = path.read_text()
        names = re.findall(r'^\s*func (test\w+)\(\)', text, re.M)
        kind = re.search(r'class (\w+): XCTestCase', text)
        if kind and names:
            found[kind.group(1)] = names
    return found


def shards(count: int, only: str = '', ref: str = '') -> list:
    found = tests()
    if only:
        kind = only.split('/')[0]
        if kind not in found:
            raise SystemExit(f'No UI test class {kind}')
        names = [n for n in found[kind] if '/' not in only or n in only.split('/')[1].split('+')]
        # ci/screens/looks-ink-arcana photographs those two looks alone, looks-popups only what opens by a touch, looks-ink-pages Ink's pages.
        asked = ref.removeprefix('ci/screens/looks-').split('-') if ref.startswith('ci/screens/looks-') else []
        kinds = [k.capitalize() for k in asked if k in ('boards', 'pages', 'popups', 'sideways', 'touch')]
        looks = [look.capitalize() for look in asked if look.capitalize() not in kinds]
        if asked:
            names = [n for n in names if (not looks or any(n.startswith(f'test{look}') for look in looks)) and (not kinds or n.endswith(tuple(kinds)))]
            if not names:
                raise SystemExit(f'No look in {ref}')
        parts = min(count, len(names))
        return [{'name': f'{kind}-{i + 1}', 'tests': ' '.join(f'{kind}/{n}' for n in names[i::parts])} for i in range(parts)]
    # A tour test walks many pages, so it counts as eight.
    bins = [{'load': 0, 'tests': []} for _ in range(count)]
    for kind, name in sorted(((k, n) for k, v in found.items() for n in v), key=lambda t: (t[0] != 'ScreenTourUITests', t)):
        target = min(bins, key=lambda b: b['load'])
        target['load'] += 8 if kind == 'ScreenTourUITests' else 1
        target['tests'].append(f'{kind}/{name}')
    return [{'name': str(i + 1), 'tests': ' '.join(b['tests'])} for i, b in enumerate(bins) if b['tests']]


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('--shards', type=int, default=5)
    p.add_argument('--only', default='')
    p.add_argument('--ref', default='')
    a = p.parse_args()
    print('shards=' + json.dumps(shards(a.shards, a.only, a.ref)))
