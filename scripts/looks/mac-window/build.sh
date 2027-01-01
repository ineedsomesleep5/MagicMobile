#!/bin/zsh
# build.sh [out]: the whole app as a phone-sized Mac window, built from a copy of this checkout. No rules engine, no voice, its own
# identifier and settings, and every address of ours cut off (prep.py). Run it through scripts/dev/heavy.sh: about 4 minutes, then 1.
# Then tour.sh takes the pictures. What it can't show: touch, Dynamic Island, real frame times.
D=${0:A:h}; W=${D:h:h:h}; O=${1:-$W/build_output/mac-window}
export PATH=/opt/homebrew/bin:$PATH DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
mkdir -p $O/src/apps $O/src/packages
rsync -a --delete --exclude .git --exclude node_modules --exclude build_output --exclude .build --exclude '*.xcodeproj' --exclude AgoraStandIn.swift --exclude MacTour.swift $W/apps/ios $O/src/apps/ || exit 1
rsync -a --exclude .git --exclude node_modules --exclude build --exclude .build --exclude target $W/packages/ondevice-engine $O/src/packages/ || exit 1
cp -p $D/*.swift $O/src/apps/ios/MagicMobile/; python3 $D/prep.py $O/src || exit 1
P=$O/src/apps/ios/MagicMobile/Info.plist
/usr/libexec/PlistBuddy -c 'Delete :LSUIElement' $P 2>/dev/null; /usr/libexec/PlistBuddy -c 'Add :LSUIElement bool true' $P
cd $O/src/apps/ios && xcodegen generate --spec project.yml --quiet || exit 1
xcodebuild build -project MagicMobileiOS.xcodeproj -scheme MagicMobile -configuration Debug -destination 'generic/platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath $O/dd ARCHS=arm64 ONLY_ACTIVE_ARCH=YES COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=YES -jobs 4 > $O/build.log 2>&1
c=$?; grep -E "error:" $O/build.log | sort -u | cut -c1-220 | head -30; echo "build ended with $c"; exit $c
