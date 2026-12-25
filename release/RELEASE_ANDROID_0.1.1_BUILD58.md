# Android 0.1.1 build 58: Commander Draft and XMage 3094d37

Published December 3, 2026 as the latest public release,
[android-v0.1.1-build.58](https://github.com/ineedsomesleep5/MagicMobile/releases/tag/android-v0.1.1-build.58), from
PR #295 on top of PR #296 (TestFlight 82 from the same source).

## Signed artifact
- **Source:** `claude/engine-release-3094d37` (`f404e9cb`) = `636d582c` + bump, versionCode `2026120302`,
  `RELEASE_BUILD` 58.
- **Native engine:** new, `magicmobile-android.yml` run 47051762801 on `1ea480d9` (the engine sources equal `66b43399`'s;
  only a test changed), identity `sha256:1f19dcfb…af8d`, in
  `~/Documents/MagicMobile-releases/engines/android-build58-engine-1ea480d9`; `verify_native.py` passed.
- **APK SHA-256:** `e9ddc107688c34b2af54654affc565369a9a570dc1f9351f34ae9ba96fa7bcf1` (146283043 bytes), with a copy in
  `~/Documents/MagicMobile-releases/android-58/`. The public download re-hashes the same.

## What changed
The engine update and Commander Draft from TestFlight 82 (`release/RELEASE_0.1.1_BUILD82.md`).

## Verification
- `build_release.sh`; emulator: in-place update from build 57, 6 of 6 device tests. The native Commander game reached
  turn 16 on upstream `3094d37`, catalogue `1434d094…`.
- Screenshots in `~/Documents/MagicMobile-releases/android-58/`: the Play panel's Draft tab and the Commander Draft
  screen.
- **Site:** the download link still points at build 56 until builds 57 and 58 are on Cloudflare R2
  (`downloads.calebfeliciano.com/android/MagicMobile-Android-0.1.1-build58.apk`); then bump `androidReleaseBuild`.
- **Not verified:** a real phone, and a full draft game on Android.
