#!/bin/bash
# Turns recordings from board_motion_record.sh into a clip at true speed: board_motion_clip.sh <out.mp4> <film> [<film>]
# <film> is a recording without its ending (dir/attacks-radio-night). Two films stand side by side, before and after.
# Also writes <out>.jpg, a contact sheet: ROWS (default 6) by COLS (default 8) moments of the last film, evenly spread, or
# the moments in AT (seconds, "1.2 1.3").
set -euo pipefail
out=$1; shift
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
slow=10 width=${WIDTH:-432}
cat > "$work/label.swift" <<'S'
import AppKit
let a = CommandLine.arguments, w = Int(a[3])!
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: 44, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.black.setFill(); NSRect(x: 0, y: 0, width: w, height: 44).fill()
let text = NSAttributedString(string: a[1], attributes: [.font: NSFont.systemFont(ofSize: 24, weight: .semibold), .foregroundColor: NSColor.white])
text.draw(at: NSPoint(x: (CGFloat(w) - text.size().width) / 2, y: 7))
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
S
names=(Before After); [ $# -eq 1 ] && names=("${LABEL:-After}")
index=0
for film in "$@"; do
  read -r from to < <(python3 - "$film" <<'P'
import sys
film = sys.argv[1]
start = float(open(film + '.start').read())
steps = [line.split() for line in open(film + '.log') if line.startswith('MMSCENE')]
print(max(0, float(steps[0][1]) - start - 3), float(steps[-1][1]) - start)
P
)
  swift "$work/label.swift" "${names[$index]}" "$work/label$index.png" "$width"
  ffmpeg -v error -y -ss "$from" -to "$to" -i "$film.mov" -i "$work/label$index.png" -filter_complex \
    "[0:v]setpts=(PTS-STARTPTS)/$slow,fps=60,scale=$width:-2[v];[v]pad=iw:ih+44:0:44[p];[p][1:v]overlay=0:0" -an -c:v libx264 -crf 14 -preset veryfast -pix_fmt yuv420p "$work/$index.mp4"
  index=$((index + 1))
done
last=$work/$((index - 1)).mp4
if [ $# -eq 2 ]; then
  ffmpeg -v error -y -i "$work/0.mp4" -i "$work/1.mp4" -filter_complex "[0:v]tpad=stop_mode=clone:stop_duration=3[a];[1:v]tpad=stop_mode=clone:stop_duration=3[b];[a][b]hstack=shortest=1" \
    -an -c:v libx264 -crf "${CRF:-23}" -preset slow -pix_fmt yuv420p -movflags +faststart "$out"
else ffmpeg -v error -y -i "$last" -c:v libx264 -crf "${CRF:-23}" -preset slow -pix_fmt yuv420p -movflags +faststart "$out"; fi
cols=${COLS:-8} rows=${ROWS:-6}
if [ -n "${AT:-}" ]; then
  n=0; for t in $AT; do ffmpeg -v error -y -ss "$t" -i "$last" -frames:v 1 "$work/f$(printf %03d $n).png"; n=$((n + 1)); done
  ffmpeg -v error -y -i "$work/f%03d.png" -vf "crop=iw:ih-44:0:44,scale=240:-2,tile=${cols}x${rows}:padding=4" -frames:v 1 -q:v 4 "${out%.mp4}.jpg"
else
  length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$last")
  ffmpeg -v error -y -i "$last" -vf "fps=$cols*$rows/$length,crop=iw:ih-44:0:44,scale=240:-2,tile=${cols}x${rows}:padding=4" -frames:v 1 -q:v 4 "${out%.mp4}.jpg"
fi
ffprobe -v error -show_entries format=duration,size -of csv=p=0 "$out"
