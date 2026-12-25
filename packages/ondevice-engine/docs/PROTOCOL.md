# In-process and peer protocol v1

## Trusted engine boundary

One UTF-8 JSON request per native call. Maximum input/output 4 MiB, bounded nesting. Integers must retain 64-bit fidelity for revisions. Unknown/missing top-level fields fail.

```
{"protocol":1,"op":"capabilities"}
{"protocol":1,"op":"create","configuration":{"seats":[...]}}
{"protocol":1,"op":"restore","checkpoint":{"path":"/absolute/app/private/game.ckpt"}}
{"protocol":1,"op":"checkpoint","matchId":"...","waitMillis":1000}
{"protocol":1,"op":"cancelCheckpoint","matchId":"..."}
{"protocol":1,"op":"poll","matchId":"...","viewerId":"player-1","after":0}
{"protocol":1,"op":"respond","matchId":"...","viewerId":"player-1","command":{...}}
{"protocol":1,"op":"concede","matchId":"...","viewerId":"player-1"}
{"protocol":1,"op":"record","matchId":"..."}
{"protocol":1,"op":"destroy","matchId":"..."}
{"protocol":1,"op":"shutdown"}
{"protocol":1,"op":"diagnostics"}
{"protocol":1,"op":"clearDiagnostics"}
```

Success: `{"protocol":1,"ok":true,"result":...}`. Failure: `{"protocol":1,"ok":false,"error":{"code":"...","message":"..."}}`. Never send raw Java exception objects or serialized game state.

`diagnostics` is **local host only** and returns `{"report":null}` or the latest
bounded exception text (at most 16,384 Java characters, up to eight causes and
48 frames per cause). Error messages may contain private card information.
It is never included in polls, events, regular failure replies, or guest RPC.
`clearDiagnostics` releases that in-memory report. The diagnostic iOS build
persists only the latest report plus app/OS/time/status metadata, capped at
64 KiB, protected on iOS and excluded from backup. The user reviews, shares or
deletes it explicitly; no automatic upload is added. Diagnostics hold no game state
or action payload; the separate game record ("Game record" below) is the only record of
a game's decisions. Temporary capture is tagged `[DEBUG-native-failure]`.

`concede` concedes the authenticated human seat (`unauthorized_seat` for AI or unknown
seats; `match_unavailable` once the match ended). The request is queued on the match and
XMage's own `GameImpl.concede` runs on the GAME thread: at the next upstream concede check
(every priority and resolution) or within 250 ms if a human seat is waiting for an answer.
The seat's open question is retracted at once (`prompt_retracted` event) and never delivered.
In a pod the remaining players play on; the seat keeps receiving snapshots with its player
`hasLeft: true` and never a prompt, so the app shows it spectating. A player eliminated
normally also leaves this way. Once only AI seats remain, AI think time is capped at the
2-second stack budget so a watched game moves at a readable pace. Capabilities advertise
`"concede": true`; engines without it answer `unknown_operation` (older builds) or
`concede_unavailable` (other backends), and the app then treats leaving as the forfeit.

A configuration has 2–4 unique seats with `seatId`, `name`, `controller: "human"` or `"ai"`, and `deck`, with at least one human. AI seats use actual upstream MAD and are not poll/response recipients. Deck keys are `name`, `main`, `commanders`, optional `companions` and optional `format`: `"commander"` (the default: the pinned XMage Commander validator) or `"draft"` (Commander Draft: one legendary-creature commander, at least 59 more cards with copies allowed, all within its colour identity). Card rows have `count`, `setCode`, `collectorNumber`, optional exact `name`. They do **not** accept `className`, caller-supplied rules or rarity.

AI seats additionally accept optional `aiSkill`, an integer from 1 to 10 matching the pinned
XMage desktop Skill control. Omission means level 1; the app's setup control defaults to level 2.
The thinking budget is upstream's `skill * 3` seconds per calculation. Since engine release A the
mobile AI wrapper (`MobileAICancellation`, `AIDifficulty`) also sets, per skill:

