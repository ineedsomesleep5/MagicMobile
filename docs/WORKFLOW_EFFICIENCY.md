# Workflow efficiency

## Scope

Improve repeatability and developer turnaround without weakening source review,
native provenance, privacy, signing, runtime acceptance, or distribution gates.
This work does not authorize a new release, engine update, paid runner, dependency,
or deployment. Keep original release evidence and logs recoverable.

## Agent execution contract

- Start with the exact checkout, branch, relevant diff, and a measurable outcome.
- Main agent owns integration and shared files. Each delegate owns disjoint files
  and receives constraints and specific verification criteria.
- Run one heavy local Xcode/Gradle/simulator workload at a time on the 8 GB Mac.
- Compile the integrated UI early, before expensive visual acceptance, and once
  more after integration. Do not confuse parsing or compiling tests with execution.
- Freeze engine inputs before starting native CI. Run independent UI work while
  it builds, but invalidate the candidate if engine inputs later change.
- Use one bounded external-run watcher, not repeated agent/manual polls. Report
  transitions, failures, or required decisions. Stop and diagnose repeated failure.
- Graph lookup is optional when no current index exists; use rg immediately.
  Index creation and freshness maintenance should be evaluated separately rather
  than becoming an ordinary edit prerequisite.

## Heavy-work lock

The Mac has 8 GB. Run every heavy command through `scripts/dev/heavy.sh`, from any
checkout or worktree: Gradle, `xcodebuild`, `swift build`/`swift test`,
`scripts/test_real_engine.sh`, image batch conversions and simulator UI runs.

```sh
zsh scripts/dev/heavy.sh "ios-fast" -- python3 scripts/release/preflight.py run --profile ios-fast
zsh scripts/dev/heavy.sh --stop-gradle "android-unit" -- apps/android/gradlew -p apps/android --offline test
zsh scripts/dev/heavy.sh --status   # "free" or "held by: <label> (pid, since, directory)"
```

- One holder at a time machine-wide: the lock is `/tmp/magicmobile-heavy.lock`,
  shared by every checkout. A waiter prints who holds it, then again every
  2 minutes, and runs as soon as it is free. The command's exit status is returned.
- It is a kernel file lock, so it is released when the holder exits or is
  killed; there is no stale lock to delete. A command whose wrapper was killed
  can keep running, so check `ps` before starting another heavy job.
- `--stop-gradle` runs `gradlew --stop` after the command, still holding the lock,
  so idle Gradle and Kotlin daemons do not sit on memory while Xcode builds next.
- Simulator UI tests take the lock for the whole boot, test and shutdown.
  Never run the Android emulator and an iOS simulator together.

## Entry points

Run from the selected checkout. These examples do not prepare a new version,
dispatch native CI, publish an artifact, or change tester groups.

```sh
# Before an expensive iOS update: inspect, then run fresh sequential early checks.
python3 scripts/release/preflight.py plan --profile ios-fast
python3 scripts/release/preflight.py run --profile ios-fast
# Tooling-only changes do not need app compilation or simulator work.
python3 scripts/release/preflight.py run --profile tooling
# Before dispatching far-calls: is the cheap workflow still byte-equal to its pin?
python3 scripts/release/preflight.py policy-pin

# Offline tool safety tests (temporary fixture repositories only).
python3 -m unittest discover -s scripts/ci -p 'test_*.py' -v
python3 -m unittest discover -s scripts/release -p 'test_*.py' -v
python3 -m unittest discover -s scripts/deck-studio -p 'test_ios_ui_tests.py' -v

# Stage a successful far-calls engine build: download, verify, prepare --apply and
# copy the provenance receipt. Needs gh auth; refuses an existing apps/ios/NativeEngine.
python3 scripts/release/controller.py stage-native --engine-run-id FAR_CALLS_RUN_ID

# Read-only release plan. Requires committed reviewed source and staged inputs.
python3 scripts/release/controller.py plan --platform ios
python3 scripts/release/controller.py status --run-id YOUR_RUN_ID
python3 scripts/release/controller.py status --run-id YOUR_RUN_ID --summary

# Find an existing exact-input iOS engine candidate (read-only GitHub lookup).
# GH_TOKEN must already be configured; do not print it. Use a new manifest path.
python3 scripts/ci/verify_reusable_native.py \
  --output build_output/native-reuse/candidate.json

# Preview a targeted test workflow; does not boot a simulator.
python3 scripts/deck-studio/ios-ui-tests.py plan \
  --preset presentation-smoke

# Saved GitHub timing evidence, analyzed without further network requests.
gh run view RUN_ID --json createdAt,updatedAt,jobs > /tmp/run-timing.json
python3 scripts/workflow-metrics.py /tmp/run-timing.json
```

