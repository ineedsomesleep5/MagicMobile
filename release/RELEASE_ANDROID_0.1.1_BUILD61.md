# Android 0.1.1 (61): card art on Scryfall's new pictures, blank cards fix themselves

Published on December 31, 2026: https://github.com/ineedsomesleep5/MagicMobile/releases/tag/android-v0.1.1-build.61

## What changed since build 60
- **Card art** asks for Scryfall's new WebP sizes; the old ones stop after January 1, 2027.
- **Blank cards:** a picture that failed or scrolled away was not asked for again for 30 minutes. Now it is, after about 30 seconds, and a view left blank
  asks by itself up to four times.
- **One card in two places:** the second view asking while the first one's picture was on its way got nothing and stayed blank. Both get it now.

## Release
- **Source:** `codex/android-build-61` `02cb0e54` (the live web source and Android 60, plus the art changes only). versionCode 2026123101.
- **Engine:** `libmmengine.so` is byte for byte build 60's, so saves carry over. The faster engine and the new menus are not in it.
- **APK:** 146,728,483 bytes, SHA-256 `ca39c8b60cc6c87d9882e4941bef58ae233aa6faea011bf7b07d580e9eab5271`; the public download has the same hash.
- The site still links build 56 until an APK is uploaded to R2.

## Verification
- 33 artwork unit tests; 6 of 6 device tests on the API 35 emulator with a full 20-turn native game; an earlier build of 61 updated in place over 60.
- Fresh install, Decks opened offline (all blank), network on, nothing touched: every deck had its picture within 20 seconds.
- **Not verified:** a real Android phone.