| Skill | Search depth (upstream units) | Deliberate mistake chance |
|---|---|---|
| 1 | 2 (sees one action resolve) | 15% |
| 2 | 3 (two actions) | 10% |
| 3 | 4 (upstream) | 5% |
| 4–10 | `max(4, skill)` (upstream) | 0% |

Upstream depth counts one unit per action and scores the last one before it resolves, so depth 1
would judge every spell while it is still on the stack and never cast one; N plies are depth N+1.
Before release A every skill from 1 to 4 searched depth 4. A mistake is rolled at each fresh
priority search that chose to act (the AI then takes the best other play its search scored that is
no worse than doing nothing, or passes and searches again at its next priority), at each attack
declaration (it holds every creature back, never when its available attackers could be lethal) and
at each block declaration (it blocks nothing, only while the attack would cost under half its
life). The rolls come from a SplitMix64 generator per seat, saved with a checkpoint.

From skill 5 (Diamond) up the AI plays as an expert (`AIDifficulty.expert`, saved with a checkpoint):
- **Attacks** come from `CombatPlanner` instead of upstream's rule (attack only with creatures no single
  blocker can kill). Against a single opponent it scores every attack (every subset up to ten available
  attackers, hill-climbing above that) on the blocks the defender is predicted to make and on the
  crack-back of the defender's whole team on the next turn, in upstream's own life and permanent values,
  and declares the best. With several opponents, attackable planeswalkers or battles, infect, or a
  defender who can't lose, upstream's rule decides.
- **Blocks** start from upstream's, then add chump blocks while the unblocked attack would still be
  lethal, then double blocks on an unblocked attacker that two spare creatures kill while losing less
  value than it is worth.
- **Searches** run a quick two-ply search (at most 2 s) before the full one; when the full search runs out
  of time before scoring any move, the quick search's move stands instead of a pass. The total stays
  within the seat's think time.
Every decision still goes through upstream's legal declarations; nothing reads hidden information.

For calibration, AI seats also accept optional overrides: `aiSearchDepth` (1–10), `aiMistakePercent`
(0–100) and `aiSeed` (any 64-bit integer; omitted means a random seed drawn outside XMage's own
random generator, so shuffles are unaffected). `aiSeed` makes only the mistake rolls repeatable; the
match `seed` ("Game record") seeds the shuffles and every other rules-code draw. AI search choices
still depend on time, so two games with the same seeds can differ; a game record replays one exactly.
The apps send only `aiSkill`. Any of
these on a human seat, or out of range, fails with `invalid_ai_skill`.
Higher levels allow more thinking, not different rules or access to additional private information.
While a stack resolves, an AI that already searched and chose to pass with an opponent's ability (not a
spell) on top passes again without a new search, as long as the turn, step and its instant-speed options
are unchanged and the stack has only shrunk since (a run of sixteen triggers gives it priority sixteen
times). Anything added to the stack, a spell on top, or a change of options means a fresh search.
Human seats reject this field. Invalid values fail rather than silently becoming a different level.

### Save/resume checkpoints (solo games)

A solo game against AI seats can survive the app process being killed, including a
force quit. When the app asks (as the player leaves it), the engine saves the whole
match to a local file; the app offers Resume or Abandon on relaunch and owns the
file's lifecycle (resumable window, deletion, backup exclusion, file protection).
Multiplayer games are not resumable.

- **Capability.** `capabilities` reports `"saveResume": true` only when this build
  can save and read checkpoints. The first call runs a small self-test (a real
  card, a game zone, collections and the RNG through the same writer, SHA-256,
  filter and reader). A native build without serialization metadata fails it and
  reports `false`; the failure is kept in `diagnostics`. `hostMigration` stays `false`.
  `"checkpointOnDemand"` has the same value as `saveResume`: this engine saves only
  when the `checkpoint` op asks. The earlier save/resume engine (iOS build 20,
  Android build 11) wrote a checkpoint at every safe point and answers
  `unknown_operation` to `checkpoint` and `cancelCheckpoint`.
