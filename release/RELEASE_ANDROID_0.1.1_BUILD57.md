# Android 0.1.1 build 57: a smarter deck builder

Published December 3, 2026 as the latest public release,
[android-v0.1.1-build.57](https://github.com/ineedsomesleep5/MagicMobile/releases/tag/android-v0.1.1-build.57), from
PR #296 (TestFlight 81 from the same source).

## Signed artifact
- **Source:** `codex/android-build-57` (`57b6f229`) = `249567b9` + bump, versionCode `2026120301`, `RELEASE_BUILD` 57.
- **Native engine:** unchanged from build 52 (XMage `dac400b`); Commander Draft stays hidden.
- **APK SHA-256:** `d0ac6906a30aa81685d43c25201fb1d28b4dfae10b48feb629b539072defc6e1` (145340219 bytes), with a copy in
  `~/Documents/MagicMobile-releases/android-57/`. The public download re-hashes the same.

## What changed
The deck builder from TestFlight 81 (`release/RELEASE_0.1.1_BUILD81.md`): combos as a plus, deck prices and the Budget
filter, Suggested by need, Choose your commander. Kotlin ports in `core/WebParity.kt`, `studio/DeckData.kt`,
`studio/DeckFill.kt` and `draft/CommanderDraft.kt`, with tests.

## Verification
- `build_release.sh`; emulator: in-place update, 6 of 6 device tests with a native game; screenshots of Home, Decks,
  Edit, Ideas, combos and analysis. `:core` tests.
- **Site:** the download link still points at build 56 until the APK is on Cloudflare R2
  (`downloads.calebfeliciano.com/android/MagicMobile-Android-0.1.1-build57.apk`); then bump `androidReleaseBuild`.
- **Not verified:** a real phone.
