# TestFlight 0.1.1 (91): card art on Scryfall's new pictures, draft pages

Uploaded on December 31, 2026 and distributed to Internal and External testers; Beta App Review `APPROVED`.

## What changed since build 90
- **Card art** asks for Scryfall's new WebP sizes (`thumb`, `grid`, `display`, `art`). The old sizes stop after January 1, 2027, so build 90 and older
  lose fresh card art then; pictures already on a phone stay.
- **Draft** pages fill the screen: packs, picks, building the deck and the result (PR #310).

## Release
- **Source:** `codex/ios-build-91` `3d19560e`, merged as `main` `96c7206e` (PR #312, with #310; #311 was merged before).
- **Engine:** unchanged from build 90, identity `sha256:cfb362ec…`.
- **Run:** `ios-0.1.1-91`, fingerprint `e9a9793c…`, delivery `e1118577…`, IPA `2a3fa3a8…`. Preflight `ios-fast` 14/14, 944 package tests.

## Verification
- Every check on PR #312 passed, the Mac one after GitHub had no free Mac for a while.
- 125 card art tests and 26 draft tests; the web app with the same change played a full game and is live.
- The first preflight failed one speed test (3.75 s against 3 s) while the Mac was overloaded; alone it took under 1 s, and the second full run passed.
- **Not verified:** the draft pages have not been opened on a phone in this build.
