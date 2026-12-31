# The ranked model: does the ladder work for a crowd?

2026-12-31, for section 5 of docs/LAUNCH_PLAN.md. **Live since 2026-12-31** (Caleb's go-ahead): `rankedFair` and `rankedWiden`. On the server and still off:
`rankedUnderdogToGold`, which waits for an app that shows it. The fast-win rule (`rankedFastWins`) was turned down and never switched on; `rankedCounter` replaces it ("Fast decks").

## Findings

1. **Choosing each AI for the one player it meets breaks the ladder.** If everybody wins 55 to 65% whatever their strength, rank measures how much
   you play. In the simulator rank follows true strength at 0.77 today and at 0.45 with a personal choice. It can also be cheated: people who lose their first 20
   games on purpose end 8 points above honest ones. So the AI should follow the *ladder place*, as today. Extra pay for beating a favourite doesn't repair it
   (0.43): it pays the weaker player more, which flattens the ladder too.
2. **The simple fix does as well.** Keep today's rules and today's tickets, and add three things: a weekly step that moves each tier's Power toward its target,
   an easier AI after two straight losses, and an opponent of their own for placements. Gold goes from 49% to 57% won, Diamond from 46% to 54%, and the players
   (20 games or more) who ever lose five in a row from 52% to 34%. No app update.
3. **The underdog pip is the ladder's biggest leak.** From Platinum a win is worth one pip, so the bonus for a deck below the tier's bracket doubles it: a bracket 2
   deck climbs as fast winning 37% as others do winning 55%. In the simulator 21% of bracket 2 players end in Mythic, against 5% of bracket 3 players who are
   slightly stronger. Stopping the pip at Gold raises "rank follows strength" from 0.74 to 0.80, more than any other change.
4. **"The decks don't behave as their Power says" is mostly luck and who was playing.** Allowing for each player's strength, 385 games against people fit the
   Power numbers as well as chance would (chi-square 34 over 36 decks). Only Draconic Destruction stands out: 9 of 12 where 4 were expected. Goblin Rabble (15 of 22, 11 expected),
   Rotting Dead, Zombie Tide, Goblin Mob, First Flight and Chaos Incarnate are all within luck.
5. **The AI can't be hard enough for Mythic.** The hardest deck at skill 6 still loses more than half to the people who get there: they win 53 to 72% in every crowd tried, so the 50% target
   can only come from people playing each other.
6. **Exact Power numbers matter less than expected.** With every deck off by 2 more points, the tiers' win rates move by 2 points at most and the order doesn't
   move at all. More arena games are cheap, but they are not what the ladder is waiting for.

**The simulator failed part of its check.** With players as strong as the fit says, it gives 48% won over all; really it is 67%, which only 3% of the runs reach. Four
players stronger by 0.6 bring every number into range, Mythic's 9 of 10 only just. It hardly ever explains why people win *more* in Diamond and Mythic than in
Platinum. So trust the comparison between rules, and not the shares or win rates themselves. In all eleven crowds and worlds tried the proposal came nearer the
targets with fewer streaks of five losses, and ordered players as well as today (within 0.01) or better. That the numbers themselves are unsure is why
the proposal starts from today's numbers and lets real results move them.

## What to switch on, and when

| Step | What | Who sees it | When |
|---|---|---|---|
| 1 | Apply the migration, switches off | nobody | done 2026-12-31: all 7 ranked players got the same ticket as before |
| 2 | `rankedFair` | placements against stronger decks; an easier AI after two losses. All apps, no update | on since 2026-12-31 |
| 3 | `rankedWiden` | people are found sooner and more often. All apps | on since 2026-12-31 |
| 4 | The weekly retune, looked at first | win rates drift to the targets | every Monday, from the first tier with 200 games in a week |
| 5 | `rankedUnderdogToGold` | the extra pip for weaker decks stops at Gold | with the next app release, best at the season change on February 1. It takes something away, so say it in the news banner. Until it is on, steps 2 to 4 make win rates fairer and rank no truer (0.74 against 0.77) |

```sql
update public.app_settings set value = value || '{"rankedFair": true, "rankedWiden": true}', updated_at = now() where key = 'switches';
```

**Watch it live** (service role, SQL editor). Look daily in the first week, then on Mondays.

```sql
select * from public.ranked_fair_week order by fair_tier;       -- 0 Bronze to 5 Mythic, 6 placements: people's win rate beside its target
select * from public.mm_ranked_fair_retune(false);              -- what the weekly step would change
select * from public.mm_ranked_fair_retune(true);               -- do it
select * from public.ranked_fair_changes order by id desc;      -- every step taken, with the numbers before it
```

| Sign | Means | Do |
|---|---|---|
| a tier with 200 games is more than 8 points off its target | the numbers don't fit the crowd | retune now, not Monday |
| Platinum or Diamond at 10 Power and still above target | the AI can't be harder there | nothing: people have to be the opponents (finding 5) |
| placements above 70% or below 50% | new players are stronger or weaker than guessed | retune; one Power is about 7 points |
| one player with many losses under five minutes | losing on purpose | look at the account; it gains little (cases below) |

**Turn it back.** Each switch alone, at once, for every app. The old numbers are untouched in `ranked_ai_tuning`. Points already won stay.

```sql
update public.app_settings set value = value || '{"rankedFair": false, "rankedWiden": false, "rankedUnderdogToGold": false}', updated_at = now() where key = 'switches';
```

## The rules, exactly

The same arithmetic is in `scripts/ranked/ranked_model.py` and the migration. Log-odds; 0.27 is one Power point.

- **The AI of a ranked game:** Power = the tier's band at the division, `low + (high - low) * (division step + 0.5) / 4`, as today. In placements: Power 8.0, skill 2,
  15% mistakes. After two straight losses (against the AI: finished ones, three minutes or longer) 1.3 Power less, until the next win. The app brings one of the
  three nearest decks it didn't meet in its last four games, as today.
- **The weekly step:** `shift = (logit(people's win rate) - logit(target)) / 0.27 / 2`, one Power at most, on 200 games or more; a tier never starts below the one under it.
- **Targets:** Bronze and Silver 65%, Gold 60%, Platinum and Diamond 55%, Mythic 50%, placements 60%.
- **Pips:** as today, but the underdog pip only up to Gold.
- **Person against person:** within 2 steps and 1 bracket at once; 4 steps from 6 seconds; 6 steps and 2 brackets from 12; 8 steps (two tiers) and any
  bracket from 18. The longer of the two waits counts. Rank decides, never a rating from AI games.
- **The win-chance model** (used by the fit and the simulator): `sigmoid(player + player's deck - AI deck - AI level ± 0.42)`, plus for who goes first.

## Fast decks

**Asked** (Caleb, 2026-12-31): should a player have to change commanders after three to five wins in a row, so nobody lives off a deck built to win on turn 4 or 5?
The first answer was a rule that a fourth fast win pays nothing. He turned it down: "i dont want it to earn no points, that makes the game pointless. I like the idea
of just giving them a hard opponent", better still a deck that answers how they win, "like if they are a single voltron commander style then pair them with a heavy
interaction deck".

**It is real, and rare.** Of 329 ranked wins, 25 came by the player's own turn 5. One deck made 16 of them: Fynn, the Fangbearer, 26 of 31 won, half of its
wins by turn 5. All other decks together won that fast 9 times in 303. Long streaks are mostly slow decks played well (19 wins in a row at turn 8).

**The rule** (switch `rankedCounter`, off; `supabase/pending/ranked_counter.sql`). Three wins by the player's own turn 5 in their last ten ranked games against the AI,
and the next opponent is 1 Power stronger and answers their deck. Every win pays in full. Someone who just lost twice is eased instead, never countered, and
placements stay the same for everybody. It looks at the player, so changing decks doesn't reset it; slower games do.

**The answer.** The app counts what the player's deck leans on: creatures, creature tokens, equipment and auras, cards of mana value 2 or less, counterspells. Every AI deck
ships with four numbers: removal, wipes, counterspells, speed (`power.counter` in ai-decks.json). `scripts/ranked/matchups.py --write` makes both those and how much each pairing
is worth, from 10,053 AI games. An answering deck counts as that much nearer the wanted Power, and one of the best three is taken, never one of the last four met.

`python3 scripts/ranked/fast_decks_sim.py`, share who end in Mythic (three crowds; differences of 3 points are luck):

| Rule | One fast deck | Three fast decks, rotated | Honest, one commander | Rank follows the person |
|---|---|---|---|---|
| none | 43% | 37% | 14% | 0.62 |
| change commander after 3 wins | 39% | 43% | 18% | 0.65 |
| the 4th fast win in 10 games pays nothing (turned down) | 10% | 7% | 14% | 0.66 |
| 1 Power stronger, no answer | 38% | 34% | 15% | 0.64 |
| **1 Power stronger with an answer, most decks** | 40% | 32% | 16% | 0.63 |
| **the same, decks full of equipment and auras** | 32% | 29% | 16% | 0.64 |
| 2 Power stronger with an answer, most decks | 38% | 34% | 15% | 0.63 |
| an answer worth 0.5 log-odds, the first guess | 29% | 22% | 16% | 0.67 |

**How sure.** Two things are clear and one is not.

- *Answers exist.* The games are explained about 300 times better with the pairings than without (log evidence +5.8).
- *Which ones* is mostly not proven: no single pairing is past 2.2 sigma, only three AI decks are full of equipment, and an AI plays them, not a person. The signs fit
  common sense: gear loses to removal, wipes and counterspells; tokens lose to wipes and run past spot removal. Weak ones are kept near zero.
- *It is small.* For most decks an answer is worth 0.1 Power (0.03 log-odds), for the three gear decks about 1 Power (0.3). The first guess was 0.5. So the rule makes
  a fast deck's games harder and more varied, but it doesn't stop its climb: about 43% to 40% in Mythic, 32% for gear. More Power hardly helps, since the
  strongest decks in the pool are already there. What would stop it is people as opponents, or paying less, which is turned down.

Guesses in the simulation: one player in ten brings a deck this fast, and it wins by turn 5 in 60% of its wins.

**Switch it on** any time after the migration: an app that doesn't know `counter` brings the deck 1 Power stronger, without the answer. The apps from this branch on bring the answer.

## In the apps

None of this needs a release: the ticket keeps its shape. With the next one:

| Change | iPhone | Android | Web |
|---|---|---|---|
| The underdog pip stops at Gold when the switch `rankedUnderdogToGold` is on (`isOn(..., default: false)`); without it the result screen shows +2 and the server then corrects it to +1 | `RankLadder.apply`, `Ranked/RankLadder.swift:317`; called from `PlayerRecord.swift:328` | `RankLadder.apply`, `Ranked.kt:349`; called at `:848` | `core/rankLadder.ts:313` |
| Search for 20 seconds instead of 40 | `RankedMatchmaker.searchSeconds`, `Ranked/RankedQueue.swift:69` | `SEARCH_MILLIS`, `Ranked.kt:1003` | `core/matchmaking.ts:233` |
| Read `eased` from the ticket, if the Versus screen should say why the opponent is gentler | `PlayerAccount.rankedAITicket`, `PlayerAccount.swift:391` | `RankedAITicket.parse`, `Ranked.kt:801` | `core/account.ts:760` |
| Shared cases: Platinum and Diamond underdog wins with the switch on | `parity/ranked-cases.json` | the same file | the same file |

The title "Giant Slayer" needs one underdog win, so it gets rare; give it to a win against a person a tier up instead.

## The numbers

### Is the simulator right about today?

Four players as strong as the joint fit says today's are, on today's rules, 250 times; each row is sampled at the size of the real one.

| Games | People really won | Simulated | 90% of simulations | Simulations this high |
|---|---|---|---|---|
| Power 7, skill 4 | 55% | 56% | 37% to 76% | 53% |
| Power 8, skill 6 | 63% | 44% | 25% to 65% | 8% |
| Power 9, skill 6 | 90% | 50% | 20% to 80% | 3% |
| every ranked game | 67% | 48% | 36% to 64% | 3% |

Win rate rising from Platinum to Diamond to Mythic, as in the real games: 7% of the 100 seasons that reach Mythic.

The same four, stronger by 0.6 (what "67% overall" asks for):

| Games | People really won | Simulated | 90% of simulations | Simulations this high |
|---|---|---|---|---|
| Power 7, skill 4 | 55% | 65% | 45% to 87% | 81% |
| Power 8, skill 6 | 63% | 55% | 33% to 75% | 27% |
| Power 9, skill 6 | 90% | 60% | 20% to 90% | 10% |
| every ranked game | 67% | 56% | 41% to 75% | 18% |

Win rate rising from Platinum to Diamond to Mythic, as in the real games: 6% of the 188 seasons that reach Mythic.

### Today against the proposal

10,000 invented players, November to January.

| Rules | Bronze | Silver | Gold | Platinum | Diamond | Mythic | Placements | Lost 4 in a row | Lost 5 | Players' win rates | Rank follows strength | same, 40–80 games |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| today | 73% | 65% | 49% | 58% | 46% | 57% | 82% | 72% | 52% | 42% to 71% | 0.77 | 0.79 |
| proposal | 71% | 64% | 57% | 54% | 54% | 65% | 62% | 57% | 34% | 48% to 73% | 0.80 | 0.83 |

"Rank follows strength" is the rank correlation of final place and true strength after 30 games or more: 1 is perfect, 0 is chance.

One change at a time, each row keeping the ones above it, then two that choose the AI for the player:

| Rules | Gold | Platinum | Diamond | Mythic | Placements | Lost 5 | Rank follows strength | same, 40–80 games |
|---|---|---|---|---|---|---|---|---|
| today | 49% | 58% | 46% | 57% | 82% | 52% | 0.77 | 0.79 |
| today, bands retuned weekly | 57% | 53% | 54% | 54% | 83% | 44% | 0.75 | 0.76 |
| + easier after two losses | 58% | 54% | 53% | 55% | 83% | 38% | 0.74 | 0.74 |
| + placements of their own | 58% | 54% | 53% | 56% | 62% | 35% | 0.74 | 0.77 |
| + underdog pip to Gold only (proposal) | 57% | 54% | 54% | 65% | 62% | 34% | 0.80 | 0.83 |
| the proposal with the joint fit as Power | 58% | 54% | 54% | 67% | 62% | 33% | 0.79 | 0.83 |
| personal: nearest the target for this player | 62% | 57% | 57% | 66% | 61% | 30% | 0.45 | 0.59 |
| personal, more pay for beating a favourite | 62% | 57% | 57% | 66% | 62% | 30% | 0.43 | 0.56 |

Where placed players stand:

| Rules | Week | Bronze | Silver | Gold | Platinum | Diamond | Mythic |
|---|---|---|---|---|---|---|---|
| today | 1 | 0% | 17% | 72% | 7% | 3% | 0% |
| today | 4 | 0% | 12% | 60% | 17% | 10% | 1% |
| today | 14 | 0% | 10% | 50% | 11% | 24% | 5% |
| proposal | 1 | 7% | 41% | 44% | 7% | 2% | 0% |
| proposal | 4 | 4% | 32% | 40% | 19% | 4% | 1% |
| proposal | 14 | 5% | 27% | 27% | 25% | 16% | 2% |

How soon place follows strength:

| Rules | 5 games | 10 games | 20 games | 40 games | 80 games | 160 games | 320 games |
|---|---|---|---|---|---|---|---|
| today | 0.43 | 0.59 | 0.72 | 0.78 | 0.79 | 0.78 | 0.73 |
| proposal | 0.51 | 0.59 | 0.73 | 0.83 | 0.86 | 0.87 | 0.87 |

A player needs about 40 games to stand where they belong; after 5 placements the order is half luck under any rule.

### The underdog pip

| Rules | Deck bracket | Win rate | True strength | In Mythic at the end |
|---|---|---|---|---|
| today | 2 | 48% | +0.97 | 21% |
| today | 3 | 55% | +1.08 | 5% |
| today | 4 | 51% | +1.20 | 6% |
| proposal | 2 | 55% | +0.96 | 3% |
| proposal | 3 | 57% | +1.06 | 5% |
| proposal | 4 | 55% | +1.16 | 6% |

A win from Platinum is worth 1 pip and a loss costs 1 (2 for a crushing one in Diamond and Mythic). The bonus makes it 2 to 1, so a bracket 2 deck climbs as fast at a 37% win rate as others do at
55%. The bracket would have to be worth 0.75 log-odds (almost 3 Power) for that to be fair. Declared brackets explain 2 to 3% of results elsewhere.

### By strength and by kind of player

Today, then the proposal:

| Players | Win rate | Usual end | Diamond or Mythic | Mythic | Games to get there (median) |
|---|---|---|---|---|---|
| weakest fifth | 39% | Gold | 12% | 0% | 16 |
| second | 46% | Platinum | 44% | 0% | 41 |
| middle | 50% | Diamond | 68% | 2% | 41 |
| fourth | 56% | Diamond | 86% | 11% | 42 |
| strongest fifth | 65% | Diamond | 96% | 42% | 41 |

| Players | Win rate | Usual end | Diamond or Mythic | Mythic | Games to get there (median) |
|---|---|---|---|---|---|
| weakest fifth | 46% | Gold | 0% | 0% | 37 |
| second | 51% | Platinum | 10% | 0% | 40 |
| middle | 54% | Platinum | 27% | 0% | 37 |
| fourth | 59% | Diamond | 60% | 0% | 52 |
| strongest fifth | 67% | Diamond | 83% | 19% | 49 |

| Group | Players | Games (median) | Win rate | Usual end | Diamond or Mythic | Left on a losing streak |
|---|---|---|---|---|---|---|
| casual | 4466 | 5 | 81% | Gold | 0% | 0% |
| regular | 3256 | 68 | 57% | Platinum | 47% | 7% |
| grinder | 755 | 557 | 47% | Diamond | 86% | 0% |
| quitter | 999 | 49 | 59% | Platinum | 42% | 72% |
| many decks | 471 | 75 | 57% | Diamond | 53% | 7% |

| Group | Players | Games (median) | Win rate | Usual end | Diamond or Mythic | Left on a losing streak |
|---|---|---|---|---|---|---|
| casual | 4463 | 5 | 62% | Silver | 0% | 0% |
| regular | 3254 | 70 | 61% | Platinum | 24% | 4% |
| grinder | 754 | 554 | 52% | Diamond | 70% | 0% |
| quitter | 1004 | 59 | 61% | Platinum | 28% | 60% |
| many decks | 471 | 78 | 61% | Platinum | 28% | 5% |

### When it goes wrong

| Case | Rules | Gold | Platinum | Diamond | Placements | Lost 5 in a row | Rank follows strength |
|---|---|---|---|---|---|---|---|
| As planned | today | 50% | 58% | 47% | 82% | 52% | 0.76 |
| As planned | proposal | 58% | 54% | 54% | 62% | 34% | 0.80 |
| As planned | personal | 62% | 57% | 57% | 62% | 30% | 0.43 |
| Bad Power numbers | today | 55% | 60% | 51% | 83% | 45% | 0.75 |
| Bad Power numbers | proposal | 59% | 55% | 55% | 65% | 33% | 0.80 |
| Bad Power numbers | personal | 62% | 58% | 58% | 64% | 34% | 0.61 |
| Power numbers that mean nothing | today | 60% | 56% | 52% | 81% | 37% | 0.72 |
| Power numbers that mean nothing | proposal | 59% | 58% | 58% | 69% | 37% | 0.81 |
| Power numbers that mean nothing | personal | 64% | 59% | 58% | 69% | 32% | 0.66 |
| 100 players | today | 53% | 65% | 46% | 82% | 43% | 0.63 |
| 100 players | proposal | 55% | 63% | 53% | 65% | 18% | 0.74 |
| 100 players | personal | 64% | 57% | 57% | 63% | 32% | 0.45 |
| A weaker crowd arrives in week 7 | today | 41% | 53% | 42% | 74% | 55% | 0.79 |
| A weaker crowd arrives in week 7 | proposal | 57% | 51% | 53% | 50% | 29% | 0.78 |
| A weaker crowd arrives in week 7 | personal | 59% | 55% | 56% | 51% | 27% | 0.49 |
| Half the games against people | today | 50% | 54% | 46% | 69% | 55% | 0.76 |
| Half the games against people | proposal | 54% | 51% | 53% | 58% | 45% | 0.81 |
| Half the games against people | personal | 57% | 53% | 54% | 58% | 45% | 0.72 |
| Half against people, a pip more for beating someone a tier up | today | 50% | 54% | 45% | 69% | 56% | 0.77 |
| Half against people, a pip more for beating someone a tier up | proposal | 54% | 51% | 52% | 58% | 47% | 0.80 |
| Half against people, a pip more for beating someone a tier up | personal | 57% | 53% | 53% | 58% | 48% | 0.69 |
| Most players leave on losing streaks | today | 51% | 60% | 49% | 81% | 45% | 0.77 |
| Most players leave on losing streaks | proposal | 59% | 54% | 55% | 63% | 28% | 0.78 |
| Most players leave on losing streaks | personal | 62% | 57% | 58% | 62% | 26% | 0.45 |

People who play the system (final points; Platinum starts at 48, Diamond at 64, Mythic at 80):

| Who | Rules | Players | Win rate | Points at the end | Mythic | Games to Diamond |
|---|---|---|---|---|---|---|
| Honest regular players | today | 1043 | 56% | 60 | 10% | 42 |
| Honest regular players | proposal | 1050 | 60% | 56 | 1% | most never |
| Honest regular players | personal | 1039 | 60% | 56 | 1% | most never |
| Lose their first 20 games on purpose | today | 108 | 49% | 49 | 2% | most never |
| Lose their first 20 games on purpose | proposal | 112 | 53% | 52 | 0% | most never |
| Lose their first 20 games on purpose | personal | 113 | 62% | 64 | 8% | 68 |
| Lose twice whenever a loss is free | today | 122 | 54% | 60 | 11% | 43 |
| Lose twice whenever a loss is free | proposal | 122 | 57% | 56 | 0% | most never |
| Lose twice whenever a loss is free | personal | 122 | 59% | 58 | 1% | most never |
| Smurfs (a very strong player, new account) | today | 94 | 79% | 81 | 48% | 25 |
| Smurfs (a very strong player, new account) | proposal | 92 | 80% | 72 | 21% | 36 |
| Smurfs (a very strong player, new account) | personal | 90 | 73% | 65 | 12% | 46 |

### Person against person

| Players joining a minute | Rule | Meet a person | Average wait | Stronger side wins (average) |
|---|---|---|---|---|
| 0.1 | today | 5% | 38 s | 62% |
| 0.1 | widening | 5% | 19 s | 64% |
| 0.5 | today | 20% | 34 s | 61% |
| 0.5 | widening | 21% | 18 s | 63% |
| 2 | today | 55% | 23 s | 61% |
| 2 | widening | 55% | 13 s | 63% |
| 10 | today | 90% | 10 s | 61% |
| 10 | widening | 92% | 7 s | 62% |
| 60 | today | 100% | 2 s | 61% |
| 60 | widening | 100% | 3 s | 61% |

### Other guesses about the crowd

| Crowd | Rules | Gold | Platinum | Diamond | Mythic | Lost 5 | Rank follows strength | Points off target |
|---|---|---|---|---|---|---|---|---|
| the default | today | 49% | 58% | 46% | 56% | 55% | 0.77 | 7.7 |
| the default | proposal | 58% | 54% | 54% | 66% | 32% | 0.79 | 1.9 |
| much weaker players | today | 34% | 48% | 37% | 48% | 77% | 0.80 | 20.4 |
| much weaker players | proposal | 52% | 52% | 52% | 53% | 42% | 0.81 | 4.9 |
| weaker | today | 40% | 51% | 42% | 53% | 66% | 0.80 | 13.4 |
| weaker | proposal | 56% | 52% | 53% | 60% | 34% | 0.79 | 2.9 |
| stronger | today | 61% | 65% | 52% | 62% | 40% | 0.75 | 6.4 |
| stronger | proposal | 61% | 56% | 56% | 69% | 28% | 0.81 | 3.0 |
| everyone alike | today | 54% | 58% | 45% | 50% | 55% | 0.59 | 7.3 |
| everyone alike | proposal | 59% | 55% | 54% | 59% | 35% | 0.65 | 1.1 |
| very different | today | 43% | 61% | 49% | 64% | 51% | 0.88 | 10.9 |
| very different | proposal | 57% | 53% | 54% | 72% | 34% | 0.89 | 4.0 |
| decks matter more | today | 46% | 59% | 46% | 63% | 54% | 0.83 | 10.1 |
| decks matter more | proposal | 56% | 53% | 54% | 72% | 31% | 0.82 | 3.6 |
| AI skill makes no difference to people | today | 47% | 60% | 52% | 59% | 51% | 0.80 | 7.8 |
| AI skill makes no difference to people | proposal | 58% | 54% | 55% | 68% | 32% | 0.79 | 2.3 |
| AI skill counts double | today | 53% | 56% | 42% | 54% | 59% | 0.74 | 8.8 |
| AI skill counts double | proposal | 56% | 54% | 54% | 61% | 41% | 0.82 | 2.1 |
| another draw of the decks | today | 59% | 56% | 49% | 58% | 46% | 0.77 | 4.4 |
| another draw of the decks | proposal | 60% | 54% | 55% | 67% | 28% | 0.81 | 1.7 |
| and another | today | 56% | 55% | 48% | 56% | 50% | 0.77 | 4.8 |
| and another | proposal | 59% | 54% | 54% | 65% | 33% | 0.81 | 1.4 |

`--crowds` prints the personal choice too: rank follows strength at 0.29 to 0.63.

## Decks and AI levels: how sure is each number?

`python3 scripts/ranked/joint_fit.py fit` prints all 62 decks. 10053 AI games, 385 games against people, with the whole arena run of
2026-12-31. (The season tables above were made with 91 games fewer.)

| AI level | Strength against skill 4 (95%) |
|---|---|
| skill 1, 15% mistakes | -1.05 ± 0.21 |
| skill 2, 15% mistakes | -0.48 ± 0.17 |
| skill 3, 10% mistakes | -0.20 ± 0.15 |
| skill 4, 0% mistakes | +0.00 ± 0.00 |
| skill 6, 0% mistakes | +0.21 ± 0.15 |

| Deck | Bracket | Power against people (95%) | In the AI's hands (95%) | AI games | People: AI won | More AI games | Games against people |
|---|---|---|---|---|---|---|---|
| ai-krenko-mob-boss-exhibition | 1 | 10.3 ± 2.8 | 8.3 ± 1.7 | 60 | 15 of 22 | 33 | 25 |
| ai-tergrid-god-of-fright-optimized | 5 | 9.4 ± 3.9 | 9.4 ± 1.5 | 93 | 0 of 0 | 13 | 46 |
| draconic-destruction | 2 | 9.0 ± 2.9 | 6.1 ± 0.8 | 786 | 9 of 12 | 0 | 29 |
| ai-edgar-markov-upgraded | 4 | 6.4 ± 2.7 | 7.1 ± 1.7 | 60 | 7 of 24 | 30 | 23 |
| first-flight | 2 | 5.7 ± 2.8 | 6.5 ± 0.6 | 2222 | 4 of 19 | 0 | 26 |
| ai-krenko-mob-boss-core | 2 | 5.5 ± 2.9 | 6.3 ± 0.9 | 472 | 3 of 16 | 0 | 30 |
| grave-danger | 2 | 5.3 ± 2.6 | 5.5 ± 0.6 | 2089 | 7 of 25 | 0 | 21 |
| ai-tiamat-core | 2 | 5.2 ± 3.0 | 6.8 ± 1.4 | 120 | 2 of 15 | 0 | 31 |
| ai-wilhelt-the-rotcleaver-upgraded | 3 | 4.8 ± 3.3 | 5.1 ± 1.7 | 60 | 2 of 11 | 35 | 38 |
| chaos-incarnate | 2 | 3.9 ± 2.9 | 4.1 ± 0.9 | 478 | 4 of 19 | 0 | 29 |
| ai-wilhelt-the-rotcleaver-core | 2 | 3.5 ± 3.2 | 4.0 ± 0.7 | 1328 | 1 of 9 | 0 | 36 |
| ai-muldrotha-the-gravetide-upgraded | 3 | 1.4 ± 4.1 | 1.4 ± 1.8 | 93 | 0 of 0 | 43 | 47 |
| ai-zedruu-the-greathearted-core | 2 | -1.9 ± 4.3 | -1.9 ± 2.2 | 79 | 0 of 0 | 65 | 49 |

- "Against people" can't get narrower than about ±3.6 Power from AI games alone, however many: a deck may stand 1.9 Power from its AI rating in people's hands
  (`joint_fit.py study`). Only games against people narrow it: 20 to 50 a deck.
- Is a deck's strength against people different at all? The evidence is thin: chi-square 34 over 36 decks, and the games are explained about equally well with no such difference (`study`: 0.3 log
  evidence apart; 3 would be clear). The fit still allows for it, which makes the ranges wide on purpose.
