# TestFlight 0.1.1 (84): XMage 33eab47

Uploaded and distributed to Internal and External testers on December 28, 2026. Released with Android build 59
(`release/RELEASE_ANDROID_0.1.1_BUILD59.md`) and the web deploy `dpl_8FMuvwhFxg2Vo6zTSvynP5K19W8H`, from PR #300 (main
`e96ef82b`).

## What changed
- **Engine:** XMage `3094d37` → `33eab47`: 30 new cards and upstream's rules fixes (`docs/ENGINE_UPDATE_33eab47.md`).
- **Deck data** rebuilt against the new catalogue: 32,276 of 32,652 Commander-legal cards play (was 32,249), 33,363
  combos, prices for 31,214 cards.
- Games saved on the previous engine can't be resumed. Online tables need every player on this update.

## Release
- **Source:** `codex/ios-build-84` in `~/Documents/MagicMobile-release-40` = `claude/engine-33eab47` (`e87f5369`) +
  `prepare` (`c9c16c06`).
- **Engine:** identity `sha256:0bfe5b8f…af38`, candidate `f47f4a37`, gate 51720803257, far-calls 52424650931, artifact
  18110158918 staged with `controller.py stage-native`, added to `ranked_engine_builds`.
- **Run:** `ios-0.1.1-84-r2`, fingerprint `3f01c09f…`, delivery `bb655e9e…`, IPA `11a22df9…`. Preflight `ios-fast` 14/14.
  The first run (`ios-0.1.1-84`) failed in the archive, before any upload: the Xcode 27.3 update had removed the Metal
  Toolchain. Apple's list still ended at 83, so the same build number was used.
- **Distribution:** build `VALID`, External group added, Internal kept, Beta App Review `APPROVED`.

## Verification
- Local maintenance validation (13 steps) and the engine checks; the CI gates and the far-calls native verification; PR
  #300 green.
- Web: a 13-turn game against the AI on the new engine through the dev server. The live files hash the same as the staged
  build.
- **Not verified:** this build on an iPhone, a game on the live web deploy, and an online game between platforms.
