"""Draws the logos of the networks as a font, so that the app shows them like any other icon.

The logos of tool/fonts/logos come from Simple Icons, under CC0. A new one goes at the end of LOGOS, with its code in
lib/network/network_logos.dart.

    python3 tool/fonts/generate_logo_font.py
"""

from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib import SVGPath

LOGOS = ["bluesky", "mastodon"]
FIRST_CODE = 0xE000
UNITS = 960
# The drawings are 24 units wide, with no margin, unlike the icons of Material
SIZE = 24
MARGIN = 2

ROOT = Path(__file__).parents[2]


def draw(name):
    pen = TTGlyphPen(None)
    scale = UNITS / (SIZE + 2 * MARGIN)
    # The axis of a font goes up
    transform = (scale, 0, 0, -scale, MARGIN * scale, UNITS - MARGIN * scale)
    path = SVGPath(ROOT / "tool/fonts/logos" / f"{name}.svg", transform=transform)
    path.draw(Cu2QuPen(pen, max_err=0.5))
    return pen.glyph()


glyphs = {".notdef": TTGlyphPen(None).glyph(), **{name: draw(name) for name in LOGOS}}
font = FontBuilder(UNITS, isTTF=True)
font.setupGlyphOrder(list(glyphs))
font.setupCharacterMap({FIRST_CODE + index: name for index, name in enumerate(LOGOS)})
font.setupGlyf(glyphs)
font.setupHorizontalMetrics({name: (UNITS, getattr(glyph, "xMin", 0)) for name, glyph in glyphs.items()})
font.setupHorizontalHeader(ascent=UNITS, descent=0)
font.setupNameTable({"familyName": "NetworkLogos", "styleName": "Regular"})
font.setupOS2(sTypoAscender=UNITS, sTypoDescender=0, usWinAscent=UNITS, usWinDescent=0)
font.setupPost()
# The same file at each run
font.updateHead(created=0, modified=0)
font.font.recalcTimestamp = False
font.save(ROOT / "assets/fonts/NetworkLogos.ttf")
