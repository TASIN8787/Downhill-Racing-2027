"""Compose 2x3 labeled contact sheet from the 6 live Godot 4.8 GPU QA renders."""

from __future__ import annotations

import os
from PIL import Image, ImageDraw, ImageFont

QA_DIR = r"C:\Antigravity\Downhill Racing 2027\GodotProject\qa_renders"
OUT_PATH = os.path.join(QA_DIR, "GODOT_PACKAGE_SHOWCASE.png")

SHOTS = [
    ("01_clear_volumetric_clouds.png", "1. CLEAR ALPINE — VOLUMETRIC CLOUDS (MAP-ARG-01)"),
    ("02_wet_mud_road_puddles.png", "2. WET MUD & WHEEL-RUT ROAD PUDDLES (MAP-ARG-01)"),
    ("03_heavy_rainstorm.png", "3. HEAVY RAINSTORM & RAIN-RIPPLE PUDDLES (MAP-ARG-01)"),
    ("04_alpine_snow.png", "4. ALPINE SNOWFALL & DYNAMIC SNOW COVER (MAP-ARG-01)"),
    ("05_rider_bike_v2_wet_track.png", "5. V2 RIDER + V2 BIKE (LOD0/1/2) ON WET TRACK"),
    ("06_bgd_wet_mud_rain.png", "6. CROSS-MAP RED-CLAY WET MUD STORM (MAP-BGD-02)"),
]


def load_font(size: int, bold: bool = True):
    cands = ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"] if bold else ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]
    for fp in cands:
        if os.path.exists(fp):
            return ImageFont.truetype(fp, size)
    return ImageFont.load_default()


def main() -> int:
    tw, th = 960, 540
    pad, gap, hh = 24, 18, 92
    W = pad * 2 + tw * 3 + gap * 2
    H = hh + pad + th * 2 + gap + pad
    canvas = Image.new("RGB", (W, H), (16, 20, 26))
    dr = ImageDraw.Draw(canvas)
    f_t = load_font(34, True)
    f_s = load_font(18, False)
    f_l = load_font(17, True)

    dr.rectangle([0, 0, W, hh], fill=(22, 28, 36))
    dr.rectangle([0, hh - 3, W, hh], fill=(77, 168, 218))
    dr.text((pad, 16), "DOWNHILL RACING 2027  —  GODOT 4.8 LIVE GPU WEATHER, CLOUDS & WET-ROAD SHOWCASE", fill=(244, 248, 252), font=f_t)
    dr.text((pad, 58), "Raymarched Volumetric Cloud Sky  |  Valley FogVolumes  |  Wet Mud & Wheel-Rut Road Puddles w/ Rain Ripples  |  Dynamic Snow  |  V2 Riders & Bikes (LOD0/1/2)", fill=(168, 184, 202), font=f_s)

    for idx, (fn, label) in enumerate(SHOTS):
        c, r = idx % 3, idx // 3
        x = pad + c * (tw + gap)
        y = hh + pad + r * (th + gap)
        fp = os.path.join(QA_DIR, fn)
        if os.path.exists(fp):
            im = Image.open(fp).convert("RGB").resize((tw, th), Image.Resampling.LANCZOS)
            canvas.paste(im, (x, y))
        dr.rectangle([x, y, x + tw, y + th], outline=(62, 74, 90), width=2)
        dr.rectangle([x, y + th - 34, x + tw, y + th], fill=(12, 16, 22))
        dr.text((x + 12, y + th - 27), label, fill=(238, 244, 250), font=f_l)

    canvas.save(OUT_PATH, "PNG")
    print("Saved:", OUT_PATH)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