- **Create.** `configuration` accepts an optional `"checkpoint": {"path": "<absolute file path>"}`.
  It fails with `invalid_configuration` unless the configuration has exactly one
  human seat, the path is absolute and its directory exists, and the object has
  only `path`. It fails with `checkpoint_unavailable` when the capability is false.
- **When the engine saves.** Only when asked, and only at a safe point: the first
  question of the human seat's own `priority()` call (step part `PRIORITY`,
  between actions). Nothing is written while the game is simply played, so
  decisions never wait for a write. A request arms a save:
  - if the human is parked at a safe point that is not saved yet, the GAME thread
    writes it from its answer wait (it checks about every 250 ms);
  - if the engine is working (AI turn, resolving), the request stays armed and the
    GAME thread writes at the human's next safe point, **before** that priority
    prompt is published;
  - a question that is not a safe point (targets, payments, mulligans, combat
    declarations and other mid-action questions, or a later question of the same
    `priority()` call after an action attempt) cannot be saved: the request waits
    for the player's answer and is written at the next safe point after it.

  Every write runs on the GAME thread, never concurrently with the rules; the
  file on disk always matches a published priority decision. A safe point is
  written at most once; asking again there answers `saved` at once. One write
  attempt answers the request whether it succeeds or fails; a failure is not
  retried until asked again. The write goes to `path + ".tmp"`, is flushed and
  fsynced (`FileChannel.force`), then renamed atomically over `path`. Each AI's
  retained search tree (`ComputerPlayer6.root`, a whole game copy that a late
  simulation thread may still change) is detached while writing. A failed write
  is recorded in `diagnostics` and in polls; it never ends or blocks the game.
  **Known limit:** a player who leaves mid-action (choosing targets, paying,
  mulliganing, declaring attackers) leaves the request pending, and nothing new
  is saved.
- **Checkpoint op.** `{"protocol":1,"op":"checkpoint","matchId":"...","waitMillis":N}`
  (exactly these fields; `N` from 0 to 1000) arms a save and waits up to `N` ms
  for it. Trusted local API only; it is not synchronized with other ops, so polls
  keep working while it waits. Results:
  - `{"state":"saved","checkpoint":{"sequence":n,"savedAtMillis":ms,"turn":t,"bytes":b,"writeMillis":w}}`:
    written, or the current safe point was already saved (returned at once);
  - `{"state":"pending","waitingFor":"engine"}`: the engine is still on its way to
    the human's next safe point (AI thinking, resolving) or is about to write the
    current one; the request stays armed and the GAME thread writes it there;
  - `{"state":"pending","waitingFor":"player"}`: the human is at a question that
    cannot be saved (see above); the request stays armed until answered or cancelled;
  - `{"state":"failed","checkpointFailure":{...}}`: the write attempt failed (same
    object as in polls);
  - `{"state":"over"}`: the match ended or the human seat left it.

  `waitMillis` 0 only arms the request (or reports `saved`/`over`). Errors:
  `checkpoint_unavailable` for a match created without a checkpoint path (tables,
  multiplayer) or an engine without on-demand saves, `match_unavailable` once the
  match failed or is shutting down, `unknown_match`, and `invalid_request` for
  other fields or a wait outside 0–1000.
- **Cancel op.** `{"protocol":1,"op":"cancelCheckpoint","matchId":"..."}` returns
  `{"cancelled":true}`. It clears an armed request; a write already under way
  finishes first (the op waits for it, about a second at most), so no write starts
  after it returns. It is harmless with nothing armed, for a match without a
  checkpoint path, or after the match ended.