- AI-vs-AI strength does carry over to people: assuming none at all explains the games about ninety times worse.

### Every week

```bash
gh run download <run> -n arena-report -D /tmp/arena && cp /tmp/arena/arena.csv docs/cloud/arena-results/<date>.csv
python3 scripts/ranked/joint_fit.py export     # ranked-model.json, for the simulator (a test checks that it is fresh)
python3 scripts/ranked/joint_fit.py fit        # the table
python3 scripts/ranked/joint_fit.py arena --seed <yyyymmdd> --out packages/ondevice-engine/tools/ai-calibration/arena-next.json
```

The order written now is 1,152 games in 6 runs: 16 to 80 for each of the 39 decks whose AI-vs-AI strength is known to worse than ±1.5 Power, none for the
other 23. To run it, copy it over `arena.json` on a `ci/arena/<name>` branch. Give each week its own seed, or the games repeat. While a run is still
playing, `--planned arena.json` leaves its games out.

A better export of people's games, with the AI's level, so the levels can be measured against people too. Save it in `docs/cloud/ranked-results/` in place of the
older file and remove `docs/cloud/ranked-live/deck-totals-*.csv`:

```sql
with p as (select user_id, 'player' || dense_rank() over (order by min(played_at), user_id) label from public.player_games group by user_id)
select p.label player, g.mode, coalesce(g.commanders[1], '?') human_commander, g.opponents->0->>'name' ai_deck, a.ai_skill, a.ai_mistakes,
       count(*) filter (where g.result = 'win') human_wins, count(*) filter (where g.result = 'loss') ai_wins, count(*) filter (where g.result = 'draw') draws
  from public.player_games g join p using (user_id)
  left join lateral (select x.ai_skill, x.ai_mistakes from public.ranked_ai_games x
                      where g.mode = 'ranked' and x.user_id = g.user_id and x.result = g.result
                        and x.settled_at between g.played_at - interval '10 minutes' and g.played_at + interval '10 minutes'
                      order by abs(extract(epoch from x.settled_at - g.played_at)) limit 1) a on true
 where jsonb_array_length(g.opponents) = 1 and (g.opponents->0->>'ai')::boolean
 group by 1, 2, 3, 4, 5, 6 order by 1, 2, 3, 4;
```

