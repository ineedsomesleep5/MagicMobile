#!/bin/bash
# Films one scripted board scene (BoardFXScene) on a booted simulator: board_motion_record.sh <app> <scene> <out dir> [table] [level]
# A table that is a look's name (ink, modern, arcana, tavern, ember, observatory, gate) films that look on its own table.
# The scenes "moments" and "pages" are a look's own motion instead of a board scene (apps/ios/MagicMobile/LookFilm.swift).
# The effects' clock (MAGICMOBILE_BOARD_FX_SLOW) and the simulator's own Slow Animations both run ten times slower, so a slow
# Mac still draws every frame. <scene>.log has "MMSCENE <unix time> <step>" lines and <scene>.start when the film began;
# scripts/ci/board_motion_clip.sh cuts and speeds it up.
set -euo pipefail
app=$1 scene=$2 out=$3 table=${4:-radio-night} level=${5:-full}
bundle=com.calebfeliciano.magicmobile
mkdir -p "$out"
look=today
case $table in ink|modern|arcana|tavern|ember|observatory|gate) look=$table ;; esac
name=$scene-$table; [ "$level" = full ] || name=$name-$level
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 || true
xcrun simctl install booted "$app"
log=$out/$name.log; : > "$log"
export SIMCTL_CHILD_MAGICMOBILE_DESIGN_PREVIEW=board-fx SIMCTL_CHILD_MAGICMOBILE_BOARD_FX_SCENE=$scene SIMCTL_CHILD_MAGICMOBILE_BOARD_FX_SLOW=10
# Vision can't find heads in the Simulator: where they are in these pictures (Looks/ArtHeads.swift).
export SIMCTL_CHILD_MAGICMOBILE_HEADS=$(cd "$(dirname "$0")/../.." && pwd)/apps/ios/MagicMobileUITests/heads.txt
launch=()
if [ "$scene" = pages ]; then
  unset SIMCTL_CHILD_MAGICMOBILE_DESIGN_PREVIEW
  export SIMCTL_CHILD_MAGICMOBILE_UI_TEST_SOCIAL=1 SIMCTL_CHILD_MAGICMOBILE_UI_TEST_PREFERENCES=$(uuidgen) SIMCTL_CHILD_MAGICMOBILE_PREVIEW_CLEAN=1
  launch=(--ondevice-setup-ui-test -magicmobile.boardMode arena -magicmobile.draft.enabled YES)
fi
# The scene waits for the word that the recorder runs (LookFilm.warmup), however slow the Mac is today; this is its longest wait.
export SIMCTL_CHILD_MAGICMOBILE_BOARD_FX_WARMUP=600 SIMCTL_CHILD_MAGICMOBILE_MUTE_AUDIO=1
xcrun simctl launch --terminate-running-process --stdout="$log" --stderr="$out/$name.err" booted "$bundle" ${launch[@]+"${launch[@]}"} \
  -magicmobile.deckArtworkNetworkEnabled YES -magicmobile.arenaTable "$([ "$look" = today ] && echo "$table" || echo radio-night)" -magicmobile.look "$look" -magicmobile.boardEffectsLevel "$level" \
  -magicmobile.portraitModeEnabled YES
sleep 6
for verb in -s -p; do
  if [ $verb = -s ]; then xcrun simctl spawn booted notifyutil -s com.apple.UIKit.SimulatorSlowMotionAnimationState 1
  else xcrun simctl spawn booted notifyutil -p com.apple.UIKit.SimulatorSlowMotionAnimationState; fi
done
never() { echo "$1"; tail -20 "$out/$name.err"; xcrun simctl io booted screenshot "$out/$name-stuck.png"; exit 1; }
for ((i = 0; ; i++)); do
  grep -q '^MMREADY' "$log" && break
  [ $i -gt 400 ] && never "the app never got ready"
  sleep 0.5
done
# The pictures of the scene load.
sleep 20
xcrun simctl io booted recordVideo --codec=h264 --force "$out/$name.mov" 2> "$out/$name.rec" & filming=$!
for ((i = 0; ; i++)); do
  grep -q 'Recording started' "$out/$name.rec" && break
  [ $i -gt 600 ] && never "the recorder never started"
  sleep 0.1
done
python3 -c 'import time;print(time.time())' > "$out/$name.start"
for ((i = 0; ; i++)); do
  grep -q '^MMSCENE' "$log" && break
  [ $i -gt 120 ] && never "the scene never started"
  xcrun simctl spawn booted notifyutil -p com.calebfeliciano.magicmobile.film
  sleep 0.5
done
until grep -q '^MMSCENE .* end' "$log"; do sleep 1; kill -0 "$filming" || { cat "$out/$name.rec"; exit 1; }; done
sleep 1
kill -INT "$filming"; wait "$filming" || true
cat "$out/$name.rec"
# The recorder's file is ten times what it needs to be.
command -v ffmpeg >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install -q ffmpeg || true
if command -v ffmpeg >/dev/null; then
  ffmpeg -v error -y -i "$out/$name.mov" -vf scale=720:-2 -fps_mode passthrough -an -c:v libx264 -crf 15 -preset veryfast "$out/$name-small.mov"
  mv "$out/$name-small.mov" "$out/$name.mov"
fi
ls -lh "$out"
