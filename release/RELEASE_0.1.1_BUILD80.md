# TestFlight 0.1.1 (80): the web's menus, season pass and decks on iPhone

Uploaded December 2, 2026 and distributed to Internal and External testers, from PRs #291, #292 and #293 (merged into
main as `2bd6de21`). No Android build or web deploy goes with it: the web changes in #291 are already live.

## What changed
- **Season pass:** prize cards on a gold track, a Collection page (sleeves, commander finish, table, Wearing preview), a
  short ceremony when a reward is reached; 10 / 25 / 50 games a season, weekend games twice while `doubleWeekends` is on.
- **Sleeves and foil:** each season's sleeve on your library pile; the commander foil on the Arena table, gilded once
  earned, and shown as the whole card on Ranked, the Collection and the Profile.
- **Ranked:** one hero (rank medallion, Play Ranked) and the ladder as one row of six emblems.
- **Home:** live pages first (next pass reward, weekend double, official precons); Play names your deck.
- **Profile:** the portrait falls back to your playing commander; Sleeve and Commander finish tiles open the Collection.
- **Play blade:** Opponent tiles with difficulty diamonds, Who goes first, your deck as a banner, the table row once tables
  are unlocked.
- **Decks:** 162 official precons with source, colour, bracket and year chips; Sleeve & Table per deck; Fill to 100 and
  Make commander from card details.
- **Board:** a cast plate by the stack card and the opponent's newest action as a short strip.

## Release
- **Source:** `codex/ios-build-80` in `~/Documents/MagicMobile-release-40` = main `2bd6de21` + `prepare` + xcodegen. No
  engine change: build 74's engine stays staged.
- **Run:** `ios-0.1.1-80`, fingerprint `6a30ecd1…`, delivery `b6b526b8…`, VALID about 4 minutes after the upload
  finished. Preflight `ios-fast` passed (14 of 14), equivalent-source.
- **Distribution:** the controller's distribution step stopped as uncertain before changing anything: asc 7.10 answers "no
  review submission yet" with success and `data: null`, which the script read as a broken review. The script now treats
  an empty lookup for this exact build as "not submitted" (test added). It was then run directly with the same arguments
  (`build_output/release-controller/ios-0.1.1-80/distribution-reconcile.log`): External group added, Internal groups
  kept, Beta App Review `APPROVED` at once.

## Verification
- CI on #291 (all three PRs together): swift, app, real-jvm, Web tests, boundary tests, site build and SQL passed.
- `swift test` (DeckStudioCore, DeckFill, ArenaMoments): 30 passed. SeasonPassTests on the simulator: 4 passed.
- Simulator: Collection, Ranked, Home, Play blade, Profile, Decks and the board fixture looked at.
- **Not verified:** the full UI test suite, a real-engine game with the cast plate, and a phone check.
