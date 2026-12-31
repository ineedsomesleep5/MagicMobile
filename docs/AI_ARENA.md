# AI arena and app screens on GitHub's machines

Both are free for this public repository and neither changes anything: they measure. Use them instead of the 8 GB Mac.

| | AI arena | iOS screens |
|---|---|---|
| Workflow | `ai-arena.yml` | `ios-screens.yml` |
| Start | push a branch `ci/arena/<name>` | push a branch `ci/screens/<name>` |
| What runs | the games in `packages/ondevice-engine/tools/ai-calibration/arena.json`, on up to 9 Linux machines with 4 cores (the account has 20, which pull request checks share) | every UI test in a simulator on 5 Macs, and `ScreenTourUITests`, which photographs each page and board |
| Result | the run's summary, and `arena-report` (every game in one CSV) | the run's summary, and `screens-*` (pictures, passed and failed tests) |

- A run in `arena.json` is the arguments of `ai_calibration.py run`, how many games, and over how many machines. `everyDeck`
  gives each machine its own decks and plays them against the references.
- Compare two engines or settings with the same decks and references. The report gives each rate its 95% interval: about 100 games
  tell 50% from 60% apart only half the time, 400 games most of the time.
- Google Colab was considered (Caleb, 2026-12-31): its paid part is GPUs, and XMage is Java that uses only CPU cores.
