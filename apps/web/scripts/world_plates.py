#!/usr/bin/env python3
"""The Arena table worlds for the web board, from the iOS landscape plates (docs/ARENA_WORLDS.md).

    python3 apps/web/scripts/world_plates.py [slug ...]     # default: every arena-world-*-landscape plate

A world is painted once, at the phone's 956 x 440 shape, so it can't be re-rendered for taller windows the way the walnut
table is (render_arena_plates.sh). Each taller plate (490, 538, 598 and 717 points, layout.ts PLATES) bends the painting
the way the board bends: the top band follows the opponent's side (`T`, scaled by `grow`), the bottom band yours (`B`),
and the card rows stretch with `ky`. The piles stay on the ground painted under them and only the calm middle stretches.
Needs ImageMagick (`magick`).
"""
import pathlib
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parents[3]
CATALOG = REPO / "apps/ios/MagicMobile/Assets.xcassets"
OUT = REPO / "apps/web/public/arena"
STAGE = 440
PIXELS = 2  # the plates are 2x: 1912 pixels across 956 points
# layout.ts PLATES, by file suffix.
SHAPES = {"": 440, "-195": 490, "-169": 538, "-1610": 598, "-43": 717}


def bend(height):
    """Plate rows (440-point plate) and where each lands on a board this tall, as layout.ts geometry() places things."""
    ky = height / STAGE
    grow = min(1.35, 1 + (ky - 1) * 0.7)
    return [(0, 0), (60, 60 * grow), (120, 120 * ky), (330, 330 * ky), (380, height - 60 * grow), (STAGE, height)]


def build(slug):
    source = CATALOG / f"arena-world-{slug}-landscape.imageset/arena-world-{slug}-landscape.jpg"
    if not source.exists():
        sys.exit(f"no plate for {slug}: {source}")
    with tempfile.TemporaryDirectory() as work:
        for suffix, height in SHAPES.items():
            bands = []
            anchors = bend(height)
            for index, ((top, at), (bottom, to)) in enumerate(zip(anchors, anchors[1:])):
                band = f"{work}/band{index}.png"
                rows = round(to * PIXELS) - round(at * PIXELS)
                subprocess.run(["magick", str(source), "-crop", f"1912x{(bottom - top) * PIXELS}+0+{top * PIXELS}", "+repage",
                                "-filter", "Lanczos", "-resize", f"1912x{rows}!", band], check=True)
                bands.append(band)
            target = OUT / f"world-{slug}{suffix}.jpg"
            subprocess.run(["magick", *bands, "-append", "-strip", "-quality", "84", "-sampling-factor", "4:2:0", str(target)], check=True)
            print(f"{target.relative_to(REPO)} ({target.stat().st_size // 1024} KB)")


slugs = sys.argv[1:] or sorted(p.name.removeprefix("arena-world-").removesuffix("-landscape.imageset")
                               for p in CATALOG.glob("arena-world-*-landscape.imageset"))
for slug in slugs:
    build(slug)
