#!/usr/bin/env python3
"""Makes the looks' own icons (Looks/LookGlyph.swift) from Phosphor Icons, MIT: symbol sets that size with the letters beside them,
as the system's do, in two weights. Today's look keeps the system's.

  npm pack @phosphor-icons/core && tar -xzf phosphor-icons-core-*.tgz
  python3 scripts/looks/glyphs.py package/assets            # writes Assets.xcassets/Looks/Glyphs

Add a line to ICONS for a new symbol: the system's name, then Phosphor's; "+" in front takes its filled drawing, "@90" turns it.
LookGlyphTests names a symbol the app uses that has no line here."""
import pathlib, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parents[2]
APP = ROOT / "apps/ios/MagicMobile"
OUT = APP / "Assets.xcassets/Looks/Glyphs"
# apple.logo and g.circle.fill have no line: those marks are Apple's and Google's, never redrawn.
ICONS = dict(line.split() for line in """
xmark x
plus plus
person.2.fill +users
person.2 users
chevron.down caret-down
chevron.left caret-left
chevron.right caret-right
chevron.up caret-up
chevron.up.chevron.down caret-up-down
sparkles sparkle
sparkle star-four
checkmark check
exclamationmark.triangle warning
exclamationmark.triangle.fill +warning
gearshape.fill gear-six
gearshape gear-six
arrow.uturn.backward arrow-u-up-left
arrow.uturn.forward arrow-u-up-right
arrow.uturn.left.circle.fill arrow-counter-clockwise
hourglass hourglass-medium
info.circle info
ellipsis dots-three
ellipsis.circle dots-three-circle
ellipsis.circle.fill +dots-three-circle
crown crown-simple
crown.fill +crown-simple
checkmark.circle check-circle
checkmark.circle.fill +check-circle
square.and.arrow.up export
square.and.arrow.down download-simple
magnifyingglass magnifying-glass
list.bullet.rectangle list-bullets
list.bullet.rectangle.portrait clipboard-text
list.bullet list-bullets
arrow.triangle.2.circlepath arrows-clockwise
play.fill +play
play.circle play-circle
hand.raised hand
hand.raised.fill +hand
person.crop.circle user-circle
person.crop.square user-square
person.fill +user
person.fill.xmark +user-minus
person.crop.rectangle.stack identification-card
flame.fill +flame
xmark.circle x-circle
xmark.circle.fill +x-circle
xmark.octagon.fill +x-square
line.3.horizontal.decrease funnel-simple
line.3.horizontal.decrease.circle.fill +funnel
diamond diamond
diamond.fill +diamond
square.stack.3d.up stack
square.stack.3d.up.fill +stack
square.stack.3d.down.right.fill +stack
shield.lefthalf.filled shield-checkered
checkmark.shield shield-check
checkmark.seal.fill +seal-check
seal.fill +seal
scope crosshair
minus minus
minus.circle minus-circle
minus.circle.fill +minus-circle
forward.fill +fast-forward
forward.end skip-forward
forward.end.fill +skip-forward
forward.end.alt.fill +skip-forward
eye eye
eye.fill +eye
eye.slash.fill +eye-slash
eye.trianglebadge.exclamationmark eye-slash
exclamationmark.bubble chat-circle-dots
exclamationmark.bubble.fill +chat-circle-dots
exclamationmark.circle warning-circle
circle circle
circle.fill +circle
circle.dotted circle-dashed
circle.hexagongrid hexagon
bolt lightning
bolt.fill +lightning
bolt.circle.fill +lightning
bolt.horizontal.circle.fill +lightning
slider.horizontal.3 sliders-horizontal
plus.circle plus-circle
plus.circle.fill +plus-circle
plus.rectangle.on.rectangle copy
plus.magnifyingglass magnifying-glass-plus
pencil pencil-simple
heart.fill +heart
heart.slash.fill +heart-break
arrow.clockwise arrow-clockwise
arrow.clockwise.circle.fill arrow-clockwise
square square
square.grid.2x2 squares-four
square.grid.3x2 grid-nine
checkmark.square.fill +check-square
rectangle.stack cards
rectangle.stack.fill +cards
rectangle.portrait rectangle@90
rectangle.portrait.on.rectangle.portrait cards-three
rectangle.portrait.on.rectangle.portrait.fill +cards-three
rectangle.portrait.and.arrow.right sign-out
photo image
photo.on.rectangle images
photo.on.rectangle.angled images
paperplane.fill +paper-plane-tilt
mic.fill +microphone
mic.slash.fill +microphone-slash
flag.fill +flag
flag.checkered flag-checkered
flag.2.crossed.fill +sword
figure.fencing sword
figure.walk.departure sign-out
arrow.up.arrow.down arrows-down-up
arrow.left.arrow.right arrows-left-right
arrow.left.arrow.right.circle.fill arrows-left-right
arrow.left.and.right.circle.fill arrows-horizontal
arrow.up.left.and.arrow.down.right arrows-out-simple
arrow.turn.down.right arrow-elbow-down-right
arrow.turn.up.left arrow-elbow-up-left
arrow.triangle.branch git-branch
arrow.right arrow-right
arrow.up arrow-up
arrow.up.circle arrow-circle-up
arrow.down arrow-down
arrow.down.to.line download-simple
arrow.up.right arrow-up-right
arrow.right.doc.on.clipboard clipboard-text
arrowtriangle.up.fill +caret-up
arrowtriangle.down.fill +caret-down
wifi.exclamationmark wifi-slash
wand.and.stars magic-wand
trophy.fill +trophy
trash trash
tag tag
tag.fill +tag
stop.fill +stop
star star
star.fill +star
number hash
lock.fill +lock-simple
link link-simple
leaf leaf
leaf.fill +leaf
doc file
doc.text file-text
doc.plaintext file-text
doc.text.magnifyingglass file-magnifying-glass
doc.on.doc copy
doc.on.clipboard clipboard
dice.fill +dice-five
chart.line.uptrend.xyaxis chart-line-up
bubble.left chat-circle
bubble.left.fill +chat-circle
bubble.left.and.bubble.right.fill +chats-circle
books.vertical books
books.vertical.fill +books
book.closed.fill +book
bookmark bookmark-simple
text.book.closed book-open-text
text.alignleft text-align-left
wrench.and.screwdriver wrench
waveform waveform
tray.full tray
ticket ticket
ticket.fill +ticket
sun.max.fill +sun
moon.fill +moon
moon.stars moon-stars
speaker.wave.2.fill +speaker-high
speaker.slash speaker-slash
snowflake snowflake
safari compass
globe globe
questionmark.circle question
pin.fill +push-pin
pause.circle pause-circle
paintpalette.fill +palette
newspaper.fill +newspaper
megaphone.fill +megaphone
lightbulb.fill +lightbulb
ladybug.fill +bug
hand.thumbsup.fill +thumbs-up
hand.point.up.left.fill +hand-pointing
hand.draw hand-swipe-right
clock clock
clock.arrow.circlepath clock-counter-clockwise
building.columns.fill +bank
atom atom
archivebox archive
arrow.counterclockwise arrow-counter-clockwise
arrow.right.square arrow-square-right
bolt.shield.fill +shield-chevron
book.fill +book-open
chart.bar.fill +chart-bar
circle.grid.2x2.fill +circles-four
circle.hexagongrid.fill +hexagon
exclamationmark.shield.fill +shield-warning
hand.wave.fill +hand-waving
hands.clap.fill +hands-clapping
hare.fill +rabbit
house.fill +house
mountain.2.fill +mountains
person.3.fill +users-three
bird bird
cat cat
""".split("\n") if line.strip())
# The looks like outlines: every filled icon has one under its name without ".fill".
ICONS.update({name.removesuffix(".fill"): drawn[1:] for name, drawn in list(ICONS.items()) if drawn.startswith("+") and name.removesuffix(".fill") not in ICONS})