- **Polls.** Additive fields, local metadata only:
  - `"checkpoint": {"sequence": n, "savedAtMillis": <epoch ms>, "turn": t, "bytes": b, "writeMillis": w}`
    describes the latest successful write. It is absent before the first one.
    `sequence` starts at 1 and continues after a restore; a restored match starts with the
    checkpoint it read (`writeMillis` 0) until a requested save writes the next one.
  - `"checkpointFailure": {"code": "checkpoint_write_failed", "message": "...", "atMillis": <epoch ms>, "failedWrites": k}`
    is present only while the most recent write attempt failed (before or after a
    success). The next successful write removes it.
- **Restore.** `{"protocol":1,"op":"restore","checkpoint":{"path":"..."}}` returns the
  same result as `create` (`matchId`, `seats`, `engine`) plus
  `"restored": {"turn": t, "savedAtMillis": <epoch ms>, "sequence": n}`. The match
  keeps its original `matchId`, and its mailbox is new: prompt tokens are new and
  cursors restart at 0, so poll from `after: 0`. The game re-asks the human the
  checkpointed priority decision (upstream `GameImpl.resume` →
  `playPriority(resuming=true)`); any action started after it is gone, and AI
  seats think again, so they may play differently than they would have without
  the interruption. Nothing is written after a restore until the app asks; the
  re-asked decision is a safe point, and requested saves go to the same path with
  the next sequence. Errors:
  - `checkpoint_unavailable`: this build cannot save or restore games;
  - `checkpoint_incompatible`: the header's format version, protocol, upstream
    commit, catalogue hash or engine build identity differs from this engine
    (an app update that changes the engine ends saved games);
  - `checkpoint_corrupt`: missing, truncated or oversized file, extra bytes,
    SHA-256 mismatch, a class the filter refuses, or any read or rehydration
    failure (cause kept in `diagnostics`);
  - `invalid_request` for a malformed request or a relative path, `match_limit`
    while another match exists, `engine_closed` after shutdown.

  A failed restore leaves no match and no running game or mailbox thread.
- **RNG.** The checkpoint holds the state of `mage.util.RandomUtil`'s generator. A
  restore installs it just before the game thread starts, so the draws after a
  restore equal the draws the saved process would have made from that state.
- **File format.** 8-byte magic `MMCHKPT\n`, big-endian u16 format version (1),
  big-endian u32 header length, a UTF-8 JSON header, then the payload: gzip'd
  Java serialization of the game, the seat binding and the RNG. The header holds
  `format`, `protocol`, `upstream`, `catalogueHash`, `engineBuild`, `sequence`,
  `savedAtMillis`, `turn`, `seats` (`seatId`, `name`, `controller`), `payloadBytes`
  and `payloadSha256`. `engineBuild` is generated from the adapter sources, the
  upstream lock and the reviewed upstream patches (`scripts/engine_build_identity.py`).
  Reads go through one `ObjectInputFilter` allowlist (`mage.*`,
  `io.magicmobile.xmage.*` and a fixed list of JDK collection and value types in
  `Checkpoints.java`) with depth, reference, array and byte limits. Proxies and
  serializable lambdas (`SerializedLambda`) are refused; the upstream `Condition` and
  `Predicate` lambdas that game state could hold are named classes
  (`scripts/prepare_upstream.py`). The writer enforces the same allowlist, so the
  engine never saves a file it would refuse to read.
- **Hidden information.** A checkpoint contains every hand and library. It is local
  only: never send it, or its path, to a peer, relay or poll. `HostRouter` never
  forwards `restore`, `checkpoint` or `cancelCheckpoint` (it accepts only the peer
  operations listed below). The engine never deletes checkpoint files (including a
  leftover `.tmp`); the app deletes both when the game ends or the player abandons it.

A response command has exactly:

```
{
 "requestId":"a stable UUID for this logical answer",
 "promptId":"the exact token returned by this prompt",
 "promptRevision":42,
 "answer":{"kind":"boolean","value":false}
}
```

