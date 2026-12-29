# TestFlight 0.1.1 (85): XMage 0ca4e5bd, 76 Star Trek cards

Uploaded and distributed to Internal and External testers on December 29, 2026. Released with Android build 60
(`release/RELEASE_ANDROID_0.1.1_BUILD60.md`) and the web deploy `dpl_CcBnGRUKZTT5NGcUBdUdkpJHwww3`, from PR #302 (main
`8112c4cc`).

## What changed
- **Engine:** XMage `33eab47` → `3be7f62` (1.4.64) plus the 76 Star Trek cards of the open upstream pull request 17035
  (`0ca4e5bd`): 81 new cards, Jadzia Dax among them (`docs/ENGINE_UPDATE_0ca4e5bd.md`). The pin is not an upstream `master`
  commit; the same document says what the next update must do.
- **Deck data** rebuilt against the new catalogue: 32,357 of 32,652 Commander-legal cards play (was 32,276), 33,375
  combos, prices for 31,295 cards.
- Games saved on the previous engine can't be resumed. Online tables need every player on this update.

## Release
- **Source:** `codex/ios-build-85` in `~/Documents/MagicMobile-release-40` = `claude/engine-0ca4e5bd` (`1d2e08aa`) +
  `prepare` (`6e426fe5`).
- **Engine:** identity `sha256:6e7460a3…b62c`, candidate `49234442`, gate 52583121030 (attempt 2; attempt 1 hit the
  35-minute limit while compiling on a slow runner), far-calls 52597321842, staged with `controller.py stage-native`, added
  to `ranked_engine_builds`. Identity, commit and catalogue in `libmmengine.a` match Android's.
- **Run:** `ios-0.1.1-85`, fingerprint `9ef0e7da…`, delivery `1de97e9d…`, IPA `d741622e…`. Preflight `ios-fast` passed.
- **Distribution:** build `VALID`, External group added, Internal kept, Beta App Review `APPROVED`.

## Verification
- Local maintenance validation (13 steps), the engine checks and 541 of upstream's own tests on the patched engine; the CI
  gates and the far-calls native verification; PR #302 green.
- Web: a 15-turn game against the AI on the new engine through the dev server. The live files hash the same as the staged
  build.
- **Not verified:** this build on an iPhone, a game on the live web deploy, and an online game between platforms.