# The system's own template: cap height 70.459 at 100 points, standing on the baseline of its medium size.
CAP = 70.459
SIZES = {"M": (1126.0, 1.0)}
UNIT = 0.5  # of Phosphor's 256 box, so that a full icon stands as tall as a system one


def box(svg, turned):
    """Left and right edge of the drawing in its 256 box."""
    turn = ["-rotate", "90", "-repage", "256x256+0+0"] if turned else []
    # The drawings are in "currentColor", which ImageMagick paints white on our white.
    got = subprocess.run(["magick", "-background", "white", "-density", "96", "svg:-", "-flatten", *turn, "-trim", "-format", "%X %w %W", "info:"],
                         input=svg.read_text().replace("currentColor", "#000000"), capture_output=True, text=True, check=True).stdout.split()
    scale = 256 / float(got[2])
    assert float(got[1]) * scale > 20, f"{svg} measures as nothing"
    return float(got[0]) * scale, (float(got[0]) + float(got[1])) * scale


def template(svg, turned):
    d = re.findall(r'<path d="([^"]+)"', svg.read_text())
    assert d, svg
    left, right = box(svg, turned)
    # Xcode refuses a file without the lines of all three sizes, though one drawing is enough.
    line = '<line id="{}-{}" style="fill:none;stroke:#27AAE1;stroke-width:0.5;" x1="263" x2="3036" y1="{:.3f}" y2="{:.3f}"/>'
    parts, guides = [], [line.format(name, size, y, y) for size, base in (("S", 696), ("M", 1126), ("L", 1556)) for name, y in (("Baseline", base), ("Capline", base - CAP))]
    for size, (base, grow) in SIZES.items():
        unit, x = UNIT * grow, 1400.0
        bearing = 9 * grow
        width = (right - left) * unit
        y = base - CAP / 2 - 128 * unit
        guides += [f'<line id="left-margin-Regular-{size}" style="fill:none;stroke:#00AEEF;stroke-width:0.5;" x1="{x:.3f}" x2="{x:.3f}" y1="{base - 95:.3f}" y2="{base + 24:.3f}"/>',
                   f'<line id="right-margin-Regular-{size}" style="fill:none;stroke:#00AEEF;stroke-width:0.5;" x1="{x + width + 2 * bearing:.3f}" x2="{x + width + 2 * bearing:.3f}" y1="{base - 95:.3f}" y2="{base + 24:.3f}"/>']
        spin = ' transform="rotate(90 128 128)"' if turned else ""
        drawn = "".join(f'<path{spin} d="{one}"/>' for one in d)
        parts.append(f'<g id="Regular-{size}" transform="matrix({unit:.5f} 0 0 {unit:.5f} {x + bearing - left * unit:.3f} {y:.3f})">{drawn}</g>')
    return ('<?xml version="1.0" encoding="UTF-8"?>\n<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">\n'
            '<g id="Notes"><rect height="2200" id="artboard" style="fill:white;opacity:1" width="3300" x="0" y="0"/>'
            '<text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.3.0</text></g>\n'
            f'<g id="Guides">{"".join(guides)}</g>\n<g id="Symbols">{"".join(parts)}</g>\n</svg>\n')