Answer kinds: `boolean`, `uuid`, `string`, `integer`, `integers`, `mana`. Mana values have `playerId` (engine UUID) and `manaType`. Integer-array constraints include element bounds and total bounds. The adapter converts multi-amount arrays to upstream **space-separated** response text.

### Answer actions (standing instructions)

Engines whose `capabilities` list `answerActions` accept an optional `actions` array beside `kind` and `value`.
Each action is one of XMage desktop's own player actions, which `HumanPlayer` already implements; the
adapter applies them on the GAME thread just before the answer itself. They change only how this seat
answers its own later questions. None decides a rule or answers for another player.

| Action | Prompt and answer it needs | What XMage does |
| --- | --- | --- |
| `{"type":"rememberAnswer","scope":"ability"}` | `ASK`, `boolean` | Answers this ability's same question the same way from now on (`REQUEST_AUTO_ANSWER_ID_*`). |
| `{"type":"rememberAnswer","scope":"text"}` | `ASK`, `boolean` | Answers these exact words the same way for any source (`REQUEST_AUTO_ANSWER_TEXT_*`). |
| `{"type":"rememberTriggerFirst"}` | `PICK_ABILITY`, `uuid` | Always puts this card's chosen trigger on the stack first (`TRIGGER_AUTO_ORDER_ABILITY_FIRST`). |
| `{"type":"passUntilStackResolved"}` | priority `SELECT`, `boolean` pass | Keeps passing until the current stack resolves; stops when an opponent adds to it (F10). |
| `{"type":"autoPassAfterCast","enabled":true}` | any | Passes priority right after this player casts a spell (XMage's pass-after-cast setting). |
| `{"type":"resetRememberedAnswers"}` / `{"type":"resetTriggerOrder"}` | any | Forgets every remembered answer, or trigger order. |
| `{"type":"devicePace","hot":true}` | any | Not an XMage action: the phone running the engine is hot, so every AI seat in this match gets half its think time per search (never below the 2 s stack cap) until an answer sends `hot: false`. No rule changes; not saved and not in the game record (a replay runs no AI search). Apps send it only for games the engine runs on that phone, never in ranked games. |

A remembered answer's key is never taken from the client: the engine builds it from the pending prompt's
own `originalId` and `autoAnswerMessage` options, exactly as the desktop client sends them. Unknown or
duplicate actions, extra fields and actions that don't fit the prompt fail with `invalid_response`.
Resets run first. A remembered question is not asked again, so a reset rides on the next answer of any
kind. Remembered answers, trigger order and the preference are rules-state fields of the seat and are
kept in a save. The relay forwards answers unchanged, so guests use the same actions under the host's validation.

`queued` is receipt of the command, not proof of resolution or game legality. Preserve the same request UUID and identical command when retrying an uncertain submission. A fresh prompt uses a new token. Do not replay an old answer against a new prompt.

Poll results contain match/viewer IDs, global revision, phase, viewer snapshot, viewer prompt, bounded viewer events, a resync flag and any terminal failure. Snapshots are always full current per-view projections; events notify changes. A global revision can skip numbers for one viewer without indicating loss.

### Additive CardView presentation metadata

`gameView.canPlayObjects.objects[objectUUID][category]` rows preserve upstream
`id` (ability UUID) and `value` (label), and add `manaAbility: boolean` from current
`ActivatedManaAbilityImpl` objects and `spellAbility: boolean` from current
`SpellAbility` objects in the same playable list. Upstream puts non-basic mana
abilities and modal spell faces in `other`; that category alone classifies neither.
These booleans describe only currently offered abilities and do not parse labels.
Source actions still answer with the object UUID, not the ability UUID. XMage may then ask for an exact
ability, additional cost, or color. Old payloads safely identify only
`basicManaAbilities` as mana during payment. Playability is upstream's offered
action estimate, not proof that a complete payment sequence exists.

The same rows also carry `respondsToStack: boolean` (new in engine release A). It says whether that
play could answer what is pending right now: the stack, or attacks that have not dealt their combat
damage yet (declare attackers, declare blockers and first-strike damage steps). It is a hint for
smart-pass stops, like Arena's "you have a response", never a legality check: every row stays
playable whatever it says. Built from the current ability, target and effect objects
(`StackResponses.java`), never from rules text. A play counts as a response when:

- it can target a stack object, a stack object's source, or a non-player object a stack object
  targets (counters, copies, killing the source, pumping or protecting the target);
- it can target a player a stack object targets and has a protective effect (gain life, prevent or
  redirect damage, protection);
- its source is targeted by a stack object, or it has a sacrifice cost while a stack object targets
  a permanent its controller controls (sacrifice, blink or regenerate in response);
- an untargeted stack object would harm permanents (a sweeper, an edict; drains, discard and cast
  limits do not count) and the play can target any permanent;
- attacks are pending and it is a permanent spell (a flash blocker) or can target an attacking or
  blocking creature;
- it is a permanent spell outside combat with a triggered or non-keyword static ability of its own
  (an enters trigger, a lord);
- it has no targets and an effect other than drawing cards, adding mana or putting a land onto the
  battlefield (unsure, so it counts).

Land plays and mana abilities are never responses, except a mana ability whose source is targeted
or that sacrifices while something threatens its controller's permanents. With an empty stack and
no attack pending every row is `false`. Anything the engine cannot judge (an exception, a row it
cannot match to an offered ability) is `true` while something is pending. Only the seat whose
priority it is gets `canPlayObjects`, so only that seat sees the flag. Older engines omit the field;
clients must then treat every non-mana play as a possible response (today's behaviour).

### Game record

Every match keeps a compact record of its decisions: the seed, seats and decks, every human answer,
every AI choice, concedes and save/resume points (format, names, sizes and server checks:
`docs/cloud/game-record.md` at the repository root). Engines with it advertise `"gameRecord": 1` in
`capabilities` (the record format version); older engines answer `unknown_operation` to `record`.

- **Seed.** `create`'s `configuration` accepts an optional `"seed"`: any 64-bit JSON integer (anything
  else fails with `invalid_configuration`). Omitted, the engine draws one. XMage's process-wide
  generator becomes this match's seeded generator; only rules code on the match's GAME thread draws
  from it (shuffles, coin flips, dice, random choices, the opening player), and libraries start in
  deck order before the opening shuffle. AI reasoning draws from a separate, unseeded source. So the
  same seed and seats deal the same opening hands. For ranked AI games the app should pass the seed
  the server issued with the game's ticket.
- **`record`.** Returns the record as JSON: `format` (`"magicmobile-game-record"`), `version` (1),
  `setup` and `end` (JSON strings), `entries` and `marks` (string arrays), `head` (SHA-256 hash chain,
  lowercase hex), and `broken` only when recording had to stop (the game itself is unaffected). It
  works during the game (`end.state` `"running"`, a best-effort snapshot) and after it ends
  (`"ended"`, complete), until `destroy`. Fetch it after the `ended` phase and before `destroy`.
  A typical game is 0.5–6 k entries, 6–66 KB of JSON and 1–8 KB gzipped; store it gzipped.
- **Privacy.** The record and its seed reveal every hand and library order. It is local-only like
  `diagnostics`: `HostRouter` refuses it for guests, and it must never reach the other side of a
  running online game. The app may keep it with the finished game and upload it with a ranked AI
  result.
- **Checkpoints.** A checkpoint holds the record so far (a few KB more per file). A restored game keeps
  recording and marks the restore point, so a resumed game's record still replays.
- **Replay** runs on the JVM only (`GameReplay`, see the doc above); there is no replay op.

### Stack controllers

Each per-seat snapshot carries `stackControllers`, an object from stack object ID (the same keys as
`gameView.stack` and `stackOrder`) to the engine player ID of that object's controller (the same IDs
as `gameView.players[].playerId` and `enginePlayerId`). Controllers of stack objects are public, so
every seat, including spectating and controlled-player views, gets the same map. It is `{}` with an
empty stack. Older engines omit it; clients then keep their current controller inference.

