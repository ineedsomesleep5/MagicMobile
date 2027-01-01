# Board FX roadmap and handoff

Goal: move the iOS board toward the feel of MTG Arena and Hearthstone (choreographed
card motion, card shaders, particles, haptics and sound, then selected 3D moments)
without replacing the native SwiftUI app or the on-device XMage engine.

This file is the shared handoff between agents (Claude, Codex). **Whoever works on
board FX updates the Status and Log sections before stopping**, including partial
work, so the next agent can continue from the branch alone.

## Decisions (settled with Caleb, 2026-09-23)

- Stay native: SwiftUI + Metal shaders + Core Animation/Canvas particles, and
  RealityKit for true 3D. No Unity (would replace the app and add a second heavy
  runtime beside XMage on an 8 GB-class phone budget). No three.js/WebView board.
- SceneKit is soft-deprecated by Apple (WWDC25). New 3D goes to RealityKit.
  `RealityView` on iOS needs iOS 18 while the app targets iOS 17, so gate it with
  `if #available(iOS 18, *)` and keep a 2D fallback.
- Personal, non-commercial project (card IP). No paid assets.
- Performance is a hard requirement: no work while idle, cap simultaneous effects,
  honor Reduce Motion, and offer a Board Effects setting (Full / Reduced / Off).
- Effects only decorate transitions that the client already applied. XMage stays the
  source of truth; effects never block input, never delay snapshots, and never read
  or reveal information that is not in the viewer's snapshot.

## Architecture

```
snapshot applied ──► BoardFXRevisionKey changes (NativeGameView.boardObservation)
                    └► BoardFXDirector.ingest(snapshot)
                         BoardFXState(snapshot)            public board summary
                         BoardEventDiffer.events(old,new)  ordered BoardFXEvent list
                         BoardFXScheduler.schedule(level)  delays, durations, caps
                    └► BoardFXOverlay (Canvas in TimelineView, only while active)
                         uses PortraitCardBoundsKey anchors + metrics rects
                    └► BoardFXHaptics, BoardImpactShake (viewer hit, Full only)
                    └► environment boardFXCardMotion → BoardFXCardMotionModifier on
                         every battlefield tile (hide while a flight is airborne, lunge)
```

Card flights (Full level only) draw a real `CardTile` above the Canvas:
arrivals arc in from the owner's hand point (or the stack) and land at the tile's
anchor, then the landing glow plays; departures shrink toward the owner's side (or
hand); spell casts rise to the stack point and hold as a showcase. Faces for departed
cards come from the previous snapshot (`BoardFXDirector.subjects`). Attackers lunge
toward the opponent with a keyframe spring. Reduced/Off levels have no flights or lunges.

| File | Role |
|---|---|
| `apps/ios/MagicMobile/BoardEventTimeline.swift` | Pure logic: state, diff, schedule, director, levels. In the portable package. |
| `apps/ios/MagicMobileTests/BoardEventTimelineTests.swift` | Portable unit tests (`swift test --package-path apps/ios --filter BoardEventTimelineTests`). |
| `apps/ios/MagicMobile/BoardFXOverlay.swift` | SwiftUI renderer, painter helpers, flights, tile motion modifier, shader modifier, shake, haptics, settings picker. App target only. |
| `apps/ios/MagicMobile/BoardFXShaders.metal` | `mmDissolve` (noise burn with glowing edge) and `mmFoil` (rainbow wash + glint) SwiftUI `colorEffect` shaders. App target only. |
| `apps/ios/MagicMobile/ContentView.swift` | Integration only: state on `NativeGameView`, `ingestBoardFX`, `boardFXOverlay`, both board overlays, three settings panels, turn banner + phase pill, hand fan/lift (`PortraitHandRow`), `PlayableGlowPulse`, `InspectionFoil`, restyled `GameCompletionOverlay`. |
| `apps/ios/MagicMobile/ArenaBoardPresentation.swift` | Legendary gold edge on `ArenaBattlefieldCard`; `BoardLifeTotal` hides its own delta badge unless Board Effects is Off (the overlay draws the floating number). |

Event order within one transition: spell cast → attack declared → block declared →
combat strike → damage → left battlefield → entered battlefield → counters → life. At most
`BoardFXScheduler.decorativeLimit` decorative effects per transition; life changes
are always kept.

Pacing (build 14): each group starts at the previous group's `handoff`, not at a fixed
stagger. Spell showcases (2.4 s, big spells 2.7 s, commanders 3.1 s) hand off only as they
fade, so a permanent never lands before its spell has been read; strikes hand off at
impact, so damage numbers, deaths and life changes land on the hit. Showcases play one
after another (`isSequential`), and a later snapshot waits for a showcase still playing
(`BoardFXDirector` passes `hold`, capped at `BoardFXScheduler.maximumHold` = 3 s so the
board never falls far behind the engine).

- `spellCast` carries a weight: ability (small, quick), spell, big (printed mana value
  ≥ 6: board flash + light rays) or commander (name seen in a command zone this game:
  gold flash, rays, COMMANDER banner).
- `enteredBattlefield` carries an entrance: plain (flies to its slot), showcase (a
  non-land, non-token card that arrived from hand or nowhere without being seen on the
  stack: rises to the center, holds, settles into its slot) or commander (showcase with
  gold rays, shockwave landing, haptic and shake). A permanent that was on the stack in
  the previous snapshot flies from the stack point with no second showcase.
- `combatStrike` fires for every attacker when the step leaves begin-combat /
  declare-attackers / declare-blockers. Target: first blocker, else the public combat
  defender (player or permanent), else the first opponent. The attacker's tile is hidden
  while a flight winds up, charges, hits (shockwave + sparks) and returns.
- `blockDeclared` draws a steel-blue tether from blocker to attacker.
- Tiles hold a stance while the snapshot says attacking (red glow, 12 pt forward,
  scale 1.05) or blocking (blue glow, 7 pt forward). Reduced keeps the glow only.
- Color identity particles (`BoardFXPainter.elemental`) around showcased cards: embers
  (red), frost shards (blue), leaves (green), light motes (white), smoke (black), gold
  glints (multicolor), steel glints (colorless).

Timing: a snapshot can stall the main thread while the board relays out (0.4–1.3 s
seen in the Debug simulator). `BoardFXClock` starts each batch on its first drawn
frame, and tiles reveal on the same clock, so no effect opening plays off-screen.
The director only prunes effects older than `renderGrace` on ingest; the overlay
prunes precisely.

Sound: `BoardFXSound` maps board events to `GameAudio` cues (recorded sources in
`Resources/Audio`, listed in `scripts/audio/SOURCES.md`) with an ambient audio session
(respects the silent switch, mixes with music). Effect Sounds, Music and the Sound Lab
sit next to Board Effects.

Known limitation: XMage may give a card a new object ID when it changes zones. The
differ matches a departing permanent to a same-name card newly visible in the same
player's graveyard/exile/command zone; otherwise the destination is `nil` (generic ash).

## Phases

1. **Event timeline + first effects (this branch).** Spell rune burst with name
   banner at the stack, arrival glow + sparks, departure ghost with embers (graveyard)
   or rising motes (exile), damage flash + number, counter sparkle, attack flare,
   floating life numbers, viewer-hit shake and haptics, Board Effects setting.
2. **Card motion.** Real card flights (hand → stack → battlefield, battlefield →
   graveyard) using `matchedGeometryEffect` or a flight layer drawing the card image
   between last-known and new bounds. Attack lunge toward the defender. Requires
   extracting the battlefield card view out of `ContentView.swift` (see
   `docs/WORKFLOW_EFFICIENCY.md` step 5: incremental extraction during feature work).
3. **Card shaders.** Foil/holo sheen driven by tilt or drag, playable-card glow,
   dissolve on death, heat haze on big hits. SwiftUI `layerEffect`/`colorEffect`
   with `.metal` files (`[[ stitchable ]]`). Candidate source: Inferno (below).
4. **Particles and sound upgrade.** Evaluate Vortex for richer particle presets;
   add a small CC0 sound set (Kenney) behind a Sound setting.
5. **RealityKit moments.** Move the D20 (`MultiplayerD20View.swift`, SceneKit) to
   RealityKit; add a few 3D hero moments (commander entry, game win).

## Free/open material researched

