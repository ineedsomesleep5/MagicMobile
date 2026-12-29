# Engine update: XMage 33eab47

Caleb approved this update on December 24, 2026, for release on iOS, Android and web together. It replaces pin
`3094d3759325641498c084f912e33b2149e65143` (December 2) with upstream `33eab4774e183885fe97e97f134bb92291a0b7a2`
(December 20): 147 commits, still XMage 1.4.63. This record does not by itself establish native execution, distribution
or acceptance on a phone.

## What changed upstream

- **30 new cards**, among them the Star Trek (TRK) Dilemma cards and five Secrets of Strixhaven Paradigm cards.
- **Reworked:** double-faced cards, counters (one enter-the-battlefield event), alternative costs, bookmarks and
  rollbacks in AI games.
- **Fixed:** commander damage for mutated, melded and phased-out commanders; Doubling Season with lands and Sagas;
  mandatory mana loops end in a draw; Aura reattachment after a rollback; London mulligan bottoming; the AI no longer
  picks illegal targets when casting an opponent's spell.

## Review and adapter changes (automated review by Claude, labeled as such)

- **Detection digest:** `28959c7800959ce939be1701876a2b2a39ceeceab041f43f010156d5d9994226`.
- **Dependencies:** Google's Maven Central mirror as a repository, and a WebP reader used only by the desktop client.
- **Resume crash prevented.** `GameImpl.triggeredManaAbilitiesQueue` is `final transient` upstream and nothing rebuilds it
  after deserialization, so a resumed game would have thrown on its first triggered mana ability. `patch_game` rebuilds
  it, and `RealCheckpointTests.transientsRebuilt` checks every such `GameImpl` field after a restore.
- **AI record replay.** `SimulatedPlayer2` now copies the real player in its constructor and its `restore` refuses any
  other player class, so `MobileAICancellation.rebuildAction` no longer calls it.
- **Card metadata.** `CardInfo` dropped `doubleFaced` and `secondSideName` and gained `modalDoubleFacedCard`,
  `alternativeTypes` and `alternativeSupertypes`. The mobile catalogue, its criteria (the modal filter now works) and the
  iOS exporter follow. The name lists come from upstream's own queries, so they include back faces by their own type.
- **Generated review digest:** `4a4dc6a806b5063a0a62b1499672b288ab59dd8a95ad74881cd62144c6884e26`, accepted.
- **Catalogue:** 32,351 supported names (was 32,321) from 94,954 printings (was 94,902). 30 printings added, none removed,
  none newly excluded; 487 name aliases, unchanged; one reworded rules text (Essence Flux).

## Validation

Local maintenance run in `~/Documents/MagicMobile-xmage/candidate-33eab47` (JDK 21, `scripts/dev/heavy.sh`):

- `regenerate --execute` passed.
- `apps/ios/MagicMobileTests/EngineChecks/run.sh` passed: 8 card-choice and 7 payment checks.
- `validate --execute` passed all 13 steps, the real-engine suite (save/resume, game record replays) and seeded soak
  included. Receipt: `maintenance-validation.json` in that tree. It ran with the maintenance tool at `75a83441`, the
  commit that prepared the candidate: the review receipt hashes `export_ios_catalogue.py`, so committing the new pins
  before validating makes a later tool version refuse the receipts.
- `RealSetCatalogueTests` compares `Sets.findCardByClass` with a copy of upstream's rule. Upstream changed that rule
  (first set holding the card, then number, then a meld back's number), so the copy follows it.
- **Deck data** rebuilt from the December 2 downloads: 32,276 of 32,652 Commander-legal cards play (was 32,249), 33,363
  combos.

## Released

December 28, 2026: TestFlight 84, Android build 59 and web (engine `web-engine-33eab47-79695e69`, identity
`web-1:sha256:b44a3066…9111`). Both identities are in `ranked_engine_builds`. Records:
`release/RELEASE_0.1.1_BUILD84.md` and `release/RELEASE_ANDROID_0.1.1_BUILD59.md`.