Visible battlefield CardViews may carry the additive `ABILITY_MENACE` icon with
category `ABILITY` and text `Menace`, derived only from current permanent
abilities. It is omitted for face-down permanents and does not parse printed
rules. Older native icons omit categories; clients may map known pinned
CardIconType names to their upstream categories. No menace asset is implied.

Printed/visible-face costs already use CardView's `manaCostLeftStr` and
`manaCostRightStr` ordered symbol arrays (including hybrid, phyrexian and X).
They are not a payable amount, tax, discount, remaining cost or affordability
signal. Clients must not recover costs from hidden/facedown cards; absent/empty
costs remain absent, not guessed as zero. Split halves remain separate.

## Untrusted multiplayer boundary

The trusted API above must **not** be exposed raw to guests. `HostRouter` accepts a framed `hello`, `poll`, `respond` or `concede` (empty payload, allowed even while the host is suspended), with epoch and monotonically increasing sequence; every other operation, including `validateDeck`, `restore`, `checkpoint`, `cancelCheckpoint` and `record`, is refused before it reaches the engine. Its peer ID is supplied by authenticated GameKit transport, outside the JSON body. The host's binding supplies the seat. Guests cannot create/destroy/shutdown the host engine or select another viewer.

Build identity includes protocol version, upstream commit, catalogue fingerprint and adapter version. It must match before player input. The fingerprint covers constructor/set inventory, so commit+adapter identity must also match; do not treat the catalogue hash alone as all-code equivalence.