| Source | License | Use | Status |
|---|---|---|---|
| [Inferno](https://github.com/twostraws/Inferno) (Metal shaders for SwiftUI) | MIT | Phase 3 shimmer, dissolve, transitions | Not added. Prefer copying individual shaders with the license notice over a package dependency. |
| [Vortex](https://github.com/twostraws/Vortex) (SwiftUI particles) | MIT | Phase 4 richer particles | Not added. Phase 1 uses a tiny custom Canvas particle painter instead. |
| [Pow](https://github.com/EmergeTools/Pow) (SwiftUI effects/transitions) | MIT | Shake/spray/shine change effects, burn transitions | Not added. Evaluate for phase 2 transitions. |
| [Kenney Impact Sounds](https://kenney.nl/assets/impact-sounds), [Particle Pack](https://kenney.nl/assets/particle-pack) | CC0 | Phase 4 sound and particle sprites | Not downloaded (downloads need Caleb's OK). |
| Apple WWDC25 [Bring your SceneKit project to RealityKit](https://developer.apple.com/videos/play/wwdc2025/288/) | Apple sample | Phase 5 D20 migration | Reference only. |

Adding any Swift package dependency changes CI resolution and the privacy/security
review surface: ask Caleb before adding one, record it here, and prefer vendoring a
single MIT file with its license header when that is enough.

## Verification recipe

- `swift test --package-path apps/ios --filter BoardEventTimelineTests`
- `python3 scripts/release/preflight.py run --profile ios-fast`
- Generic iPhone compile (from AGENTS/Caleb):
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -project apps/ios/MagicMobileiOS.xcodeproj -scheme MagicMobile -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`
- The committed Xcode project is generated from `apps/ios/native-engine.yml`
  (`cd apps/ios && xcodegen generate --spec native-engine.yml`). Generating from
  `project.yml` drops the native link phase; do not commit that.
- A worktree without its own `apps/ios/NativeEngine` needs an APFS clone
  (`cp -cR <other checkout>/apps/ios/NativeEngine apps/ios/NativeEngine`). The native
  verifier refuses symlinks by design.
- Simulator walkthrough (Debug build, no engine): launch with
  `SIMCTL_CHILD_MAGICMOBILE_DESIGN_PREVIEW=board-fx SIMCTL_CHILD_MAGICMOBILE_BOARD_FX_AUTOPLAY=1 xcrun simctl launch --terminate-running-process booted com.calebfeliciano.magicmobile`.
  It steps every 3.6 s through cast Swords → exile Serra Angel (+4) → Sol Ring enters
  from hand (showcase, +1 counter) → AI casts commander Kozilek → Kozilek enters
  (commander entrance) → Isamaru attacks → Kozilek blocks → combat damage (strike) →
  Isamaru dies. Plain Debug builds run the simulator several times slower than real time;
  for timing checks build with `SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=wholemodule`
  (still Debug, so the preview exists). `MAGICMOBILE_DESIGN_PREVIEW=mode-choice` shows the
  mode prompt rows.
  Record with `xcrun simctl io booted recordVideo` and inspect frames with ffmpeg
  (the Claude simulator tool's screenshot/inspect were unavailable on 2026-09-23).
  Without autoplay, the "Next board FX step" button advances manually.
- The preview has no native engine, so card art loads over the network via
  `AsyncImage`; flights can show the beige placeholder in the simulator. On device,
  art comes from `NativeCardArtworkView` local files.
- Still needed on device: a real engine game, Board Effects Full/Reduced/Off, iOS
  Reduce Motion, landscape layout, and sound levels.

## Status

| Phase | State |
|---|---|
| 1 Event timeline + first effects | Implemented on `codex/board-fx-timeline`. Unit tests, ios-fast preflight and generic iPhone compile pass. On-device visual acceptance pending. |
| 2 Card motion | Flights (arrive/depart/cast) and attack lunge implemented on `codex/board-fx-motion` (stacked on phase 1). Tests and generic iPhone compile pass. Visual acceptance pending. Blocker lunge/defender targeting and hand-card exact source rect not done. |
| 3 Card shaders | Dissolve (graveyard: ember edge, exile: cold edge) on departing flights and foil on the cast showcase, on `codex/board-fx-shaders` (stacked on phase 2). Compile + preflight pass. Not yet: foil on the held inspection card image (needs the image isolated inside `CardInspector`, not its rules text), playable-card glow, heat haze. |
| 4 Particles and sound upgrade | Sounds (cast, land, damage, death, player hit) and Effect Sounds toggle on `codex/board-fx-polish`. Vortex particles not adopted. |
| 5 RealityKit moments | Not started. D20 migration deliberately deferred (see log 2026-09-23 build 14). |
| 6 Game feel (build 14) | Readable spell showcases, arrival-after-cast, showcase for unseen casts, commander cast/entrance, attack stance + block tether + strike with impact-timed damage, turn-start ribbon, compact phase pill, victory/defeat screen, hand fan + lift under finger + breathing playable glow, legendary gold edge, inspection foil, color-identity particles, life badge de-duplication. Verified in the board-fx simulator walkthrough (optimized Debug build). Not yet: device feel, landscape combat pass. |
| 7 Device feedback (builds 15–17) | Ability-ID auto-answers (mana, abilities, MDFC/split/adventure play and cast), turn bar, inspector details, rematch and Game Center room, one-Confirm multi-select plans, full-screen result, unclipped glows, portrait stack tray, faster AI turns on big stacks (engine change). Simulator previews and unit tests pass; phone feel pending Caleb. |
| 8 AAA pass (build 18) | Game audio (54 cues + menu/table music, GameAudio.swift, scripts/audio), brand-styled menus/setup/loading/versus from the app icon and download site (BrandUI.swift, traced BrandMarkPaths.swift), dock stack tray, even result wash, tapped-land art, branded launch screen. Simulator previews, unit and UI tests; phone feel and audio mix pending Caleb. |
| 9 Next level (build 19) | Recorded audio (Sonniss GDC + Kenney CC0 effects, Kevin MacLeod CC BY playlists and stingers, SoundLabView.swift), fewer and quieter cues, concede with pod spectating (engine op), Arena-style attachment stacks and inspector attachment text, opponent portraits with AI-thinking ring, opening-hand screen, result summary (GameStats.swift), quick chat (GameEmotes.swift), weighted big hits, deck covers. Unit, real-XMage JVM and UI tests pass; phone feel and audio choices pending Caleb. |
| 10 Android parity (Android build 8) | Phases 1–4 and 6–9 are ported to the Compose app in portrait and landscape: the timeline, overlay, card motion, dissolve and foil shaders, recorded audio with the Sound Lab, and the game-feel pieces. Each lives in the same-named Kotlin file (map in docs/ANDROID_PARITY.md). All 34 iOS preview states render on the emulator, and emulator games pass. Android phone feel is pending. |
| 11 Playtest fixes (iOS build 18 / Android build 9) | On both platforms, in `codex/build18-integration`: the top of the board follows the active player (Follow Turns setting); a spectator's bottom seat goes to the next living player; copy tokens draw as their own frame with a "Token copy" tag; the held-card inspector fits its rules without scrolling; the ability banner sits below the card; combat keyword badges (live, so gained double strike shows); the first-strike damage step is its own beat; clipped battlefield rows fade and show "+N". Unit and parity tests, simulator and emulator previews pass; phone feel pending Caleb. |
| 12 Walnut Tavern table (iOS portrait) | Default board since build 24 (shipped in TestFlight builds 23 and 24). Blender table from `scripts/brand/tavern_layout.json`, controls on the table's sockets (TavernDesign), leather/brass UI kit for pop-ups, menus and the setup lobby. Battlefield permanents wear option B painted frames by type (`scripts/brand/card_frames.sh`, TavernFrameKind) with a name ribbon and hex stat gems; hand cards stay printed. Phase plate at the top right; medallion pop-overs show status icons and swap opponents. Landscape Walnut Tavern since build 25. Android: ported in both orientations on `codex/android-walnut-tavern` (2026-10-03), including the tavern commander moment, ribbon banners and glow-only declarations; emulator checked, phone check pending. |
| 13 Build 27: the whole table in one style (in progress, `codex/walnut-build-27` from main) | Caleb's brainstorm of 2026-10-03, in order: (1) the tavern spell moment for every cast (done: framed showcase by type, a parchment scroll frame for instants and sorceries, light in the spell's colour, caster on an opponent's ribbon; the turn banner and showcases take turns; no phase pill on the tavern, the plate flashes); (2) every menu sheet in the tavern (done: `tavernList()` on Updates, Friends, Downloads and chat; fresh What's new; brass-ring launch screen on walnut); (2b) How to Play rebuilt in the tavern (done: two tutorials, How MagicMobile works and Commander basics, with animated scenes from the table's pieces, `HowToPlayView.swift`); (3) board polish (done: status bar hidden on the tavern, stack tray thumbnail, leather hand backs); (4) iPad, landscape first (done: device family 1,2, iPad landscape only, `TavernSockets.pad` on the rendered pad plate, controls scaled 1.3× via `tavernControlScale`, tiles and hand cards a third larger; checked on the iPad mini simulator); (5) TestFlight 27 internal + external; (6) Android parity (ported: spell moment, sheets, splash, polish, How to Play; emulator check pending) and an Android release; (7) merge and clean the repo. |
| 14 Smart pass waits for effects (2026-10-14, `claude/smart-pass-wait-for-animations`) | Smart auto-pass holds its pass until the board has played what `ScheduledBoardFX.holdsSmartPass` marks (spell showcases, showcase arrivals, cards leaving play, combat hits), read from `BoardPresentationHold` (`BoardFXDirector.smartPassHoldUntil`), at most 4 s per prompt. Ability and trigger resolutions, life, damage and counters never hold. iOS and Android; unit tests pass; phone feel pending Caleb. |
| 15 Removal plays in order (2026-10-15, `claude/fx-hold-piles`) | A spell is read to its end and a card leaving play finishes before the next group or snapshot plays (`ScheduledBoardFX.release`; abilities keep their quick handoff). The turn banner waits for spells, departures and hits (`centreBusyUntil`). Smart pass gives the board up to 1 s to take in a snapshot (was 150 ms) and waits at most 5 s per prompt; `maximumHold` 4 s. iOS and Android; unit tests pass; phone feel pending Caleb. |
| 16 Card moments (2026-10-19, `claude/art-fx-plan`) | New events from per-card state (counters by kind, power/toughness, phasing, face, controller): `countersChanged` (replaces `countersAdded`), `statsChanged`, `phased`, `transformed`, `controlChanged`. 3D sprite strips from Blender (`scripts/brand/fx_sprites.py`, image sets `tavern-fx-*`): a +1/+1 emerald, a -1/-1 violet drop, a loyalty shield and a brass coin drop onto the card with a spin and bounce (labels say what they do: "-2/-2"), an exile pillar with a turning sigil ring, phase bands, a brass chain for control changes (since 2026-10-19 it shoots from the taker's portrait, hooks the card on its old side and drags it home), a tile flip for new faces, motes gathering into new tokens. Phased-out tiles keep ArenaBattlefieldCard's own dimmed look. iOS (`BoardFXCardMoments.swift`) and Android (`BoardFXCardMoments.kt`); walkthrough steps 10–15. Unit tests on both; iOS simulator walkthrough checked; Android emulator and phone feel pending. |
| 17 Arena board mode (2026-10-20, `claude/arena-mode`) | A second board mode beside Hearth (Settings → Board): the Duel Board Prototype artifact on the leaning tavern table (`tavern-arena-*` plates, `scripts/brand/arena_layout.json`), laid out by `ArenaLayout` (`ArenaBoardModel.swift`, `NativeGameView+Arena.swift`). Effects in Arena: no centre showcase (the stack's top card stays on the right and lands with a bloom of its colour behind it, a shine and a few motes, since 2026-10-21 replacing the light-ray flare; permanents fly from it), a slim 0.9 s turn banner that holds effects only that long, your medallion on the result screen; a commander gets a gold bloom at its stack card, a gold rim and a crown (no Hearth showcase). The stack's top, a spell or an ability, has an arc to its targets and a reticle on each. Highlights are the glow border (`ArenaOutlineGlow`) around the frame or card outline. Board tiles lean back with the table and a tapped tile tilts 12° under a big tap mark. Auto Pay, All Attack and the hand postures live in the Arena files. iOS only; Android port pending. Unit tests (incl. real-XMage polls), Arena UI test and presentation-smoke pass; phone feel pending Caleb. |
| 18 Living Arena worlds (2026-11-01, `claude/living-worlds`) | iOS only: Radio Night, Utopia, Halloween and Volcano move, sound alive and answer the game, built to `docs/ARENA_WORLDS.md`. Each game draws its table; Quick Match's Advanced and a Custom Table can pick one. Simulator checks pass, including rest, wake, taps and a 50-minute clock. Not done: a phone heat trace, Android and web. |
| 19 Web goes past iOS (2026-12-01, `claude/web-elevate`) | Caleb: the bar is MTG Arena and Manafold, iOS is the starting line. The web board gets three.js (`apps/web/src/ui/arena/world/`): living worlds ported from `ArenaWorldLife` (same `arena-worlds.json`, masks and glow maps, the flow shader line for line) plus bloom, the board growing taller than 4:3 (up to 1300 points, `layout.ts` TALL_BOARD) so a tall window has no bands (a mirrored edge was tried and dropped: it read as a second table), and a three.js effects layer above and under the cards (spell sigils, rays and shockwaves, strike impacts with sparks, burning embers and smoke, exile pillars, commander gold pillars, shards on life loss). The inspected card tilts and shines. Checked on the `?preview` fixtures in the browser; not yet in a live engine game or on a phone. iOS has none of the effects layer, bloom or band fill yet. |
| 20 Cast plate and action strip on iOS (2026-12-02, `claude/ios-moments`) | The web board's two moments ported to the iOS Arena board (`Board/ArenaMoments.swift`, words in `ArenaMomentsModel.swift`, tests in `ArenaMomentsTests`): the cast plate by the stack card (portrait under it, landscape left of its foot, since the corner fills the space under it there) and the opponent's newest action for 3.6 s (landscape top left, portrait under their hand at the top right). Compile and portable tests pass; simulator look (fixture `ability-showcase`) and phone feel pending. Android not started. |
| 21 One set of animations for every look (2026-12-31, `claude/shared-motion`) | The plan, every moment and how a look plugs in: `docs/MOTION.md`. Attacks (group 1) and abilities (group 2) are built for iOS on the Arena pace: `BoardFXMotion` (force, causes, poses, paths; portable, tested), `BoardFXStage` (the drawing), `BoardFXSurface` (what a look gives), `mmImpact` and `mmBolt`. Hearth keeps its old painting. Seen in slow films from a GitHub simulator, not on a phone. The moments (3), the turn (4), full boards (5) and the dark start of flights (6) followed on the same branch: `BoardFXMoments` (two snapshots in, moments out), `BoardFXMomentStage`. Full-screen scenes for the new looks (`BoardFXShow`, 2027-01-01): staging, the five colours and the seven more (power 7, wipe, tokens, ramp, planeswalker, extra turn, combo) are built and judged as sheets, not yet filmed on the looks or measured on a phone. What each style keeps to itself: MOTION.md, "Each style's own". Phone feel, Android and the web are open. |

## Log

- 2026-09-23 (Claude): Created roadmap, phase 1 timeline/diff/scheduler/director with
  10 portable tests, Canvas overlay in both portrait and landscape boards, haptics,
  viewer-hit shake, Board Effects picker in the menu Display panel, in-game menu and
  Settings sheet. Not yet seen on a device. Next: phone check, tune timings/colors,
  then phase 2 (card flights) starting with extracting the battlefield card view.
- 2026-09-23 (Claude): Phase 2 card motion: `BoardFXDirector.subjects` + `cardMotion`,
  `BoardFXAnchors`, `BoardFXFlight` placements (arc, scale, rotation), tile modifier
  applied at all three `PortraitCardBoundsKey` sites. 12 portable tests. Next: phase 3
  shaders (foil sheen, playable glow, dissolve) in a `.metal` file.
- 2026-09-23 (Claude): Phase 3 first shaders: `BoardFXShaders.metal`, `BoardFXShading`
  modifier; graveyard/exile/unknown departures now burn away in place instead of
  flying off; bounces still fly to the hand. ios-fast preflight 11/11, generic compile
  clean. Next candidates: inspection-card foil, sound (needs Kenney download OK),
  simulator/device visual pass to tune timings and colors.
- 2026-09-23 (Claude): Simulator visual pass with the new `board-fx` preview. Fixed:
  effects lost to post-snapshot main-thread stalls (`BoardFXClock`), viewer/opponent
  life numbers overlapping creature damage (now at the life HUDs in portrait), flights
  now use `ArenaBattlefieldCard` for arrivals/departures. Added Kenney sounds and
  toggle. All six walkthrough steps verified on iPhone 17 Pro simulator (portrait).
  Next: device run with the real engine, landscape check, inspection-card foil.
- 2026-09-23 (Claude): Phases 1–4 merged (#24, #27) and shipped in TestFlight build 13. Next: real-engine game on device, landscape check, inspection-card foil, RealityKit D20 (phase 5).
- 2026-09-23 (Claude, build 14, branch `codex/board-fx-build-14`): Caleb's device notes on
  build 13: life number drawn twice (fixed: `BoardLifeTotal` badge only when effects are
  Off), cast showcase too fast (now 2.4 s with a readable hold), permanents landing before
  their spell finished (handoff pacing + cross-snapshot hold), wanted real attack motion
  (stance, strike flight, impact-timed damage, block tether). Also shipped the "next steps"
  list: hand fan/lift/pulse, commander entrance, turn ribbon, victory/defeat backdrop,
  big-spell flash, inspection foil, legendary edge, color particles. The old center phase
  card became a small pill under the top HUD so it no longer covers combat (UI test
  updated). Prompts: `PromptButtonLabel` renders {T}/mana symbols and {this}, strips XMage
  object IDs (`PromptDisplayText`), long options become full-width rows, primary buttons
  moved from light gold to deep bronze for contrast, the tapped-card ability popup lists
  abilities as full rows, and mode prompts are titled "Choose mode" (new `mode-choice`
  preview fixture). Preview walkthrough now has 10 steps (adds Kozilek commander cast and
  entrance, block, strike). Deferred on purpose: D20 SceneKit → RealityKit (identical
  visuals, SceneKit still supported, would put the start-of-game roll at risk; revisit with
  a real 3D feature) and a tilted 3D table (perspective would misalign touch targets and
  the effect anchors). Next: Caleb plays build 14 on device; tune durations, landscape
  combat pass, then consider RealityKit hero moments.
- 2026-09-24 (Claude): Build 14 work merged (#29) and shipped in TestFlight build 14
  (VALID, Beta App Review APPROVED, Internal + External). Next: Caleb's device notes.
- 2026-09-24 (Claude, build 15 work, branch `codex/board-fx-build-15`, installed directly on
  Caleb's phone, no TestFlight yet): abilities picked in the tap popup now carry the engine
  ability ID and the session answers XMage's follow-up "choose ability" prompt with it
  (exact ID match only, prompt held off screen, shown if anything fails); shortened XMage
  ability labels are completed from the card's rules line; Skip availability no longer
  flickers with the poll loop and a tap during a poll arms and passes after it; the card
  inspector shows detail chips (type, P/T, tapped, counters, keywords) and only shows rules
  text when the real image is not showing; keyword icons fall back to bare keyword lines in
  the engine's current rules text (not menace, which the engine projects); the top bar
  shows a colored "YOUR TURN / X'S TURN · phase" line and glow, the phase pill and turn
  ribbon fly into it, and the life orb glows on your turn; the hand-card lift on touch was
  removed. Next: Caleb's device feedback, then TestFlight when he says it's done.
- 2026-09-24 (Claude, build 16 work on the same branch, installed on Caleb's phone): solo
  Rematch on the result screen (closes and restarts with the same deck, opponents and
  settings; Main Menu closes a finished game without a second prompt); Game Center signs
  in quietly at launch with the phone's account (the sheet only after tapping Sign in);
  Game Center match room: players, host badge, commanders and ready state, deck and name
  editable until Ready, a player's deck is sent only on Ready, the host starts when all
  are ready (lobby timeout 10 min, host rebroadcasts the roster each second, protocol tag
  `room-1`). Not built: Game Center rematch with the same players and reconnect after a
  drop (GameKit real-time matches cannot rejoin; needs a host re-invite design or the
  online relay). Match room not yet exercised with two phones.

- 2026-09-24 (Claude, build 17 work on the same branch, for TestFlight): from Caleb's build
  15–16 notes. Multi-select plans (discard 14, sacrifice N) now answer every one-card
  XMage prompt from one Confirm: the plan's next send waits for the previous answer's
  refresh instead of being dropped by the busy guard (the cause of one card per Confirm),
  and a dropped automatic send now reports an error; selection labels read "Selected N" /
  "Tap to select". Play-land and cast offers carry their ability ID and XMage's follow-up
  "which ability" prompt for MDFC/split/adventure cards is answered with it (row sourceId
  names the half card, so only the unique ability ID is compared). Victory/defeat overlay
  moved above the whole board presentation (edge to edge, closes sheets). Hand and
  battlefield scroll rows use `scrollClipDisabled` plus side-only masks, so glows, stances
  and cost badges are no longer cut. Portrait stack tray in the center strip: top art,
  count, identical consecutive triggers grouped ("Chatterfang trigger ×12"), opens the
  stack inspector. Offline token art: "Sacrifice Food:" wording normalized, and without
  network an exact name/type/color/P-T identity with a single downloaded variant is used.
  Downloads check uses one directory listing (and runs during downloads). Unchanged polls
  are not re-adapted; idle polling backs off to 600 ms. Skip button in the portrait dock
  is a 44pt circle (its capsule used to spill behind the life orb). Engine: the MAD AI
  passes without a search when it has no non-mana playable ability, and stack responses
  cap think time at 2 s (`MobileAICancellation`); new native build required. DEBUG
  previews `stack-tray` and `victory` added. Pre-existing unit failures left as found:
  landscape dock height (since the priority-help line) — the outdated keyword-badge test
  was updated to build 15's intended behavior.
- 2026-09-24 (Claude, build 18 on `codex/board-fx-build-18`, TestFlight 0.1.1 build 16): Caleb asked
  for a Hearthstone/Arena-level pass. Audio: GameAudio.swift plays 54 cues through voice
  pools with pitch variation and per-cue cooldowns (a burst of triggers reads as a flurry);
  menu and table music crossfade and duck under victory/defeat; settings have effects and
  music toggles with volumes; sounds follow the Silent switch (ambient session). Sources:
  Kenney CC0 foley (Casino, Interface, RPG, Impact packs) layered with original synthesis,
  rendered by scripts/audio/build_game_audio.py (numpy/scipy; loudness balanced with a
  phone-speaker weighting and bass harmonics so thuds survive iPhone speakers; report in
  scripts/audio/audio-manifest.json). Board events map to color-identity casts, big-spell
  and commander layers, land/token/creature arrivals, attack/block/strike, death/exile/
  bounce, counters and life; snapshot changes add draws, mana taps and stack resolutions;
  turn bells, choice alerts, error tone, dice, versus, victory and defeat. Menus: the
  gold/serif "arcane" draft was replaced at Caleb's request by the brand from the app icon
  and apps/site/DESIGN.md (charcoal, ember #ff8058, warm white, heavy sans, small-corner
  controls): the icon's mark traced to vector paths (scripts/brand/trace_logo.py, glinting
  sparkle), an ember backdrop with the logo's fanned cards and rising sparks, a floating
  hero commander, ember primary buttons with a shine sweep, a VS medallion on setup and a
  versus intro before the first draw, a themed loading screen with tips, and a branded
  launch screen (scripts/brand/render_mark.swift). Board: the stack tray now lives in the
  dock beside the mana (center strip stays clear), the victory/defeat wash is one
  continuous tint edge to edge, tapped lands keep their art with a tap badge, names
  shrink before truncating, the hand pill is themed. Deck Studio keeps its deliberate
  ivory workspace (press sounds only). Wrapped button styles now apply real styles so
  disabled state survives. Pre-existing: landscape dock height unit test.
- 2026-09-24 (Claude): Build 19 from Caleb's build-16 play-test. Audio: the synthesized
  music and magic layers are gone; every cue is a professional recording rendered by
  scripts/audio/build_game_audio.py (sources in scripts/audio/SOURCES.md, credits in the
  Sound Lab and Resources/Audio/CREDITS.txt). Removed the chatty cues (button clicks on
  most presses, mana taps, stack resolves, opponent turn bell, hand fan); triggers chime
  only for your own abilities; opponents' casts sit lower. Music is whole Kevin MacLeod
  tracks as a playlist per scene, pickable in the Sound Lab (Settings → Sound Lab), which
  also auditions every cue and switches off groups; a music level of zero reads as off.
  Board: attachments tuck behind their creature with named tabs (two, then +N); the
  hold inspector lists each attachment's rules text; opponent bar portraits (commander
  art, gold ring on their turn, spinning ring and "is thinking" while an AI decides, skull
  when out); concede from the game menu (confirmation) with a spectator bar when others
  play on; Arena-style opening hand for XMage's mulligan question; result summary (turns,
  combat damage credited to unblocked attackers, creatures destroyed, top attacker);
  quick chat from your life orb (AI replies sometimes, Game Center relays fixed emote
  IDs); big hits (5+) shake harder with a red edge and larger life numbers. Deck Studio
  covers show commander name and colors when art is not downloaded. Fixed the pre-existing
  landscape dock height test (priority help line is portrait-only). Landscape summaries
  carry the same portraits, thinking ring and quick chat (tap your summary).

- 2026-09-24 (Claude): Build 19 shipped as TestFlight 0.1.1 build 17 (Apple `VALID`, Beta
  App Review `APPROVED`, Internal and External groups; release/RELEASE_0.1.1_BUILD17.md). It was
  built with Xcode 26.6 (iOS 26.5 SDK) because the App Store Xcode 27 needs macOS 26.6+ and
  this Mac is on 26.5. Next: Caleb's phone feedback, then rebuild with Xcode 27 (iOS 27 SDK)
  as build 18 once he installs macOS 26.7 and Xcode 27.

- 2026-09-25 (Claude): The board FX work is ported to Android and shipped in Android build 8
  (release/RELEASE_ANDROID_0.1.1_BUILD8.md). Each iOS FX file has a same-named Kotlin counterpart
  (docs/ANDROID_PARITY.md), so an iOS board change now needs the matching Android change.
  iPhone tables with Android need the next TestFlight build (18), which waits on macOS 26.7 and
  Xcode 27 on this Mac.

- 2026-09-26 (Claude): Playtest fixes from Caleb's 4-player game, on iOS and Android:
  - #41: follow turns and the spectator seat
  - #43: token-copy frames, the fitted inspector and the ability banner
  - #45: row overflow fades and "+N"
  - #46: combat clarity. `FIRST_COMBAT_DAMAGE` plays as a labelled beat, and a blocked attacker
    with no blockers left strikes only with trample.
  - #49: an iOS 27 accessibility fix for card choices
  - All are integrated on `codex/build18-integration` for iOS build 18 and Android build 9.
  - The Metal Toolchain 27A266a is installed for Xcode 27.
  - Shared parity cases: `focus-cases.json`, `spectator-cases.json` and `combat-cases.json`.
  - New previews: `four-player-spectating`, `token-copy-inspection`, `ability-showcase` and
    `first-strike`.
- 2026-10-02 (Claude): Walnut Tavern table, chosen by Caleb from Codex concepts (option A,
  then top-down, no people, no side medallions, mana rail at the bottom).
  - Plate: `blender -b -P scripts/brand/tavern_table.py -- --scale 3 --out-dir build_output/tavern`,
    then `zsh scripts/brand/install_tavern_assets.sh build_output/tavern`. Orthographic camera,
    about 2.5 minutes on the 8 GB Mac under `scripts/dev/heavy.sh`. Inputs live outside the repo
    in `~/Movies/motion-assets/magicmobile-brand/` (`textures/`, `meshy/`, `compass-emblem.png`).
  - Controls: `tavernBoard` environment value (Board/BoardChrome.swift) set by NativeGameView in
    portrait; `TavernMedallion`, `TavernPrimaryButtonStyle`, `TavernStackTab` in BoardChrome.swift;
    `PortraitOpponentStatusBar.tavernBar`, `PortraitBottomCommandBar.tavernLayout`,
    `GameplayActionDock.tavernPart`. Accessibility identifiers and labels are unchanged.
  - Socket positions in `tavern_layout.json` were measured from the iPhone 17 Pro Max simulator;
    other phone sizes crop the plate with scaledToFill and need their own render or tuning.
  - Tests: BattlefieldBackdropTests 3/3; classic theme UI tests passed (portrait stack, life
    change, spectator bar, controls menu); tavern theme passed portrait stack, life change and
    spectator bar. `testPortraitCrowdedBattlefield` and the background matrix fail on the
    Isamaru card "obscured" check with classic and tavern alike, and on main before this work.
  - Next: download the Meshy GLBs into `meshy/` (needs Meshy Pro), re-render plate and sprites,
    tune `TavernMedallion` frame scale to the sprite's hole, add Meshy (CC BY 4.0 if generated
    on the free plan) and Poly Haven (CC0) credits, phone check, then landscape and Android.

- 2026-10-02 (Claude, later): concept-matched tavern layout. Socket points measured from
  the concept plate and kept in `TavernDesign` (Board/BoardChrome.swift) and
  `tavern_layout.json`; controls are placed through the `tavernCanvas` environment value
  (full-screen size) so they land on the plate on any safe-area inset. Meshy Pro models
  were downloaded from the web app into `~/Movies/motion-assets/magicmobile-brand/meshy/`;
  the five made on the free plan are CC BY 4.0 and credited in the Sound Lab credits with
  Poly Haven. glTF imports use quaternion rotation: `_load_template` switches to XYZ before
  turning flat props face-up (-90° about X). No deck on the table (Caleb may drop it).
  Quick chat opens from the chat button now that the medallion opens zones.
- 2026-10-02 (Claude, final for the day): the installed plate is now the Blender + Meshy
  render (no longer the concept painting). Meshes are decimated to 60k faces at load
  (`--max-faces`), so a full 1320x2868 render at 48 samples takes about 10 minutes on the
  A18 Pro Mac (6-core CPU + 5-core GPU, both enabled) instead of 30+. Codex tooled-leather
  pattern (`tooled-leather-pattern.png`, height in alpha) on the red bands; riveted brass
  rails; concept-style gem rail. Tests on the final build: BattlefieldBackdropTests 3/3; UI
  portrait stack, life change, spectator and Sound Lab credits pass on the classic board;
  portrait stack, life change and spectator pass on the tavern board. Not yet: phone check,
  other iPhone sizes (the plate is drawn for 440x956 and stretches elsewhere), landscape,
  Android, the Meshy MCP (needs Caleb's API key).
- 2026-10-02 (Claude, follow-up): Caleb's tweaks. The tavern hand is no longer masked at the
  bottom (the fan's tilted corners show whole cards); the controls ring moved to the
  hourglass's top-right (Skip stays bottom-left); the opponent's hand is a fan of card backs
  above their medallion, one per card up to 20 (the Dynamic Island may cover part of it);
  six Meshy mana gems (`gem-{W,U,B,R,G,C}.glb`, rendered with `--sprites-only` to
  `tavern-mana-*`) sit in the rail and glow in their colour and breathe while that mana is
  floating (`TavernManaGemFace`; no breathing under Reduce Motion). Tests: backdrop unit
  tests and classic portrait stack/life/spectator pass; tavern stack and spectator pass;
  tavern life change failed once on a 5 s wait and passed on rerun.
- 2026-10-02 (Claude, gems and pass button): Caleb found the gems unlike the mana symbols,
  bumping each other, with plate rings showing behind them, and wanted the pass button red
  with a copper ring like the concept. Now all six gems come from one Meshy Pro model
  (`gem-blank.glb`): `seat_crystal` deletes its moulded dome, seats a foil disc and a
  flat-shaded brilliant-cut glass crown in the brass bezel, tinted per colour (`MANA_TINTS`),
  and `import_glyph` raises the app's own mana glyph (`mana-x.svg` minus its disc) in pale
  gold on the table facet. The rail lost its cups (`SocketLip`) and the pass socket its lip.
  In the app the gems are 26 pt, centred on the sockets, with the amount as a badge only
  while mana floats. The pass button is painted art (`pass-button-art.png`, Codex from
  Caleb's porthole reference; no words). Caleb then asked for Hearthstone's end-turn feel:
  `scripts/brand/cut_pass_layers.sh` cuts the art into a still brass ring and the glass
  face (plus a dim bronze back), and `scripts/brand/pass_button_flip.py` renders a real 3D
  disc (both faces, copper edge) turning a full circle in 48 frames
  (`tavern-pass-flip-00…47`, installed with `tavern-pass-ring` by
  `install_tavern_assets.sh`). `TavernPassStage` owns the disc outside the button (whose
  `.id` changes per action) and plays the frames through an `Animatable` view: a tap turns
  it to the waiting face, and it turns back when priority returns (a full spin when you
  keep priority); Reduce Motion swaps faces without the turn. No halo (Caleb: the bright red
  face already says it can be tapped, the dim face that it cannot). No title over it:
  waiting shows the dim face, other actions put their title on a plaque to its left. The button's ring
  matches the life medallion's frame, which shrank (hole 37 → 32 pt; pass socket 48 pt);
  the controls and Skip rings moved out to clear it. Without the flip frames the whole
  painted sprite (`tavern-hourglass-button`) is drawn. Meshy's textured pass button
  attempt (`pass-button-meshy.glb`, an upright trophy) is unused.
- 2026-10-02 (Claude, UI kit): Caleb asked for the pop-ups to match the table. References
  (Codex, from real screenshots plus the v4 concept): `ui-ref/tavern-ui-kit.png` and
  `ui-ref/tavern-popups-in-context.png` under ~/Movies/motion-assets/magicmobile-brand. Kit
  parts: brass trim frame (9-slice), riveted capsule (3-slice, rivets tile), thin capsule,
  coin, bullet and ribbon end caps modelled in Blender (`scripts/brand/tavern_ui_kit.py`),
  the wax-seal close button from a Meshy Pro model (`meshy/wax-seal.glb`), leather (Poly
  Haven), generated seamless parchment and ember glass from the pass face
  (`scripts/brand/tavern_ui_textures.sh`); installed at @3x by `install_tavern_assets.sh` so
  cap insets are in points. SwiftUI pieces live at the end of Board/BoardChrome.swift
  (TavernFill, TavernBrassFrame, TavernCapsuleRim, TavernButtonStyle, TavernTag, TavernCoin,
  TavernRibbon, TavernSheetBackground, TavernPanelTitle, TavernSealLabel, TavernTitleBar,
  TavernPanelChrome, TavernFieldChrome, `.tavernSheet`, `.tavernPlaque`); kept out of a new
  file because `xcodegen generate` would drop the native-link sources. All gated on
  `tavernBoard` and the assets being present; classic boards unchanged; text stays live.
  Applied: casting-cost ribbon and target/combat banners (InlinePaymentPromptBar,
  PromptPill), cost coins and crystal gems in the payment tray, prompt sheets (title bar,
  parchment rows for primary choices, leather rows, oxblood danger, inset sections, search
  slot, leather sheet backing), the compact prompt box, Mulligan/Keep, compact action
  buttons (Victory, AI wait, spectator), Victory panel, zone overlay, card-choice dialog
  (Scry), stack sheet, game log and menu sheets. Not yet: card inspector, game log/menu
  contents, landscape tavern, Android.
- 2026-10-02 (Claude, HUD and system UI): Caleb's next round. Opponent name/turn/priority on a
  leather nameplate in brass (PortraitOpponentStatusBar.tavernBar); the turn banner is a
  leather ribbon with large pennant caps (BoardTurnBanner `tavernBand`). Life medallion hole
  37 → 35.5 pt (bigger, to match the pass button visually); pass socket moved to (366, 877)
  so the controls ring fits at its bottom-right (Skip stays bottom-left); plate re-rendered.
  The stack moved from the right-edge tab to TavernStackTray in the slot under the mana rail
  (TavernDesign.stackTray; same accessibility id board.stack.tray). Non-pass actions name
  themselves on an engraved brass TavernNamePlate on the ring top. Generic costs use a smoky
  crystal (`tavern-mana-generic`, number engraved in the app via TavernGenericGem); tavern
  payment gems are 30 pt. No system UI on the tavern board: TavernMenu (leather pop-over,
  rows close it then act after 0.35 s) replaces the controls, Skip and zone menus;
  `.tavernConfirmation` replaces the new game/quit and concede dialogs (the game menu sheet
  closes first so the dialog shows). Test: testTavernMenusOpenAndTheirRowsAct. Menu/lobby
  references (Codex, from real screenshots): menu-ref/menus-home-and-setup.png and
  menu-ref/menus-decks-and-studio.png; not built yet. Still system: keyboard, photo
  picker, share sheet, permission prompts (iOS does not allow restyling them).
- 2026-10-02 (Claude, menus and build 23): the menus moved to Walnut & Ember from the
  references. BrandUI.swift: palette (walnut canvas, leather surfaces, parchment ink, brass
  border), BrandPanel = TavernPanelChrome, BrandButtonStyle = riveted plaques (ember /
  leather / oxblood), BrandIconButton = brass medallions, brass BrandDivider, serif
  brandTitle, brass monogram in BrandMark, BrandBackdrop over `menu-backdrop-tavern` (Codex
  tavern wall; installed by install_tavern_assets.sh) without the old card fan.
  TavernAppearance.apply() (app delegate) dresses the system controls the setup tests drive
  (segmented: leather/ember/serif; switches: ember; steppers: brass rings; serif nav titles)
  instead of replacing them, so accessibility and UI tests keep their contracts; picker
  menus stay system (not stylable). Deck Studio's palette is parchment and
  DeckStudioButtonStyle forwards to TavernButtonStyle. Home deck label is a parchment plate.
  The capsule rim lost its mid-cap rivets so taller plaques stretch cleanly. Menu suites
  passed except rotation-dependent Deck Studio tests while the simulator's orientation was
  stuck (a simulator restart fixed rotation; the partner-deck landscape test then passed)
  and timing flakes that passed on rerun. Shipped as TestFlight 0.1.1 (23), internal only,
  from `codex/ios-build-23` (stacked on PR #95) with the build 21/22 engine (preflight:
  equivalent-source).
- 2026-10-02 (Claude, build 24, branch `codex/walnut-build-24`): Caleb's build 23 notes.
  Walnut Tavern is the default board (`BoardAppearancePreference.defaultValue`, unknown
  values resolve to it); classic UI tests pin `-magicmobile.boardAppearance arena`. Scryfall
  live images were already on by default for new installs (explicit choices kept). Themed:
  card inspector (TavernPanelChrome, parchment chips), phase cue (leather band, brass frame),
  cast/stack name plate (brass plate in BoardFXOverlay), turn banner. Setup lobby controls are
  TavernToggle / TavernStepper / TavernPicker (BrandUI.swift); each overlays the real control
  nearly invisible so accessibility and UI-test contracts stay; long pickers scroll and open
  on the current choice. Board: the options ring orbits the pass button below Skip, the
  commander medallion mirrors the pass button's inset (tavern_layout.json, plate re-rendered),
  the opponent zones pop-over opens downward, lanes are inset to the mat's stitching
  (`laneInset`), and TavernPhasePlate (turn, step, five pips) replaced the log ring (log is in
  the controls menu). Card frames: Caleb rejected the Meshy filigree frame and chose option B
  of `ui-ref/hs-frames-b.png` (Hearthstone-like arched windows): creatures gold, creature
  tokens walnut, artifacts silver, enchantments rose-gold, lands stone (TavernFrameKind; a
  current creature of any type wears gold). Meshy image-to-3D could not take uploads from the
  in-app browser (no file chooser, localhost and clipboard blocked), so the frames are the
  approved painted art: Codex frames per type on a key colour, keyed and fitted to the
  1 : 1.08 tile by `scripts/brand/card_frames.sh`, which prints each art window for
  TavernFrameKind.window. Medallion pop-overs now start with the player's status as icons
  (PlayerStatusSummary: Phyrexian glyph for poison, energy, experience, rad, tickets, monarch,
  initiative, commander damage taken with the commander's art, red ring near lethal) and the
  cards attached to them; an opponent's pop-over in a pod ends with a swap row that refocuses
  the board without closing; a glance badge beside each medallion shows poison and the worst
  commander damage. New tests: testTavernFramesFollowTheCardsCurrentType,
  testTavernPlayerPopoverShowsStatusIconsAndSwapsOpponents. BoardPolish's "Control/label is
  obscured" failures are the known full-screen accessibility container (real taps work), not
  build 24.
  Shipped as TestFlight 0.1.1 (24), internal only (`IN_BETA_TESTING`, delivery `41ced09a…`),
  from `codex/ios-build-24` (PR #98, stacked on #97) with the build 21/22 engine (preflight
  14/14, equivalent-source). Landscape reference for the next step:
  `ui-ref/landscape-tavern-ref.png` (not built; drop its deck pile and the PASS word).
- 2026-10-02 (Claude, build 25, branch `codex/walnut-build-25` stacked on `codex/ios-build-24`): Caleb's
  build 24 notes. No engine changes (Caleb: "don't do anything against the engine"). Game menu and
  settings panels, chat-free menus, Sound Lab, downloads and the relay table now use the tavern controls
  (TavernToggle with subtitle, TavernSlider, TavernSettingsPanel, brass swatches). Highlights are light
  only on the tavern board: TavernTileGlow behind framed tiles (playable breathes, targets/selection
  steady), attack/block stance glow in BoardFXCardMotionModifier, red glow for an attackable medallion;
  classic boards keep their outlines. Your medallion glows emerald-gold with a crown spark when the
  commander can be cast (TavernCommanderReadyGlow). Keywords stay icons in combat on framed tiles (Caleb:
  Trample stays the icon); tapped stays grey; ability and tapped badges are brass coins. Attachments are
  parchment ribbons above a full-size creature (no shrinking). Off-screen combat markers only for cards
  under 80% visible, as brass coins with a tavern pop-over. Combat undo: the adapter keeps the viewer's
  blockers selectable (XMage's own toggle takes a block back) and the banner has Back
  (combatBackAction). Attack arrows and life changes aim at the medallions (TavernSeatAnchor). Commander
  moment (storyboard `ui-ref/commander-cast-storyboard.png`): rises from the owner's medallion in its gold
  frame through a fire ring and ember stream, firelight halo, parchment ribbon with a wax seal, ember-dust
  landing (BoardFXPainter tableDim/fireRing/emberStream/fireHalo/ribbonBanner). Landscape Walnut Tavern:
  new plate (`tavern_layout.json` "landscape", 956 x 440) with the mat as big as the screen allows (Caleb),
  TavernSockets (portrait and landscape, orientation-aware mapping), tavernLandscapeContent laying the
  landscape centre column on the mat with the tavern top bar and command bar as socket layers. New tests:
  testTavernLandscapeTableKeepsItsControls, testDeclaredBlockerRemainsSelectableSoTheBlockCanBeTakenBack.
  Android plan: docs/ANDROID_PARITY.md "Next: Walnut Tavern".
  Also in build 25: the main menu held sideways is a fixed screen (no scrolling; short screens use a
  smaller mark and a one-line title, then scale to fit), test testLandscapeMainMenuFitsWithoutScrolling.
- 2026-10-02 (Claude, build 26, branch `codex/walnut-build-26`): Caleb's build 25 notes, no engine changes.
  Eight or more identical tokens stay one pile even in combat or targeting (BattlefieldRow.stackThreshold;
  tap = next card, hold = open; frames peek behind a pile) — his game slowed with ~70 squirrels spread out.
  Tile glows and drop shadows are one pre-blurred image (`tavern-tile-glow`, TavernTileGlow) instead of a
  live blur/shadow and animation per tile; fewer text shadows; frame images cached. A tapped target glows
  (glow after the tapped grey). X amount buttons show numbers; ability choices sit in equal-height rows.
  Cast and ability names use the parchment ribbon, shrinking then truncating long names; a commander's cast is
  its one ceremony (entering off the stack is a plain flight; BoardEventTimeline); attack/block declarations
  and departures glow instead of outlining on the tavern board. Walnut app icon installed. Debug previews:
  MAGICMOBILE_PREVIEW_TOKENS, MAGICMOBILE_PREVIEW_AMOUNT. UITestHarness.settleFirstTouch spends the first
  touch on the table edge for board fixtures. Website restyle: PR #101. Android port: in progress on
  `codex/android-walnut-tavern`.
- 2026-10-03 (Claude, Android, branch `codex/android-walnut-tavern` from `codex/walnut-build-26`): Walnut
  Tavern ported to the Compose app, with no engine or iOS changes. The board FX parts:
  - The commander's cast is its one ceremony: `BoardEventTimeline.kt` gives a commander whose cast was seen a
    plain entrance from the stack, and keeps the full moment for a commander with no visible cast. New test:
    `commanderCastIsItsOnlyCeremony`.
  - The tavern commander moment is in `BoardFXOverlay.kt` (table dim, fire ring, ember stream, halo,
    parchment ribbon banner with a wax seal). Ribbon banners fit long names.
  - Declarations glow only: the attack and block stance glow, with no outline lines.
  - Arrows and life changes aim at the medallions (`TavernSeatAnchor`) in both orientations. Landscape
    overlays now measure card bounds from the centre column's origin.

  - Breathing glows share one 20-a-second clock (`rememberBoardBreath`), so a quiet board no longer redraws
    every frame: idle CPU on the emulator went from about 105% to about 45%.

  The portrait and landscape boards were checked on the emulator; phone feel is pending. Details are in
  docs/ANDROID_PARITY.md (log, 2026-10-03).
- 2026-10-04 (Claude): Performance pass. iOS `BoardFXOverlay` timeline capped at 60 fps (ProMotion ran
  card flights at 120 and rebuilt every flying `CardTile` twice as often for no visible gain). Android's
  game-over `GameResultBackdrop` now reads its clock inside the Canvas (`rememberAnimationClock`), so each
  frame redraws instead of recomposing. Effects, timings and the Android board-breath steps are unchanged.
  Not yet felt on a phone.
- 2026-10-05 (Claude): Battery pass. iOS board glows (playable cards, the commander-ready ring, lit mana
  gems) now breathe through `BoardBreath` (AmbientMotion.swift): 30 steps a second on the wall clock
  instead of a repeating animation at the display's rate. The menu mark's glint and `ShineSweep` draw only
  while they show (`BurstTimelineSchedule`). Looks and timings are unchanged; rules are in
  docs/PERFORMANCE_TARGETS.md. Not yet felt on a phone.
- 2026-10-06 (Claude): The starting roll moved onto the tavern table with a real 3D D20 (docs/STARTING_ROLL.md). The
  die, tables and recorded throws are built by `scripts/brand/d20.py` (Blender) and read by both apps as glTF and
  JSON; there is no physics in the apps, a recorded throw is turned by an icosahedral symmetry so it ends on the game's
  number. iOS stays on SceneKit for this small scene (poses are driven by a `CADisplayLink`, not SceneKit's own loop,
  which dropped frames when toggled); Android uses Filament 1.75.1 (1.76+ needs compileSdk 37). The D20 RealityKit
  migration above is still deferred and would only touch `StartingRollTableView.swift`. Phone feel pending Caleb.
- 2026-10-14 (Claude): Caleb saw an opponent's Path to Exile resolve and the turn move on before its showcase
  and the exile had played, because smart auto-pass passed the instant XMage offered priority. The board now
  records until when its held effects play (`BoardPresentationHold`, written in `ingestBoardFX`), and smart pass
  waits for them before passing (at most 4 s, plus up to 150 ms for the board to take in the new snapshot).
  Repeated triggers are abilities, which never hold, so a big trigger stack still resolves at full speed. The
  engine-side Pass After Casting setting is unchanged: your own spell can still resolve while its showcase plays.
- 2026-10-15 (Claude): After build 40 Caleb still saw an opponent's Path to Exile flash by while the next plays ran
  behind its animation. Two causes in the timing: smart pass gave the board only 150 ms to take in a new snapshot, so a
  busy frame could miss the hold entirely; and later groups and snapshots started at a showcase's handoff (0.3 s before a
  spell read ends, 0.16 s into a departure). Now `release` lets a spell read and a departure finish first, the banner
  waits for them, and the ingest window is 1 s. Repeated triggers are abilities and keep their pace.
- 2026-10-19 (Claude): Phase 16, card moments, from Caleb's ask for 3D effects when a counter lands, Path to Exile hits, a
  creature phases out and the like. `BoardFXState.Card` now keeps counters by XMage name, power, toughness and phasing;
  `BoardEventDiffer.permanentChanges` reports control, face, phasing, counters by kind and stat changes the counters don't
  explain (so a +1/+1 counter never also reads as a pump). The pieces are Blender-rendered spin strips (12 frames, 128 px,
  the ring 288 px; about 640 KB for all five) drawn from the Canvas only while their effect plays, so a still board costs
  nothing; Android reads the same PNGs through prepareBrandAssets. The board-fx walkthrough gained steps 10–15
  (Plunderer enters with -1/-1 counters on Kozilek, a charge counter, a pump and a Soldier token, phase out and in, control
  of Kozilek, a transform); the simulator recording showed the exile ring, the -1/-1 ripple, the pump, the token motes,
  the phase bands and the chain. Next: Android emulator walkthrough, phone feel, then hero moments (board wipe, commander
  death).
- 2026-10-19 (Claude): The steal now reads as taking, not giving (Caleb: the chain from the opponent looked like they
  handed the creature over). `controlChanged` runs 1.5 s: the chain shoots from the *taker's* portrait to the card where
  it sat (the overlay keeps each card's rectangle from before its latest move, `movedFrom`/`pullOrigins`), hooks it at
  28 % with a brass burst and the pickup sound, drags it along a shallow arc to its new slot by 72 % (`BoardFXFlight`
  `.pulled` / `Kind.Pulled`; the tile stays hidden until then, `ScheduledBoardFX.landing`), then lets go with the arrival
  glow. Reduced keeps the chain reaching the card's new place and the glow. Tests on both platforms; the simulator
  walkthrough (step 14) shows the pull. Seen in passing: every flight (strikes too) shows ArenaBattlefieldCard's dark art
  placeholder for its first ~0.2 s in the fixture, before the art draws; not new, not yet chased.
- 2026-10-19 (Claude): Arrival sounds say what the card is (Caleb, after looking at Arena and Hearthstone):
  `BoardFXArrivalSound.plan` (BoardEventTimeline, both platforms) gives a basic land its place (Plains wind and a
  bird, Island water, Swamp mud and a frog, Mountain rock, Forest leaves and birds), and anything else a card slam by
  mana value (0-2 light, 3-4 medium, 5+ heavy; commanders heavy, tokens light) with a colour layer per colour (the
  first two, sharing one layer's level; none is a metal clink). Cues due together start on the same audio frame
  (`playTogether`). Preview `MAGICMOBILE_DESIGN_PREVIEW=arrivals` deals 14 cards one by one; its demo video
  (`build_output/animation-clips/8-arrival-sounds-demo.mp4`) was made with `scripts/audio/demo_soundtrack.py`.
- 2026-10-19 (Claude): Arrival sounds, round 13 (Caleb rejected the colour layers and then the wood knock). Lands keep
  their places; nothing else has a knock or a colour. A creature plays its type's voice alone
  (`BoardFXArrivalSound.creatureVoices`: 47 subtypes onto 23 slots, the first listed subtype wins, so a Human Wizard is
  a Human). Several voices in one slot are random variants (`GameSound.variants`, files `creature-<slot>-<n>`; Giants
  share the first two orc files via `fileBase`). A creature with no voice yet lands as a card placed on the table
  (`arrive-creature`, with a soft thud at 5+ mana or a commander). Artifacts, enchantments and planeswalkers have one
  sound each; planeswalkers deliberately get no race (their subtype is a name). Casts sound by card type
  (`BoardFXCastSound`). Picks came from the Tavern Sound Bin artifact (marks in its `picks` db); new voices are
  Pixabay and OpenGameArt CC0 clips under `build_output/audio-sources` (`build_game_audio.py --library`). Next: voices
  for Spirit, Merfolk, Elemental and Soldier tokens, the most common types still on the card sound.
- 2026-10-19 (Claude): Voices lead into the landing (round 14, Caleb: they should play as the card comes in and stop as it
  hits the board, and not be cut off so fast). `BoardFXSound.Cue.endsBy`: a creature voice is due when its card starts
  entering (`fx.delay`) and `GameAudio.play(_:after:endingWithin:)` starts it late enough to finish at `fx.landing`
  (a showcased card from hand lands ~2.05 s in; a voice longer than the entry starts with it). Android reads each
  file's length with MediaMetadataRetriever. Card and land sounds still play at the landing. Voices rebuilt longer
  (`library(gentle:)`, Sonniss slices run into their tails): 0.6-2.0 s instead of 0.4-1.2 s.
- 2026-10-20 (Claude): Arena board mode (phase 17). `BoardFXOverlay(arena:)` drops the centre showcase for every spell but a commander and draws `rays` at the stack card instead; arrivals take the plain flight from the stack point. `BoardTurnBanner` has an `arenaBanner` (slim title on a hairline) and NativeGameView holds effects 0.9 s behind it in Arena. Next: phone feel, then the Android port.
- 2026-10-20 (Claude): Arena battlefield sections. Front row: creatures centred, then a side section for planeswalkers,
  battles and other non-creature permanents (`ArenaFrontSection`); back row: lands, then mana rocks and Treasures.
  `ArenaRowFit` sizes each row at one card size across the full table width, and BattlefieldRow takes `preferredRows`
  from it. Tiles lean with `ArenaTableLean` (the plate's camera). Preview: `crowded-battlefield` with
  `MAGICMOBILE_BOARD_RESOURCE_LAYOUT_UI_TEST=sections`.
- 2026-10-20 (Claude): Arena layout after the current reference game (Caleb's desktop screenshot): a hand that stays
  tucked (a tap or a slide pops one card; carry it up to play) on one touch surface (`ArenaHandTouch`), piles bottom left / top
  right, your medallion above the hand, a standalone side section at the right edge, back-row support right of
  centre, enamel-and-brass phase icons. Build 51 (internal) predates this. Preview hooks: `MAGICMOBILE_ARENA_HAND=open|pop`
  on design fixtures.
- 2026-10-20 (Claude): Arena rollout for build 53. The commander cast no longer plays the Hearth moment: gold rays at the
  stack card, a gold rim and a crown on it. An ability on the stack is an `ArenaAbilityCard` with an `ArenaStackArc` to its
  target (or its source, or a player's medallion). The phase strip always has 8 icons, so main 2 lights. Choices are
  full-table browsers (stack, abilities, scry/surveil/search, modes, questions; see TAVERN_STYLE "Board modes"), studied
  from Arena gameplay frames. Next: phone feel.
- 2026-10-21 (Claude): Arena pace. `BoardFXPace.arena` (BoardEventTimeline.swift) keeps the reference game's timings
  from GAP_ANALYSIS.md §2: your spell 0.35 s onto the stack card, an opponent's revealed for 1.6 s (the stack card grows
  toward the middle, holds, settles: `arenaRevealID`), triggers 0.5 s, arrivals 0.6 s, strikes 0.45 s one after another
  0.38 s apart. A cast the board never saw on the stack shows at the stack card's place for its reveal. Smart pass waits
  for the reveal only. Hearth unchanged. Tests: `testArenaPaceFollowsTheReference`. Next: phone feel with the engine.
- 2026-10-21 (Claude): Arena polish from Caleb's playtest notes (build 55).
  - Cast moment: the light rays are gone. `ArenaStackCard` lands with a settle spring, a bloom of the spell's colour
    behind it (gold for commanders and abilities), a shine sweep and six motes, about 0.55 s, on a `TimelineView` that
    stops. `BoardFXOverlay` paints nothing over the stack card in Arena.
  - Targets: `ArenaStackArc` is now a trimmed shape, from the stack card's upper left edge to every target of a spell
    or ability. `ArenaTargetReticle` (cyan for yours, red for theirs) shows while it waits.
  - Glow border: `ArenaOutlineGlow` follows the tavern frame, the card or the token arch, as the web board's
    `glowCanvas` does.
  - Next: phone feel.
- 2026-10-21 (Claude): Arena board wipes. When three or more permanents leave in one update, they go one after another
  (`BoardFXScheduler.sweepStep` 0.16 s, the whole cascade within `sweepSpread` 1.2 s), and whatever the spell returns
  arrives after them. The caption names the spell and what went (`ArenaSweepRecap`). Smart pass waits for the cascade
  within its 5 s cap; the engine is never slowed. Hearth unchanged. Test: `testArenaBoardWipeLeavesInACascade`.
- 2026-10-31 (Claude): Arena board environments started, app art only. `scripts/brand/arena_board_guide.py` renders the table's true camera as a clearing guide and `scripts/brand/arena_safe_zones.py` checks concepts against the layout (`design/arena-boards/`, uncommitted). Radio Night (Wasteland Outpost) was tried on the real iOS and web boards as a concept plate, nothing shipped. Next, if Caleb agrees: one Blender world with landscape and portrait cameras and ghost cards, then per-theme card light and shadows in the apps.
- 2026-10-31 (Claude): Arena world kit, phase 1. `scripts/brand/arena_world.py` builds a world from `scripts/brand/arena_worlds/<name>.json`: one .blend with Landscape and Portrait scenes on the table's exact cameras (they see different ground, so each has its own set), props placed in board points, and stand-in cards pinned to the camera (`arena_zones.py` `GHOSTS`, checked against iOS 27.2 captures). `qa.json` reports props, ground bumps and moon shadows in the card rows; Radio Night's rough blockout reads zero on all three. Full-size renders take about 25 s each. Next: real materials and props, the pile and hand spots, then per-theme card light and shadows. The repo is public, so Fab sources stay out of it (rendered plates are fine).
- 2026-10-31 (Claude): Arena world kit, phase 2 for Radio Night. Ground blends Poly Haven dry dirt, stones and cracks by the mesh's `open` attribute, props are Meshy (diner, robot), Poly Haven and textured shapes, plants scatter in clusters and keep off hero props, and piles sit on settled ground (`clear` rects). Tried in a temporary app copy on iOS 27.2 with the crowded fixture; not installed in the apps. Assets stay in `~/Movies/motion-assets/magicmobile-boards/`. Next: the corners' density, per-theme card light and shadows (the warm lamp overlay in `ArenaTableBackdrop` is still the tavern's), then web's other plate shapes.
- 2026-10-31 (Claude): Arena world kit, phase 3 on iOS only. `ArenaTableTheme` adds Radio Night beside Walnut (Options → Board → Theme, and the in-game menu), with per-theme plate, front rail, card light and card and pile shadows. Walnut, the default, is unchanged. Android and web still draw Walnut; they need the theme, the plates and web's other shapes.
- 2026-10-31 (Claude): Utopia world started (`arena_worlds/utopia.json`, `arena_props_utopia.py`), with `rake` forced perspective and optional Kuwahara paint. Seats and card rows pass on the 3D build. The Codex repaint of that render (`design/arena-boards/utopia/`) is the look to pursue; it isn't installed in the app and hasn't been tried with cards.
- 2026-10-31 (Claude): Utopia is a selectable iOS theme (repainted plates, warm card shadow, dark glass behind the phase strip on bright tables). Both worlds have a front wall on portrait's hand line. Android and web still draw Walnut. Next: Halloween, then Android and web parity.
- 2026-10-31 (Claude): Halloween is the third selectable world on iOS, built from `docs/ARENA_WORLDS.md`, the permanent rules for every theme. Android and web still draw Walnut.
- 2026-11-01 (Claude): living worlds on iOS. `Board/ArenaWorldLife.swift` + `ArenaWorldFlow.metal` animate Radio Night, Utopia, Halloween and the new Volcano from `Resources/arena-worlds.json` and per-plate mask and glow maps (`scripts/brand/arena_world_motion.py`). Core Animation for light, particles and drifters; small Metal patches on one 24 Hz clock; reactions through `ArenaWorldEvents`, never through SwiftUI. Rests with `BoardActivity`. Radio Night was repainted to match. Not done: ambient sound, a phone heat trace, Android and web.
- 2026-11-01 (Claude): review pass on the living worlds. Fixed noise that collapsed in long games (`arenaHash` folds its lattice, checked with `MAGICMOBILE_WORLD_CLOCK=3000`), a display link that outlived its view, a double texture load for table and rail, a first reaction lost after rest, and a possible stall in `nextDrawable` (one frame on the GPU at a time). Added a bloom under a tapped corner, eased stops on the way to rest, and softer bird shadows. Simulator CPU readings proved too noisy to compare, so the phone trace is still the real heat check.
- 2026-11-01 (Claude): tables are drawn per game by `ArenaTableDraw` (from the match ID, so a resumed game keeps its table). The Theme picker left Options and the game menu; `ArenaTableRow` sits in Quick Match's Advanced and on the Custom Table page. Each world has a quiet loop from `scripts/audio/build_world_ambience.py`, with a World Sounds switch and rows in Sound Lab.
- 2026-11-01 (Claude): piles fan out from the point under the camera (`ArenaLayout.pileLean`) instead of all shifting left, so the opponent's deck no longer leans the wrong way. Far piles stand at 0.6 height and sink by whatever would pass the top of the screen, so a full deck's top card stays in view. iOS, Android and web.
- 2026-11-02 (Claude): the server can change how much a world moves with no build: `WorldMotion` (off, half, or a test that stills half of all games), read through `arenaWorldMotion`. Heat reports name the table and motion of each game, so worlds compare by themselves (`docs/SERVER_CONTROLS.md` "Heat reports").
- 2026-12-01 (Claude): the web board moves past iOS (row 19). `LivingWorld.ts` draws plate, flows, lights, halos, cracks, particles, drifters, edge glows and taps in one WebGL canvas under the cards, at 30 fps live, 6 at rest, none hidden; bloom (UnrealBloomPass, half-float) is the first thing a slow machine loses, then resolution. `BoardVfx.ts` draws effects statelessly from `ScheduledBoardFX` times on two canvases (under the spell card and hand at z 150, over everything at z 701). Traps: quads wound for y down are culled by three.js unless `side: DoubleSide`; a canvas resize clears it even to the same size; three.js loads lazily (130 KB gzip) so the menus don't wait. Next: try in a live engine game and on a phone, tune budgets, then decide which parts iOS takes.
- 2026-12-01 (Claude): second web pass on `claude/web-elevate` (PR 291). A real engine game was played through the new board with `scripts/play.mjs` (13 turns, no console errors; dev server `web-live` in `.claude/launch.json` serves `.vercel-deploy/engine`, and `?debug` now skips the name screen in development). Added: cards with an edge, pointer tilt and sheen and a commander foil (`cardTilt.ts`), a three.js result screen (`world/ResultFx.tsx`), the dark lifting off the table on entry, engine download progress on Play now, `og-image.jpg`, bigger deck boxes on wide shelves. Not done: a larger cast moment with who has passed, an opponent-action strip, world sounds on the web, desktop passes on Ranked, Learn and the Deck Studio, the landing page.
- 2026-12-01 (Claude, row 19 continued): world sounds on the web (each world's iOS air on a loop while its table shows,
  World Sounds in Options and the game menu); the commander foil and card tilt now reach plain tiles (Card Frames off),
  with a stronger sweep; the opponent's action strip wraps to two lines; a spell's peak flash is lower; a slow card face
  shows its name. Watched a recorded engine game with the worlds drawn (`play.mjs --webgl --video`): effects are not
  excessive; only the flash peak was too bright. Victory light seen. Season pass rewards: the sleeve on your library and a
  gilded commander foil. Still not on iOS.
- 2026-12-02 (Claude, row 20): the cast plate and the opponent's action strip on the iOS Arena board. The plate reads
  `priorityPlayerId`, else `waitingOnPlayerId`, so a "you may" question counts as your call; its lit standing breathes on
  `BoardBreath`, and the strip hides itself with one `.task` sleep per line, so neither runs a timer while idle. The strip
  takes the newest worthwhile line since the last one it saw, so a cast and its permanent landing in one update show the
  cast. `ability-showcase` now logs Aurelia's activation, which shows both in the design preview.
- 2026-12-31 (Claude, row 21): attacks and abilities on one shared stage. `BoardFXContext` reads who did what from two snapshots and adds lines, draws and
  tap-downs to the events, Arena only; with no context the scheduler gives exactly what it gave, so the shared parity cases are untouched. Moves are pure functions
  of the effect's time (`BoardFXMoves`), so tiles, flights and hits agree to the frame. Scripted scenes (`BoardFXScenes`), a slow clock (`BoardFXTime`) and
  `board-motion.yml` film them at a tenth of the speed. Next: group 3 of `docs/MOTION.md`, with a `moments` and a `full` scene.
- 2026-12-31 (Claude, row 21, groups 3 to 6): `BoardFXMomentReader` reads turns, untapping, mana, countered spells, moves from pile to pile, shuffles, attachments,
  commander damage, poison and players going out from two snapshots, and `BoardFXScheduler.place` sets them beside the other effects without moving one. Arena only;
  Hearth and the shared parity cases are as they were. Piles and the hand show a card when its flight lands (`BoardFXPile`, `landings`), a row brings in a card that
  something happens to (`BoardFXCardMotion.calls`), the result waits 1.3 s for the last hit (`finaleUntil`). XMage's snapshot has no word for "countered" or "shuffled": both
  are read from the rules text of what resolved, and where that leaves a doubt nothing is shown. Filmed on Radio Night, Observatory and The Gate.
- 2027-01-01 (Claude, row 21, full-screen scenes): `BoardFXShow` picks at most one scene an update from the snapshot and the finished schedule, and lies beside it. `BoardFXShowStage` draws it: five colours (one Metal function each, one rectangle
  a thing), the dark under the stack card and the buttons, a camera as two geometry effects that cancel out for the hand and the buttons, and a ring bent out of one still picture. Upright looks only; Classic and Hearth have `strength` 0.
  Next: film `colours` and `staging` on Ink and Tavern, measure frame time on a phone with 18 permanents a side, then the seven planned scenes in `docs/MOTION.md`.
- 2027-01-01 (Claude): All twelve full-screen scenes are built (`BoardFXSceneArt`, `BoardFXShow`), plus a gold card's turn in each look's own way (`SceneReveal`). Open: film `colours`, `staging` and `masses` on Ink and Tavern, frame time with 18 permanents a side, the cost of the still picture on a phone, Android and the web.
