#!/usr/bin/env python3
"""Render the 1280x640 GitHub social preview card for hmg_diag."""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

W, H = 1280, 640
BG = (14, 20, 23)
ORANGE = (232, 163, 61)
GREEN_BG = (20, 50, 42)
GREEN_TEXT = (126, 231, 135)
TEXT = (232, 237, 243)
MUTED = (160, 184, 190)
TERM_BG = (8, 13, 16)
TERM_BAR = (22, 32, 42)
TERM_BORDER = (30, 41, 51)
TERM_TEXT = (196, 222, 232)

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "social-preview.png"
FONTS = Path("C:/Windows/Fonts")


def font(name, size):
    try:
        return ImageFont.truetype(str(FONTS / name), size)
    except OSError:
        return ImageFont.truetype(name, size)


def rounded_pill(draw, x, y, text, fnt):
    pad_x, h = 20, 44
    width = draw.textlength(text, font=fnt) + pad_x * 2
    draw.rounded_rectangle((x, y, x + width, y + h), radius=h // 2, fill=GREEN_BG)
    draw.text((x + pad_x, y + h // 2), text, font=fnt, fill=GREEN_TEXT, anchor="lm")
    return x + width


def main():
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)

    d.rectangle((0, 0, 12, H), fill=ORANGE)

    # Icon: green rounded square with an orange USB stick.
    d.rounded_rectangle((72, 134, 172, 234), radius=24, fill=GREEN_BG)
    d.rounded_rectangle((102, 174, 142, 216), radius=8, fill=ORANGE)
    d.rounded_rectangle((112, 152, 132, 178), radius=3, fill=(165, 178, 180))
    d.rectangle((117, 160, 121, 170), fill=GREEN_BG)
    d.rectangle((126, 160, 130, 170), fill=GREEN_BG)

    title_font = font("segoeuib.ttf", 86)
    x = 196
    y = 128
    d.text((x, y), "hmg_", font=title_font, fill=TEXT)
    x += d.textlength("hmg_", font=title_font)
    d.text((x, y), "diag", font=title_font, fill=ORANGE)

    sub_font = font("segoeui.ttf", 29)
    lines = (
        "A NEMESIS USB stick that collects diagnostics",
        "from a Hyundai or Kia Gen5W head unit.",
        "No laptop, no cable, no internet.",
    )
    y = 262
    for line in lines:
        d.text((72, y), line, font=sub_font, fill=TEXT)
        y += 43

    pill_font = font("segoeuib.ttf", 21)
    px = 72
    for label in ("No laptop", "No cable", "Dead screen OK"):
        px = rounded_pill(d, px, 404, label, pill_font) + 14

    d.text((72, 482), "github.com/distantsoil/hmg_diag",
           font=font("segoeui.ttf", 24), fill=MUTED)

    tx, ty, tw, th = 690, 72, 670, 620
    d.rounded_rectangle((tx, ty, tx + tw, ty + th), radius=26, fill=TERM_BG,
                        outline=TERM_BORDER, width=2)
    d.rounded_rectangle((tx, ty, tx + tw, ty + 68), radius=26, fill=TERM_BAR)
    d.rectangle((tx + 2, ty + 40, tx + tw - 2, ty + 68), fill=TERM_BAR)

    for i, colour in enumerate((ORANGE, (63, 185, 80), (72, 96, 112))):
        cx = tx + 34 + i * 30
        cy = ty + 34
        d.ellipse((cx - 7, cy - 7, cx + 7, cy + 7), fill=colour)

    d.text((tx + 132, ty + 34), "NEMESIS-diag-20261218-093012 / 10-SUMMARY.txt",
           font=font("consolab.ttf", 17), fill=TEXT, anchor="lm")

    term = [
        "NEMESIS diagnostics summary",
        "===========================",
        "collected : 2026-12-18 09:30:12",
        "run as    : uid=0(root)",
        "output    : NEMESIS-diag-20261218-093012",
        "",
        "-- which unit --",
        "ro.build.product         : tcc803x",
        "ro.build.version.release : 9",
        "",
        "-- is NEMESIS there --",
        "cli        : present",
        "manager apk: present",
        "boot hook  : present",
        "registered : yes, in packages.list",
        "",
        "-- the installer (the screen that reappears) --",
        "com.nemesis.installer : INSTALLED",
        "NEMESISAGREEMENT      : present",
    ]
    term_font = font("consolab.ttf", 19)
    ty_text = ty + 84
    for i, line in enumerate(term):
        colour = TEXT if i < 2 else TERM_TEXT
        d.text((tx + 28, ty_text), line, font=term_font, fill=colour)
        ty_text += 24

    img.save(OUT)
    print(f"Wrote {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
