"""Turns a copy of the app into the Mac window: prep.py <copy of the repository>. Never run it on a checkout."""
import os, re, sys

R = sys.argv[1] + '/apps/ios/'
assert not os.path.exists(sys.argv[1] + '/.git'), 'this is a checkout, not a copy'


def change(path, *pairs):
    text = open(path, encoding='utf-8').read()
    for old, new in pairs:
        assert text.count(old) == 1, (path, old[:80], text.count(old))
        text = text.replace(old, new)
    open(path, 'w', encoding='utf-8').write(text)


# This copy must never reach the live server (a new identifier signs up a new guest there): every address of ours points nowhere.
cut = 0
for folder, _, files in os.walk(R + 'MagicMobile'):
    for name in files:
        if name.endswith(('.swift', '.plist')):
            path = os.path.join(folder, name)
            text = open(path, encoding='utf-8').read()
            safe = re.sub(r'[a-z0-9]+\.supabase\.co|magicmobile-relay\.[a-z0-9.]+\.dev', 'server.invalid', text)
            if safe != text:
                open(path, 'w', encoding='utf-8').write(safe)
                cut += 1
assert cut > 0, 'no server address found: look where they moved before this runs'

change(R + 'MagicMobile/VoiceRoom.swift', ('import AgoraRtcKit\n', ''))
start = '        MagicMotion.defaults = MagicMobilePreferences.current\n'
change(R + 'MagicMobile/MagicMobileApp.swift', (start, start + '        MacTour.start()\n'))
p = R + 'project.yml'
text = re.sub(r'  # Voice chat at online.*?exactVersion: [0-9.]+\n', '', open(p).read(), flags=re.S)
open(p, 'w').write(text)
product = '        PRODUCT_NAME: MagicMobile\n'
change(p, ('      - package: AgoraAudio\n        product: RtcBasic\n', ''),
       (product, product + '        SUPPORTS_MACCATALYST: YES\n        DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER: NO\n'),
       ('        CODE_SIGN_ENTITLEMENTS: MagicMobile/MagicMobile.entitlements\n', ''))
text = open(p).read().replace('PRODUCT_BUNDLE_IDENTIFIER: com.calebfeliciano.magicmobile\n', 'PRODUCT_BUNDLE_IDENTIFIER: local.magicmobile.preview\n')
assert 'local.magicmobile.preview' in text
open(p, 'w').write(text)