def write(job):
    assets, name, drawn, look = job
    filled = drawn.startswith("+")
    weight = "fill" if filled else {"fine": "regular", "bold": "bold"}[look]
    drawn, turned = drawn.lstrip("+").removesuffix("@90"), drawn.endswith("@90")
    source = assets / weight / (drawn + ("" if weight == "regular" else "-" + weight) + ".svg")
    title = f"glyph.{'fill' if filled else look}.{name}"
    folder = OUT / f"{title}.symbolset"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / f"{title}.svg").write_text(template(source, turned))
    (folder / "Contents.json").write_text('{\n  "info" : { "author" : "xcode", "version" : 1 },\n  "symbols" : [ { "filename" : "%s.svg", "idiom" : "universal" } ]\n}\n' % title)


def main():
    assets = pathlib.Path(sys.argv[1])
    if not (assets / "regular/x.svg").exists(): sys.exit(f"{assets} is not Phosphor's assets folder")
    if OUT.exists(): shutil.rmtree(OUT)
    OUT.mkdir(parents=True)
    (OUT / "Contents.json").write_text('{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n')
    jobs = [(assets, name, drawn, look) for name, drawn in ICONS.items() for look in (["fill"] if drawn.startswith("+") else ["fine", "bold"])]
    with ThreadPoolExecutor(4) as pool: list(pool.map(write, jobs))
    print(len(ICONS), "icons,", len(jobs), "drawings")


main()
