# TestFlight 0.1.1 (83): Commander Draft update, table lobby, season pass and our card back

Uploaded and distributed to Internal and External testers on December 3, 2026, with the web deploy
`dpl_3zqdAuvqFh4ZSp6jv5y3xatf3YkL`, from PR #298 (main `54476fc2`). Android is not part of this release. The engine is
unchanged from build 82.

## What changed
- **Commander Draft:** 13 packs (a commander from six, then twelve themed boosters, keep 5 of 12), 3D packs that tear
  open and deal the cards face down before they flip, AI drafters as personas, online drafts with friends over the table
  relay, house rules that leave strategies out of every pack (`docs/COMMANDER_DRAFT.md`).
- **Table lobby:** Play → Tables lists public tables and draft rooms with a seat open (host, who's seated, open seats,
  bracket, house rules, wait time, Join) and hosts a table (2–4 players, Public or Code only, house rules).
- **Card back:** every card back is MagicMobile's own (`scripts/brand/card_back.mjs`).
- **Home:** a New · Commander Draft card and an event card with a countdown.
- **Season pass:** 2 XP a win, 1 a loss or draw, doubled on weekends; a 100 XP track with seven rewards and a trophy.
- **In game:** More time when the rope burns (30 s, once a decision, three a game). The relay identity is unchanged.
- **Settings:** the AI · Online · Game Center switch (fixes the Custom route's Game Center row), Reduce Motion, heat
  tiers per device, hold-to-read commanders, reveal moments.

## Server
Both migrations were applied live after the release, on Caleb's OK (December 3, 2026):
- `20261203120000_season_pass_trophy.sql`: the 100 XP season trophy (`pass-2026-11`, Hearthfire Pass). The backfill
  gave it to the one player already past 100 XP.
- `20261203130000_table_browser.sql`: `open_tables`, `mm_table_publish` / `mm_table_unpublish` / `mm_lobby`, and the
  `event` key in `mm_app_config` (empty until an event is set).

Checked live: the functions and grants (players with a session only; `open_tables` closed to direct reads), and, in a
transaction that rolled back, one player's published table showing in another player's lobby with its rules and wait.

## Release
- **Source:** `codex/ios-build-83` in `~/Documents/MagicMobile-release-40` = main `54476fc2` + `prepare` (`9bc0f434`),
  ledger `bc02664b`.
- **Engine:** unchanged from build 82 (identity `sha256:1f19dcfb…af8d`, `verified-native-15704849289`, still staged;
  `prepare_ios_app_native.py --verify-installed` passed).
- **Run:** `ios-0.1.1-83`, fingerprint `fb8acf63…`, delivery `ae59a944…`, IPA `1326a5f1…`. Preflight `ios-fast` 14/14.
- **Distribution:** build `VALID`, External group added, Internal kept, Beta App Review `APPROVED`.

## Verification
- Web: vitest 492/492 and `tsc`; headless Chrome at desktop, tablet and phone sizes (pack opening, Tables lobby with
  sample tables, joining through the preview relay, hosting).
- iOS: package tests 90/90, SeasonPassTests 10/10, the affected UI tests; PR CI green (11 checks).
- **Not verified:** this build on an iPhone, an online draft on two devices, Game Center on a device, phone heat, and
  the lobby against the live server.
