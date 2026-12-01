#!/usr/bin/env python3
"""Generate Connect IQ bitmap fonts (.fnt + _0.png) from the DSEG TTFs.

Usage: python3 tools/make_fonts.py   (run from the project root)

Tweak SIZE values below and re-run to iterate on glyph sizes.
Glyphs are rendered 1-bit (no anti-aliasing) for crisp MIP output.
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TTF_DIR = os.path.join(ROOT, "tools", "fonts")
OUT_DIR = os.path.join(ROOT, "resources", "fonts")

DIGITS = "0123456789:- "
ALNUM = "0123456789:%- ABCDEFGHIJKLMNOPQRSTUVWXYZ"
UPPER = "ABCDEFGHIJKLMNOPQRSTUVWXYZ "

# (output name, ttf, pixel size, charset)
FONTS = [
    ("dseg7_time",  "DSEG7Classic-Regular.ttf",  43, DIGITS),  # time + TMP, active
    ("dseg7_bold",  "DSEG7Classic-Bold.ttf",     43, DIGITS),  # time, sleep
    ("dseg14_small", "DSEG14Classic-Regular.ttf", 16, ALNUM),  # HRT/BAT/day/sunrise
    ("label_tiny",  "DejaVuSans-Bold.ttf",        10, UPPER),   # TMP/HRT/BAT/HRS/MIN/SEC
]


def build(name, ttf, size, chars):
    font = ImageFont.truetype(os.path.join(TTF_DIR, ttf), size)
    boxes = {c: font.getbbox(c) for c in chars}
    inked = [b for c, b in boxes.items() if b[2] > b[0]]
    top = min(b[1] for b in inked)
    bottom = max(b[3] for b in inked)
    line_h = bottom - top

    # Lay glyphs out left-to-right on a single-row sheet
    pad = 2
    sheet_w = sum(max(b[2] - b[0], 1) + pad for b in boxes.values()) + pad
    sheet = Image.new("RGBA", (sheet_w, line_h + pad * 2), (0, 0, 0, 0))
    lines = []
    x = pad
    for c in chars:
        b = boxes[c]
        w = max(b[2] - b[0], 0)
        if w > 0:
            mask = Image.new("L", (w, line_h), 0)
            ImageDraw.Draw(mask).text((-b[0], -top), c, font=font, fill=255)
            mask = mask.point(lambda v: 255 if v >= 128 else 0)
            glyph = Image.new("RGBA", (w, line_h), (255, 255, 255, 0))
            glyph.putalpha(mask)
            sheet.paste(glyph, (x, pad))
        lines.append(
            "char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=0 "
            "xadvance=%d page=0 chnl=15"
            % (ord(c), x, pad, w, line_h if w else 0, b[0] if w else 0,
               round(font.getlength(c))))
        x += max(w, 1) + pad

    png = name + "_0.png"
    sheet.save(os.path.join(OUT_DIR, png))
    with open(os.path.join(OUT_DIR, name + ".fnt"), "w") as f:
        f.write('info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 '
                'stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=1,1 outline=0\n'
                % (name, size))
        f.write("common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0 "
                "alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4\n"
                % (line_h, line_h, sheet.width, sheet.height))
        f.write('page id=0 file="%s"\n' % png)
        f.write("chars count=%d\n" % len(chars))
        f.write("\n".join(lines) + "\n")
    print("%-13s size=%d lineHeight=%d sheet=%dx%d"
          % (name, size, line_h, sheet.width, sheet.height))


if __name__ == "__main__":
    for spec in FONTS:
        build(*spec)
