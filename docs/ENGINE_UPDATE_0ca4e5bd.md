# Engine update: XMage 3be7f62 plus 76 Star Trek cards (0ca4e5bd)

Caleb approved this update on December 29, 2026 ("update now with jadzia and the rest"), for release on iOS, Android and
web together. It replaces pin `33eab4774e183885fe97e97f134bb92291a0b7a2` (December 20) with
`0ca4e5bd559aa63649d8bbdf0e76e30ef796767a`. This record does not by itself establish native execution, distribution or
acceptance on a phone.

## The pin is a pull request commit

`0ca4e5bd` is the head of https://github.com/magefree/mage/pull/17035 ("Implement 76 Star Trek cards"), two commits on top
of upstream `3be7f624c3b3154d96cc4ba8433f24c8c4cf835e` (December 27, XMage 1.4.64). Upstream had **not reviewed or merged**
it when we took it. It is fetched by SHA from `magefree/mage`, like any pin.

- **Next update:** move back to an upstream `master` commit once the pull request is merged. A `master` commit without it
  would drop 76 cards, and upstream may change them in review.
- If the author rewrites the branch, GitHub could stop serving this commit. A copy is in
  `~/Documents/MagicMobile-xmage/mage` (`refs/pr/17035`).

## What changed

- **81 new cards:** the 76 (Jadzia Dax, Living Legacy among them) and five from upstream: Janice Rand, Khan, Rules of
  Acquisition, Spock, Targ Wrangler.
- **Saves:** counter events are serializable, so a save works while a "whenever you put counters" trigger is on the stack.
- **Foretell:** a player no longer sees opponents' foretold cards.
- **London mulligan:** cards go to the bottom when the mulligan is taken, not on keep (rule 103.5).
- Views of other players no longer carry their private settings.

## Review (automated review by Claude, labeled as such)

- **Detection digest:** `c6b9455634840dd7ec24a9db1702072b2f9728ae78f2c2437461789f018521cd`.
- The pull request only adds files, plus set lists and token data. Its code was read card by card: no file, network,
  reflection or thread use, no unbounded loops, and state kept in serializable fields. Upstream's CI ran its whole suite on
  this commit: 9,745 tests, no failures, 150 skipped.
- Every source we patch is unchanged since `33eab47`; `CardInfo` gained `hashCode`. No adapter change.
- **Generated review digest:** `096acead5a504cf927ae4a80b517d33dc73baf75d609239e7ba3318cb89535ca`, accepted.
- **Catalogue:** 32,432 supported names (was 32,351) from 95,120 printings (was 94,954). 81 added, none removed, none newly
  excluded.

## Validation

Local maintenance run in `~/Documents/MagicMobile-xmage/candidate-0ca4e5bd` (JDK 21, `scripts/dev/heavy.sh`), with the
maintenance tool at `b96f9058`:

- `regenerate --execute` and `apps/ios/MagicMobileTests/EngineChecks/run.sh` passed.
- `validate --execute` passed all 13 steps, the real-engine suite (save/resume, game record replays) and seeded soak
  included. Receipt: `maintenance-validation.json` in that tree.
- **Upstream's own tests on the patched engine:** 541 passed, none failed or skipped: every Star Trek test class (135),
  foretell and mulligans. The harness needs one test-only change, see `docs/LESSONS.md`.
- **Deck data** rebuilt from the December 2 downloads: 32,357 of 32,652 Commander-legal cards play (was 32,276), 33,375
  combos.

## Released

December 29, 2026: TestFlight 85, Android build 60 and web (engine `web-engine-0ca4e5bd-21eb2c53`, identity
`web-1:sha256:26549097…f6d1`). Both identities are in `ranked_engine_builds`. Records:
`release/RELEASE_0.1.1_BUILD85.md` and `release/RELEASE_ANDROID_0.1.1_BUILD60.md`.