## Limits: what the simulation cannot say

- **Who turns up.** The average strength, its spread, games a day and when people quit are guesses. The comparison holds for every crowd tried above; the shares
  per tier don't.
- **How it feels.** Quitting is an assumption put in, not a result. "Fewer people leave" follows from fewer losing streaks and nothing else.
- **Why people win more, not less, in Diamond and Mythic.** The simulator almost never gives that order. It may be who gets there (one or two strong players with
  their best deck; 10 games in Mythic), or skill 6 and Power 8 to 9 may not trouble people the way they trouble another AI. The export above decides it.
- **People getting better,** changing decks after a loss, or picking a deck against the AI's usual ones. None of it is in the model.

## Files

| File | |
|---|---|
| `scripts/ranked/ranked_model.py` | the rules, today's and proposed, as plain functions |
| `scripts/ranked/season_sim.py` | the season; `--rules`, `--cases`, `--crowds`, `--queue` print the tables above |
| `scripts/ranked/joint_fit.py` | the fit, what it is sure of, and the next arena order |
| `scripts/ranked/matchups.py`, `scripts/ranked/fast_decks_sim.py` | which decks answer which, and what that does to fast decks |
| `scripts/ranked/test_ranked_model.py` | `python3 -m unittest scripts/ranked/test_ranked_model.py`, 10 seconds |
| `supabase/migrations/20261231190140_ranked_fair_match.sql`, `supabase/tests/ranked_fair_match.sql` | the migration and its test |
| `supabase/pending/ranked_counter.sql`, `supabase/tests/ranked_counter.sql` | the rule for fast decks (not applied) and its test |
