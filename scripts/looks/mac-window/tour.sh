#!/bin/zsh
# tour.sh <look> <folder> <step@seconds>...: a picture of each step, in build_output/mac-window/shots/<folder>.
#   tour.sh tavern one "board:normal-battlefield@5" "page:home@4" "board:zone-inspection|MAGICMOBILE_PREVIEW_PANEL=human@6"
# SIZE=393x852 or 956x440 sets the window, BURST=n takes n pictures in a row, OUT=... is the folder build.sh built into.
D=${0:A:h}; S=${OUT:-${D:h:h:h}/build_output/mac-window}; look=$1; O=$S/shots/$2; shift 2; mkdir -p $O
steps=(); waits=(); names=()
for s in "$@"; do steps+=("${s%@*}"); waits+=("${s##*@}"); n=${${${s%@*}//:/-}//[|=]/_}; names+=("$look-${n//MAGICMOBILE_/}"); done
A=$S/dd/Build/Products/Debug-maccatalyst/MagicMobile.app
MAC_OUT=$O MAC_SIZE=${SIZE:-440x956} MAC_WAITS=${(j:,:)waits} MAC_NAMES=${(j:,:)names} MAC_BURST=${BURST:-} MAGICMOBILE_TOUR=${(j:,:)steps} \
 MAGICMOBILE_UI_TEST_PREFERENCES=1 MAGICMOBILE_UI_TEST_SOCIAL=1 MAGICMOBILE_PREVIEW_CLEAN=${CLEAN-1} MAGICMOBILE_MUTE_AUDIO=1 \
 $A/Contents/MacOS/MagicMobile --ondevice-setup-ui-test -magicmobile.boardMode arena -magicmobile.look $look -magicmobile.draft.enabled YES -magicmobile.deckArtworkNetworkEnabled YES -deckStudio.cards.layout.v1 Grid \
 -AppleLanguages "(en)" -AppleLocale en_US > $O/$look.log 2>&1 &
p=$!; for i in {1..240}; do kill -0 $p 2>/dev/null || break; sleep 0.5; done; kill $p 2>/dev/null; grep -E "inset|no window|atal" $O/$look.log | tail -20
