# TestFlight 0.1.1 (82): Commander Draft and XMage 3094d37

Uploaded and distributed to Internal and External testers on December 3, 2026. Released with Android build 58
(`release/RELEASE_ANDROID_0.1.1_BUILD58.md`) and the web deploy `dpl_E3Ubws8Zy9p8jjX9iLTTV8troJdm`, from PR #295 (engine)
on top of PR #296 (deck builder, TestFlight 81).

## What changed
- **Engine:** XMage `dac400b` → `3094d37` (1.4.62 → 1.4.63), with the Commander Draft deck format
  (`docs/ENGINE_UPDATE_3094d37.md`).
- **Commander Draft** shows on the Play panel now that the engine has the `draft` format (`docs/COMMANDER_DRAFT.md`).
- **Deck data** rebuilt against the new catalogue: 32,249 of 32,652 Commander-legal cards play (was 31,898), 33,339
  combos, prices for 31,187 cards.

## Release
- **Source:** `codex/ios-build-82` in `~/Documents/MagicMobile-release-40` = `claude/engine-release-3094d37` (`636d582c`)
  + `prepare` (`d6860463`), ledger `7ef687ba`.
- **Engine:** identity `sha256:1f19dcfb…af8d`, candidate `66b43399`, gate 47056737067, far-calls 47061443621 (attempt 2;
  attempt 1 hit a Maven Central timeout), staged with `controller.py stage-native`, added to `ranked_engine_builds`.
- **Run:** `ios-0.1.1-82`, fingerprint `9a951b52…`, delivery `b95e7458…`, IPA `79f752fb…`. Preflight `ios-fast` passed.
- **Distribution:** External group added, Internal kept, Beta App Review `APPROVED`.

## Verification
- Engine checks (`EngineChecks/run.sh`) in the candidate and the CI gate; the convoke affordability test now answers the
  new PICK_TARGET prompt.
- Web on the real 3094d37 engine: a full 30-pick draft, auto-built 60-card decks, the engine accepted them and AI turns
  ran.
- **Not verified:** this build on an iPhone, and a draft game on iOS.
