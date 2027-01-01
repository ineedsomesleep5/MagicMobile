#!/bin/bash
# Turns recordings from board_motion_record.sh into a clip at true speed: board_motion_clip.sh <out.mp4> <film> [<film>]
# <film> is a recording without its ending (dir/attacks-radio-night). Two films stand side by side, before and after.
# FROM="3 4" starts each film at its own step, STEPS=7 stops after that many.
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
here=$(dirname "$0")
# Step by step, so two films that ran at their own pace stay side by side: the one that has less to show waits.
python3 - "$here" "$work" "$slow" "$width" "$@" <<'P'
import os, subprocess, sys
sys.path.insert(0, sys.argv[1])
from board_motion_steps import steps
work, slow, width, films = sys.argv[2], float(sys.argv[3]), sys.argv[4], sys.argv[5:]
first = [int(n) for n in os.environ.get("FROM", "").split()] or [0] * len(films)
times = [steps(f)[n:] for f, n in zip(films, first)]
count = min([len(t) for t in times] + [int(os.environ.get("STEPS", 999)) + 1]) - 1
lengths = [max((t[i + 1] - t[i]) / slow for t in times) for i in range(count)]
for index, (film, t) in enumerate(zip(films, times)):
    # A picture that stands still has no frames in the recording: filled in first, or a step would begin at its first change.
    parts = [f"[0:v]fps=60,split={count}" + "".join(f"[s{i}]" for i in range(count))]
    for i in range(count):
        parts.append(f"[s{i}]trim={t[i]:.3f}:{t[i + 1]:.3f},setpts=(PTS-STARTPTS)/{slow},fps=60,tpad=stop_mode=clone:stop_duration={lengths[i] + 1:.3f},trim=0:{lengths[i]:.3f},setpts=PTS-STARTPTS[p{i}]")
    parts.append("".join(f"[p{i}]" for i in range(count)) + f"concat=n={count},scale={width}:-2[v]")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", film + ".mov", "-filter_complex", ";".join(parts), "-map", "[v]", "-an", "-c:v", "libx264", "-crf", "14",
                    "-preset", "veryfast", "-pix_fmt", "yuv420p", f"{work}/{index}-bare.mp4"], check=True)
P
index=0
for film in "$@"; do
  swift "$work/label.swift" "${names[$index]}" "$work/label$index.png" "$width"
  ffmpeg -v error -y -i "$work/$index-bare.mp4" -i "$work/label$index.png" -filter_complex "[0:v]pad=iw:ih+44:0:44[p];[p][1:v]overlay=0:0" \
    -an -c:v libx264 -crf 14 -preset veryfast -pix_fmt yuv420p "$work/$index.mp4"
  index=$((index + 1))
done
last=$work/$((index - 1)).mp4
if [ $# -eq 2 ]; then
  ffmpeg -v error -y -i "$work/0.mp4" -i "$work/1.mp4" -filter_complex "[0:v][1:v]hstack=shortest=1" \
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