### Build-9 follow-up: catch failures earlier

1. Integrate delegate changes before preflight. Run the `ios-fast` profile before
   expensive native dispatch or release work. It checks tooling, the generated
   project, standalone Deck Studio compile contracts and portable Swift tests.
   The standalone checks would have caught build 9's missing timeline dependency
   before its late PR failure. Full CI still runs; no gate is weakened.
2. Inspect `nativeDecision` in preflight. It calls the existing conservative
   source verifier, not a new list of loosely matched filenames. Unknown means
   resolve the missing/dirty evidence; it means neither "reuse" nor "rebuild".
   For equivalent source, verify retained native inputs or use the existing
   exact-input GitHub resolver before considering a new build. No network lookup
   or native build is automatically started by preflight.
3. For UI changes, run `presentation-smoke` early through the existing UI harness.
   It selects five existing tests: portrait/landscape searchable library chooser
   (including keyboard), full-screen dashboard inspection/scrubbing/rotation, and
   portrait/landscape MDFC affordances. Use explicit `--only-testing` for additional
   affected cases. This is a regression preset, not all UI acceptance.
4. Freeze app source before final accepted UI tests. Retain one dedicated derived
   data directory and reuse `test-without-building` only while its source, Xcode,
   runner and app fingerprints match. Do not keep polishing during verification.
5. Use controller `status --summary` for release handoffs and retain full receipts.
   Upload and distribution remain separate. Historical completion never proves
   current Apple availability or current-source acceptance.
6. Analyze saved GitHub timing with `workflow-metrics.py`. The report ranks slow
   completed steps and separates skipped work from failed work. Missing timings
   are unknown, not zero-duration successes. It cannot measure model usage or
   infer time savings from one run.

Preflight logs and per-step timing are saved under a fresh `build_output/preflight/`
directory, including when a check fails or is interrupted. A changed source
fingerprint invalidates the overall result. Outputs are development evidence,
not trusted CI receipts. The tooling workflow uses the same entry point and
uploads its logs, reducing drift between local and CI checks. No signing,
simulator boot, engine build, paid runner, dependency or Android work is introduced.

