# Engine update: XMage 3094d37 and Commander Draft

Caleb asked on December 2–3, 2026 for the latest XMage, released on every platform, together with Commander Draft. This
replaces pin `dac400ba1380f17492c9ad6a65ab60f12f28cd97` (October 7) with upstream
`3094d3759325641498c084f912e33b2149e65143` (December 2), XMage 1.4.62 → 1.4.63. That stretch adds 363 card files, changes
643 and adds new sets including Nauctis: The Sunken Realm and its Commander decks, and Marvel's Darkhold Destiny with its
Commander decks. This record does not by itself establish native execution, distribution or acceptance on a phone.

## XMage review and validation (automated review by Claude, labeled as such)

- **Detection digest:** `00fea54b06c4162d7180c7e65ba4cf3525fe28efb834c7e299a1ec7ad22c386a`.
- **Dependencies:** only the 1.4.62 → 1.4.63 version bump.
- **Patched upstream files that changed:** `ComputerPlayer.java` dropped its `pickedCards` and `chosenColors` draft fields,
  so the ComputerPlayer transformer now only makes `lastUnpaidMana` transient (commit `24605a68`). Every other
  exact-signature transformer applies unchanged.
- **Generated review digest:** `1366770c2353a31e68f5ea4369159e0bf8107a442a0593b20b9de86d5a959f8b`, accepted.
- **Catalogue:** 32,321 supported names, up from 31,959, from 94,902 printings (was 93,420).
  - 387 printings added, 25 removed. Every removed printing comes back under a new number except three cards upstream
    renamed: "I'm a Doctor, Not a . . .", "Set Phasers to . . ." and "With Great Power . . ." (SLC 60). No bundled or
    AI deck plays the old names.
  - Newly excluded: Val, Marooned Surveyor (Alchemy-only) and Sins of the Father (Star Wars), the Star Wars printing of a
    name that is now its own card; the real Sins of the Father now resolves.
- **Local maintenance run:** in `~/Documents/MagicMobile-xmage/candidate-3094d37` on the development Mac, JDK 21 and
  Maven, under `scripts/dev/heavy.sh`. `regenerate --execute` passed. `validate --execute` passed all 13 steps:
  catalogue self-test, export and check; tooling and native-boundary fixtures; Swift protocol and app tests exporting
  fresh decks; Swift-close and runtime-manager fixtures; the real-engine suite (including the new Commander Draft deck
  cases) and seeded soak; the desktop-dependency audit; real validation of the five bundled decks. The receipt is
  `maintenance-validation.json` in that tree.
  - The real-engine suite pins the set and printing inventory; both moved with upstream (589 → 600 sets, 93,420 →
    94,902 printings) and are updated in `RealSetCatalogueTests`.
  - The first validation attempt stopped on a signal 11 in the app's test bundle. The crash report put it in
    `BadgeArtStoreTests`, whose fake server appended to an unlocked array while `prefetch` fetched nine pictures at once.
    That test is locked now (app-side, not an engine change); its logs are in
    `~/Documents/MagicMobile-xmage/validation-attempt-1-3094d37`.

## Commander Draft deck format (bridge, one native build with the XMage update)

- A deck may carry `"format"`: `"commander"` (the default) or `"draft"` (`packages/ondevice-engine/docs/PROTOCOL.md`).
- XMage's Commander validator hard-codes 100 cards and singleton, so `DeckLoader.validateDraft` checks a draft deck
  itself: exactly one commander that can lead (legendary creature, or "can be your commander"), at least 59 more cards,
  copies allowed, everything inside the commander's colour identity. A failure is `invalid_deck` with validator
  `CommanderDraft` and the issues listed.
- Games are ordinary two-player Commander games (40 life, commander damage).
- Engines before this update reject the key, so every client offers Draft only on an engine whose upstream is not
  `dac400b`. The format and the draft itself are in `docs/COMMANDER_DRAFT.md`.
- Tests: `RealDeckValidationTests` adds draft cases (a legal Krenko deck with copies; too few cards; off-colour cards;
  a non-commander leading).

## Remaining release gates

Run CI's real JVM gate on the integrated commit. Rebuild both native engines from it (iOS gate, then far-calls, then
product-device, plus the Android native build) and the web engine image. Allow the new engine identities in
`ranked_engine_builds`. Rebuild the deck data (`docs/DECK_DATA.md`) against the new catalogue. Ship iOS, Android and web
together, because relay tables need the same upstream commit and catalogue. Keep marketing version 0.1.1.

## Released (December 3, 2026)

TestFlight 82, Android build 58 and the web deploy `dpl_E3Ubws8Zy9p8jjX9iLTTV8troJdm` ship this engine together, with
Commander Draft on. Native identity `sha256:1f19dcfb…af8d`; web `web-1:sha256:185d10f6…745f` (engine image
`web-engine-3094d37-d8ec0b8e`). Both are in `ranked_engine_builds`. Records: `release/RELEASE_0.1.1_BUILD82.md` and
`release/RELEASE_ANDROID_0.1.1_BUILD58.md`.
