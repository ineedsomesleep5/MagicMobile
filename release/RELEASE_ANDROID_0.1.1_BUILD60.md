# Android 0.1.1 build 60: XMage 0ca4e5bd, 76 Star Trek cards

Published December 29, 2026 as the latest public release,
[android-v0.1.1-build.60](https://github.com/ineedsomesleep5/MagicMobile/releases/tag/android-v0.1.1-build.60), from
PR #302 (TestFlight 85 from the same source).

## Signed artifact
- **Source:** `claude/engine-0ca4e5bd` (`1d2e08aa`), versionCode `2026122901`, `RELEASE_BUILD` 60.
- **Native engine:** `magicmobile-android.yml` run 52583125749 on `49234442`, identity `sha256:6e7460a3…b62c`, in
  `~/Documents/MagicMobile-releases/engines/android-build60-engine-49234442`.
- **APK SHA-256:** `4349834c16e70cf772c72eede87f15e7d3964ca4b9a27cf0b32136b6bc4b3d79` (146726371 bytes), with a copy in
  `~/Documents/MagicMobile-releases/android-60/`. The public download re-hashes the same.

## What changed
The engine update from TestFlight 85 (`release/RELEASE_0.1.1_BUILD85.md`).

## Verification
- Emulator: in-place update from versionCode 2026122801, 6 of 6 device tests, the app opens to Home. The native Commander
  game reached turn 13 on upstream `0ca4e5bd`, catalogue `93fda4b2…`.
- **Site:** the download link still points at build 56 until a newer APK is on Cloudflare R2
  (`downloads.calebfeliciano.com/android/MagicMobile-Android-0.1.1-build60.apk`); then bump `androidReleaseBuild`.
- **Not verified:** a real phone.