The slow native compilation itself is not sped up by this tooling: build 9's full
ARM64 step took 73 minutes 5 seconds, and the build-20 engine's took 91.6 minutes
(see [current native timings](#current-native-timings-2026-09-27)). These
improvements target unnecessary builds and late failures, not a promised reduction
in genuine compiler time. Measure comparable future updates before claiming an
end-to-end speedup.

The UI helper's `build` command compiles and fingerprints the app, actual test
bundle, resources, sources and Xcode. Its `test` command requires an explicitly
selected, already-booted simulator and a matching build stamp. Neither compilation
nor fixture execution is physical-device or real-engine acceptance.

CI reuse is deliberately limited to trusted successful **main-push** evidence,
with matching source and runner/toolchain identity and a seven-day freshness limit.
PRs and manual runs still execute their checks. Reused evidence is not reissued
with a fresh timestamp. This avoids laundering untrusted PR results into a release
gate, but does not eliminate repeated documentation-follow-up PR runs yet.

The local release controller preserves append-only hashed events and original
logs. iOS upload and distribution are separate checkpoints; a completed upload
must never be repeated to finish distribution. Unknown outcomes stop for exact
reconciliation. Android builds retain their existing source, native, signing and
version gates. Website/server publication and device acceptance remain explicit
release steps, not capabilities inferred from a successful controller command.
See [controller usage and recovery](../scripts/release/README.md) for the explicit
mutation commands. No automatic website or server publisher was introduced.

## Baseline and savings model

Build 7's observed iOS native workflow `35630421619` took about 121 minutes:
roughly 35 minutes of prerequisites/probes, 82 minutes for full native compilation,
and the remainder for artifact preservation. The compiler backport itself took
30 seconds. Unsigned product compilation took about 7.5 minutes, local signing
and upload about 6 minutes, and Apple processing/discovery about 7 minutes.
These overlap in the full release; do not add waiting jobs as active build time.

### Current native timings (2026-09-27)

`magicmobile-far-calls.yml` on `macos-26-intel`, compiler-probe steps from GitHub's
recorded timings:

| Run (engine) | Wall clock | Pre-build steps | Real-JVM step | Native probes | Full ARM64 build |
| --- | --- | --- | --- | --- | --- |
| [36066265586](https://github.com/ineedsomesleep5/MagicMobile/actions/runs/36066265586) (`fb0ea18`, builds 17–19) | 74 min | 8.8 min | 3.8 min | 3.7 min | 56.7 min |
| [36311846082](https://github.com/ineedsomesleep5/MagicMobile/actions/runs/36311846082) (`79de39c`, build 20) | 117 min | 11 min | 8.5 min | 4.7 min | 91.6 min |

Pre-build steps are checkout through `build_jvm.sh` (about 7 minutes of it). The
save/resume engine made both the real-JVM regressions and the native build
longer, so plan on about two hours for an engine-changing far-calls run.

From the CI and release tooling PR (September 27, 2026), far-calls no longer runs
the real-JVM step: the approval job already requires the same-SHA Issue 4 run's
`real-jvm` job to have passed `scripts/test_real_engine.sh`. That removes about
4–9 minutes. The Maven `~/.m2` cache should shorten `build_jvm.sh`'s dependency
download on a warm cache; that saving is not measured yet. The native build step is
capped at 130 minutes and the job at 180, so a hung build fails about 50 minutes
sooner than the old 180/210-minute limits. The Issue 4 gate itself is unchanged,
because it is pinned by `TRUSTED_POLICY_SHA`.

Build 7 needed changed bridge metadata, so skipping its native compilation would
not have been safe. Exact reuse mainly helps future UI-only changes. Some reuse
was already manually possible; automation saves discovery/error recovery and
prevents unnecessary rebuilds rather than making every release 121 minutes faster.

Expected opportunities, not measured post-change end-to-end results:

| Situation | Potential elapsed saving | Condition |
| --- | --- | --- |
| UI-only release that would otherwise rebuild the engine | Up to about 2 hours | Verified matching native inputs and retained artifact |
| UI-only release already reusing the engine manually | Several minutes of coordination | Resolver and resume avoid repeated discovery |
| Unchanged CI jobs on subsequent main pushes | About 7–15 minutes per critical-path repeat | Trusted matching check evidence; PR runs remain fresh and parallel jobs are not additive |
| Interrupted release/distribution | Minutes to much longer | Resume completed work; uncertain uploads require reconciliation |
| Engine-changing release | Modest orchestration/rework savings | Full native checks/build still required |

## Measure the next comparable runs

Record task start/finish, active agent time and model usage when available,
critical-path duration, runner minutes, cache/evidence hit rate, number of native
builds, UI reruns, upload attempts, failures caught, and escaped regressions.
Compare UI-only to UI-only and engine-changing to engine-changing. Preserve
requirements, unresolved errors, checksums, test logs, and acceptance boundaries.
Reduced context or fewer commands alone is not success. Never invent model cost
or token usage when the host does not expose it.
