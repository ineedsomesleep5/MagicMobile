# TestFlight 0.1.1 (90): faster AI, menus that rest

Uploaded on December 31, 2026 and distributed to Internal and External testers; Beta App Review `APPROVED`.

## What changed since build 89
- **Faster AI:** each step of the AI's search costs about a third of the time and half the memory or less, and repeated options are tried once.
- **Menus rest** after 15 seconds without a touch.
- **Server:** `20261230120000_bracket_update.sql` applied to the live server; its 16 cases pass there.

## Release
- **Source:** `codex/ios-build-90` `cbe474b0`, identical to `main` `bfc310ee` (PRs #305, #306, #307 merged).
- **Engine:** XMage `0ca4e5bd` as before, new identity `sha256:cfb362ec…` (registered in `ranked_engine_builds`). Saves from older builds are
  refused. Gate run 52905228383, far-calls run 52909997908. Android's engine is built too (run 52902110199), not released.
- **Run:** `ios-0.1.1-90`, fingerprint `d37178ac…`, delivery `53bae473…`, IPA `45ff6dce…`. Preflight `ios-fast` 14/14.

## Verification
- 27 real-engine suite runs on the Mac, and the clean-build engine tests on GitHub, passed. Every PR check passed.
- Old and new search made the same choice in every comparable position.
- **Not verified:** the new engine has not run on a phone. Compare `game_heat` with build 89.
