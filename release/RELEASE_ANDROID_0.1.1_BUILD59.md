# Android 0.1.1 build 59: XMage 33eab47

Published December 28, 2026 as the latest public release,
[android-v0.1.1-build.59](https://github.com/ineedsomesleep5/MagicMobile/releases/tag/android-v0.1.1-build.59), from
PR #300 (TestFlight 84 from the same source).

## Signed artifact
- **Source:** `claude/engine-33eab47` (`e87f5369`), versionCode `2026122801`, `RELEASE_BUILD` 59.
- **Native engine:** `magicmobile-android.yml` run 51720806170 on `f47f4a37`, identity `sha256:0bfe5b8f…af38`, in
  `~/Documents/MagicMobile-releases/engines/android-build59-engine-f47f4a37`.
- **APK SHA-256:** `c0e3baafa874c18c97bd3d4c6e1385efa048925c920bb4f3f91d049dffc7e387` (146499063 bytes), with a copy in
  `~/Documents/MagicMobile-releases/android-59/`. The public download re-hashes the same.

## What changed
The engine update from TestFlight 84 (`release/RELEASE_0.1.1_BUILD84.md`).

## Verification
- Emulator: in-place update from versionCode 2026120302, 6 of 6 device tests, the app opens to Home. The native Commander
  game reached turn 16 on upstream `33eab47`, catalogue `b5410628…`.
- **Site:** the download link still points at build 56 until a newer APK is on Cloudflare R2
  (`downloads.calebfeliciano.com/android/MagicMobile-Android-0.1.1-build59.apk`); then bump `androidReleaseBuild`.
- **Not verified:** a real phone.
