#!/usr/bin/env python3
"""When each step of a filmed scene begins in the film itself, in film seconds: board_motion_steps.py <film without ending>.

The app shows the step as a speck of colour in the bottom left corner (MagicMobileApp, `sceneStep`); this reads it, as the log
runs about a second ahead of the film, by up to three when the Mac is busy. A film from before the speck is cut by its log.
The file ends with the last change on screen, not with the scene. Prints one time a line, the end last."""
import re, subprocess, sys

COLOURS = [(255, 59, 48), (52, 199, 89), (0, 122, 255), (255, 204, 0), (175, 82, 222), (50, 173, 230)]


def steps(film):
    run = subprocess.run(["ffmpeg", "-v", "info", "-i", film + ".mov", "-vf", "crop=4:4:3:ih-7,scale=1:1:flags=area,showinfo", "-fps_mode", "passthrough",
                          "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True)
    times = [float(t) for t in re.findall(rb"pts_time:\s*([\d.]+)", run.stderr)]
    pixels = [tuple(run.stdout[i:i + 3]) for i in range(0, len(run.stdout), 3)]
    count = sum(1 for line in open(film + ".log") if line.startswith("MMSCENE")) - 1
    found = []
    for time, pixel in zip(times, pixels):
        distance, colour = min((sum((a - b) ** 2 for a, b in zip(pixel, c)), i) for i, c in enumerate(COLOURS))
        if len(found) < count and distance < 9000 and colour == len(found) % 6: found.append(time)
    if len(found) < 2:
        start = float(open(film + ".start").read())
        return [float(line.split()[1]) - start + 1 for line in open(film + ".log") if line.startswith("MMSCENE")]
    if len(found) != count: sys.exit(f"{film}: found {len(found)} of {count} steps")
    return found + [times[-1]]


if __name__ == "__main__":
    print("\n".join(f"{t:.3f}" for t in steps(sys.argv[1])))
