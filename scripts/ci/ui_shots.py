#!/usr/bin/env python3
"""Names the attachments `xcresulttool export attachments` wrote after their tests, as JPEGs small enough to look through."""
import json, re, subprocess, sys
from pathlib import Path


def main(raw: Path, out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    manifest = raw / 'manifest.json'
    if not manifest.is_file():
        print('No attachments')
        return
    count = 0
    for test in json.loads(manifest.read_text()):
        name = test.get('testIdentifier', 'test').split('/')[-1].replace('()', '')
        for item in test.get('attachments', []):
            source = raw / item['exportedFileName']
            if source.suffix.lower() not in ('.png', '.jpg', '.jpeg', '.heic') or not source.is_file():
                continue
            label = re.sub(r'_\d+_[0-9A-F-]{36}', '', item.get('suggestedHumanReadableName', source.name)).rsplit('.', 1)[0]
            target = out / (re.sub(r'[^A-Za-z0-9 ._-]', '', f'{name} - {label}')[:120].strip() + '.jpg')
            if target.exists():
                target = target.with_name(f'{target.stem} {count}.jpg')
            subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '70', '-Z', '1400', str(source), '--out', str(target)],
                           check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            count += 1
    print(count, 'pictures')


if __name__ == '__main__':
    main(Path(sys.argv[1]), Path(sys.argv[2]))