`PacketChunk` splits messages into 8 KiB parts. `PacketAssembler` scopes buffers by authenticated peer+message ID, enforces 4 MiB/message, per-peer/global concurrency and aggregate byte quotas, validates indexes and duplicate content, and expires stale assemblies. A bounded chunk layer is not transport authentication or matchmaking.

The production app implements lobby/host election, deck exchange, request/reply correlation, suspension/cleanup and guest UI orchestration in `OnDeviceMultiplayer` and `GameKitTransport`. Portable tests do not establish actual Game Center or multi-phone execution. Guaranteed reconnect, host migration and durable restoration of multiplayer matches remain outside the MVP (solo save/resume is above). The host is trusted with the full game, including hidden information; guest filtering is not host anti-cheat.

### Game Center starting D20 presentation

The iOS lobby's `start` handshake includes one host-generated, validated D20 plan
(`roll`) for all seats and tie rounds. The plan is presentation data, not an XMage
rule change. It is not displayed ahead of each turn. A human's tap sends `rollStep`
with the zero-based next index to the host; the host verifies the authenticated
peer owns that turn and broadcasts `rollAdvance` with that index over reliable
GameKit transport. AI seats advance from the host after the prior presentation
step. Clients advance only in order, and their animation never chooses a face or
the winner. The native starting-player prompt is answered only after the final
shared step has been shown. The app's adapter identity includes `rollstep-2`, so
older clients cannot join this presentation protocol despite sharing XMage inputs.

### Quick chat

Players in a running match may broadcast `{"type":"emote","epoch":"...","emote":"<id>"}`
directly to the other devices. `emote` is one of a fixed set (`hello`, `wellPlayed`,
`thanks`, `oops`, `wow`, `goodGame`); there is no free text. It never reaches the engine or
the host router, carries no seat claim (the receiver maps the authenticated GameKit peer to
its seat's table name), and at most one line per peer per 1.5 s is shown; extra lines are
dropped, not errors. The adapter identity includes `concede-1/emote-1`.

### Turn timer

Phone-hosted tables (Game Center and the relay) have a turn timer so an idle player cannot stall
the others. The host runs it in the app (`TurnClock.swift`, `TurnClock.kt`); the engine and the relay
are unchanged. Each decision a human seat is asked gets 60 seconds, and every phone shows a burning
rope for the last 20. When a decision runs out, the host answers it through the trusted API as passing
would: `boolean true` for a `SELECT` in `priority`, `attackers` or `blockers` mode, `boolean false` to
cancel a `PLAY_MANA` payment or to skip a `PICK_TARGET`, `CHOOSE_ABILITY` or `PICK_ABILITY` question
whose payload says `required: false`. A question with no such answer (a mulligan, a required target,
a choice) gets 20 seconds of grace instead. Each timeout is a strike, a decision the player answers
themselves clears the strikes, and the third straight timeout concedes the seat (`concede`). The clock
pauses while the table is suspended or a phone is away, and until the starting D20 roll has been shown;
it comes back with at least 10 seconds.

The host reads each human seat's prompt with its own `poll` after every revision it announces, when a
clock runs out, and every 5 seconds otherwise, and sends each change to the guests:
`{"type":"clock","epoch":"...","paused":bool,"clocks":[{"seat":"player2","remainingMillis":n,"limitMillis":n,"strikes":k}]}`
(exactly those keys, at most four seats, `limitMillis` up to 120000, `strikes` 0 to 3). Remaining time
travels instead of a deadline, so phones' clocks never need to agree. Only the host may send it.
`apps/android/core/src/test/resources/parity/turn-clock-cases.json` holds the shared cases. The adapter
identity includes `clock-1`.

A player whose rope is burning can ask for **More time** (2026-12-03, web and iOS): 30 more seconds, once a decision and
three times a game, never past the 120-second limit (`limit = min(120, remaining + 30)`). A guest sends
`{"type":"moreTime","epoch":"..."}` (exactly those keys) to the host; the host taps its own seat's pill locally. The host
applies it to the sender's seat and sends the next `clock` packet as usual, so nothing else changes on the wire. The
identity is unchanged: an older host, or Android, drops the unknown packet and the rope runs out as before.

### Players who leave

A table with people plays on when a guest leaves (`TableLeaveRules.swift`, `TableLeaveRules.kt`, `apps/web/src/core/tableLeave.ts`;
2026-10-26). Only the host's phone runs the game, so the host leaving still ends it for everyone (`end` from the host).

- A guest who taps Leave sends `end` as before. Once the game is on, the host no longer fails the table: it concedes that
  seat (`concede`), sends the guest `{"type":"left","epoch":"...","seat":"player3"}` (should it come back to the relay) and
  then the same packet to everyone else, who show "Jed left. The game goes on." The relay's `gone` for a guest (it left or
  did not come back within 90 seconds) is handled the same way. A guest that hears `left` for its own seat ends its game.
- A guest who is away (dropped from the relay, or `presence` suspended) pauses the table as before. After 15 seconds
  everyone else still at the table may vote to go on without them. A guest's vote is
  `{"type":"continue","epoch":"...","seat":"player3"}` to the host; the host counts its own tap too. The host sends the tally
  whenever it changes, `{"type":"vote","epoch":"...","seat":"player3","voters":["player1"],"needed":2}` (exactly those keys,
  seats `player1`…`player4`, at most four voters, `needed` 0 to 4), and `seat` "" with `needed` 0 when no vote is open.
  When every player still at the table has voted, the host concedes the seat and sends `left`. The player coming back first
  clears the vote. One vote is open at a time, for whoever has been away longest.

Packets from a player who left are ignored. The relay identity is unchanged, so a table that mixes builds still works: an
older phone ignores `left` and `vote`, and an older host still ends the table when a guest leaves.
`apps/android/core/src/test/resources/parity/table-leave-cases.json` holds the shared cases.
