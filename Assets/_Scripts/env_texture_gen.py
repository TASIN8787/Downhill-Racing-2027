"""Botanical Foliage Alpha Card & Race Infrastructure Texture Generator for Downhill Racing 2027.

Generates 2x supersampled RGBA transparent botanical branch/needle/frond cards (zero plastic spheres/cones!),
transparent race safety netting, and crisp UCI-style downhill race banner graphics for Godot 4.8.
"""

from __future__ import annotations

import math
import os
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT_DIR = r"C:\Antigravity\Downhill Racing 2027\Assets\Environment\_SharedTextures"


def load_ttf(size: int, bold: bool = True):
    cands = ["C:/Windows/Fonts/arialbd.ttf", "C:/Windows/Fonts/segoeuib.ttf"] if bold else ["C:/Windows/Fonts/arial.ttf"]
    for fp in cands:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def jitter_col(rgb, rng: random.Random, amt: int = 16):
    return (
        max(8, min(245, rgb[0] + rng.randint(-amt, amt))),
        max(8, min(245, rgb[1] + rng.randint(-amt, amt))),
        max(8, min(245, rgb[2] + rng.randint(-amt, amt))),
    )


def draw_leaf_poly(dr: ImageDraw.ImageDraw, cx: float, cy: float, length: float, width: float, angle: float, col, vein_col):
    ca, sa = math.cos(angle), math.sin(angle)
    nx, ny = -sa, ca
    pts = []
    n = 12
    for i in range(n):
        t = i / float(n)
        a = t * 2.0 * math.pi
        # Pointed botanical leaf profile
        u = 0.5 - 0.5 * math.cos(a)
        v = math.sin(a) * (0.52 * (1.0 - 0.35 * u) * (u ** 0.55) * ((1.0 - u) ** 0.45) * 3.4)
        px = cx + ca * (u * length) + nx * (v * width)
        py = cy + sa * (u * length) + ny * (v * width)
        pts.append((px, py))
    dr.polygon(pts, fill=(*col, 255))
    # Central midrib vein
    dr.line([(cx, cy), (cx + ca * length * 0.88, cy + sa * length * 0.88)], fill=(*vein_col, 210), width=2)


def make_broadleaf_card(out_path: str, base_rgb, tip_rgb, seed: int = 10, leaf_scale: float = 1.0, count: int = 75):
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    rng = random.Random(seed)
    stem_col = (68, 52, 38, 255)

    # Organic branching woody twigs radiating upward from bottom center
    twigs = [
        ((512, 980), (512, 180), 10),
        ((512, 780), (240, 420), 7),
        ((512, 740), (780, 400), 7),
        ((512, 540), (260, 240), 6),
        ((512, 510), (760, 220), 6),
        ((380, 600), (160, 560), 5),
        ((640, 580), (860, 540), 5),
    ]
    for p0, p1, w in twigs:
        dr.line([p0, p1], fill=stem_col, width=w)

    for _ in range(count):
        p0, p1, _ = rng.choice(twigs)
        t = rng.uniform(0.15, 1.05)
        bx = p0[0] + (p1[0] - p0[0]) * t + rng.uniform(-55, 55)
        by = p0[1] + (p1[1] - p0[1]) * t + rng.uniform(-55, 55)
        if not (90 < bx < 934 and 70 < by < 920):
            continue
        ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0]) + rng.uniform(-1.15, 1.15)
        L = rng.uniform(95, 160) * leaf_scale
        W = L * rng.uniform(0.42, 0.58)
        mix_f = rng.uniform(0.0, 1.0)
        c = tuple(int(base_rgb[i] * (1.0 - mix_f) + tip_rgb[i] * mix_f) for i in range(3))
        c = jitter_col(c, rng, 14)
        vc = tuple(min(245, int(v * 1.18)) for v in c)
        draw_leaf_poly(dr, bx, by, L, W, ang, c, vc)

    im.resize((512, 512), Image.Resampling.LANCZOS).save(out_path)


def make_conifer_needle_card(out_path: str, base_rgb, tip_rgb, seed: int = 21, needle_len: float = 92.0, airy: bool = False):
    """Realistic dense evergreen conifer / spruce / deodar / larch bough spray with hundreds of fine needles!"""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    rng = random.Random(seed)
    twig_col = (78, 56, 38, 255)

    shoots = [
        ((512, 980), (512, 120), 11),
        ((512, 820), (190, 560), 7),
        ((512, 800), (835, 550), 7),
        ((512, 620), (170, 360), 6),
        ((512, 600), (855, 350), 6),
        ((512, 420), (260, 190), 5),
        ((512, 410), (765, 185), 5),
    ]
    for p0, p1, w in shoots:
        dr.line([p0, p1], fill=twig_col, width=w)
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        base_ang = math.atan2(dy, dx)
        n_steps = 36 if airy else 58
        for k in range(n_steps):
            t = 0.08 + 0.92 * (k / float(n_steps))
            px = p0[0] + dx * t
            py = p0[1] + dy * t
            taper = 1.0 - 0.55 * (t ** 1.4)
            for side in (-1.0, 1.0):
                for _ in range(2 if airy else 3):
                    n_ang = base_ang + side * rng.uniform(0.35, 1.15)
                    nl = needle_len * taper * rng.uniform(0.65, 1.15)
                    mix_f = min(1.0, t * 0.7 + rng.uniform(0.0, 0.35))
                    c = tuple(int(base_rgb[i] * (1.0 - mix_f) + tip_rgb[i] * mix_f) for i in range(3))
                    c = jitter_col(c, rng, 15)
                    ex = px + math.cos(n_ang) * nl
                    ey = py + math.sin(n_ang) * nl
                    dr.line([(px, py), (ex, ey)], fill=(*c, 255), width=rng.randint(4, 7))

    im.resize((512, 512), Image.Resampling.LANCZOS).save(out_path)


def make_bamboo_frond_card(out_path: str):
    """Graceful arched Melocanna bamboo leaf cluster with slender lance leaves."""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    rng = random.Random(42)
    base_rgb, tip_rgb = (64, 102, 46), (118, 156, 68)
    stems = [((512, 980), (512, 160)), ((512, 740), (200, 380)), ((512, 720), (820, 360)), ((512, 500), (260, 200)), ((512, 480), (770, 190))]
    for p0, p1 in stems:
        dr.line([p0, p1], fill=(82, 108, 52, 255), width=6)
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        bang = math.atan2(dy, dx)
        for k in range(18):
            t = 0.18 + 0.82 * (k / 17.0)
            px, py = p0[0] + dx * t, p0[1] + dy * t
            for side in (-1.0, 1.0):
                ang = bang + side * rng.uniform(0.32, 0.95)
                L = rng.uniform(135, 225)
                W = L * 0.14
                mf = rng.uniform(0.0, 1.0)
                c = jitter_col(tuple(int(base_rgb[i] * (1 - mf) + tip_rgb[i] * mf) for i in range(3)), rng, 14)
                draw_leaf_poly(dr, px, py, L, W, ang, c, tuple(min(240, v + 22) for v in c))
    im.resize((512, 512), Image.Resampling.LANCZOS).save(out_path)


def make_fern_frond_card(out_path: str):
    """Bipinnate arched giant tree-fern frond (Cyathea / Dicksonia)."""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    rng = random.Random(55)
    dr.line([(512, 985), (512, 65)], fill=(76, 98, 42, 255), width=10)
    n_pairs = 26
    for i in range(n_pairs):
        t = i / float(n_pairs - 1)
        y = 920 - t * 820
        span = 415 * math.sin(math.pi * (0.14 + 0.84 * t)) * (1.0 - 0.18 * t)
        for side in (-1.0, 1.0):
            ang = (-0.24 if side > 0 else math.pi + 0.24) + rng.uniform(-0.04, 0.04)
            c = jitter_col((int(58 + 38 * t), int(102 + 40 * t), int(38 + 20 * t)), rng, 10)
            draw_leaf_poly(dr, 512, y, max(35, span), max(22, span * 0.19), ang, c, (112, 148, 66))
    im.resize((512, 512), Image.Resampling.LANCZOS).save(out_path)


def make_banana_blade_card(out_path: str):
    """Broad tropical Musa banana leaf blade with central rib & natural wind-torn splits."""
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    rng = random.Random(77)
    # Draw wide smooth paddle leaf with splits
    pts_l, pts_r = [], []
    for i in range(40):
        t = i / 39.0
        y = 960 - t * 880
        w = 340 * math.sin(math.pi * (0.06 + 0.92 * t)) * (0.85 + 0.15 * math.sin(t * 4.0))
        pts_l.append((512 - w, y))
        pts_r.append((512 + w, y))
    dr.polygon(pts_l + list(reversed(pts_r)), fill=(78, 126, 48, 255))
    # Lateral veins
    for i in range(4, 37, 2):
        y = 960 - (i / 39.0) * 880
        w = 330 * math.sin(math.pi * (0.06 + 0.92 * (i / 39.0)))
        dr.line([(512, y), (512 - w, y - 35)], fill=(96, 148, 58, 190), width=4)
        dr.line([(512, y), (512 + w, y - 35)], fill=(96, 148, 58, 190), width=4)
    # Natural wind-torn notches
    for sy, side in ((710, -1), (560, 1), (420, -1), (310, 1)):
        notch = [(512 + side * 360, sy - 16), (512 + side * 120, sy + 10), (512 + side * 360, sy + 18)]
        dr.polygon(notch, fill=(0, 0, 0, 0))
    dr.line([(512, 995), (512, 95)], fill=(122, 152, 68, 255), width=14)
    im.resize((512, 512), Image.Resampling.LANCZOS).save(out_path)


def make_shrub_tuft_card(out_path: str, base_rgb, flower_rgb=None, is_grass: bool = False, seed: int = 90):
    S = 1024
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    rng = random.Random(seed)
    if is_grass:
        for _ in range(95):
            bx = rng.uniform(220, 800)
            by = 980
            lean = (bx - 512) * rng.uniform(0.4, 1.35) + rng.uniform(-120, 120)
            h = rng.uniform(420, 860)
            c = jitter_col(base_rgb, rng, 20)
            pts = [(bx - 9, by), (bx + 9, by), (bx + lean * 0.55 + 4, by - h * 0.55), (bx + lean, by - h), (bx + lean * 0.55 - 4, by - h * 0.55)]
            dr.polygon(pts, fill=(*c, 255))
    else:
        for _ in range(85):
            bx, by = rng.uniform(160, 860), rng.uniform(180, 920)
            ang = rng.uniform(-math.pi, math.pi)
            c = jitter_col(base_rgb, rng, 18)
            draw_leaf_poly(dr, bx, by, rng.uniform(75, 130), rng.uniform(38, 68), ang, c, tuple(min(240, v + 18) for v in c))
        if flower_rgb:
            for _ in range(28):
                fx, fy = rng.uniform(200, 820), rng.uniform(160, 680)
                for _p in range(5):
                    ox, oy = rng.uniform(-22, 22), rng.uniform(-22, 22)
                    r = rng.uniform(12, 20)
                    fc = jitter_col(flower_rgb, rng, 16)
                    dr.ellipse([fx + ox - r, fy + oy - r, fx + ox + r, fy + oy + r], fill=(*fc, 255))
    im.resize((512, 512), Image.Resampling.LANCZOS).save(out_path)


def make_race_banners_and_net(out_dir: str):
    # 1. Start Gate Banner ("DOWNHILL RACING 2027  •  SUMMIT START")
    for fname, title, sub, acc in (
        ("banner_start_gate.png", "SUMMIT START", "DOWNHILL RACING 2027  •  WORLD SERIES", (77, 168, 218)),
        ("banner_finish_arch.png", "FINISH", "DOWNHILL RACING 2027  •  OFFICIAL TIMING", (235, 118, 34)),
    ):
        im = Image.new("RGB", (1024, 256), (20, 25, 32))
        dr = ImageDraw.Draw(im)
        dr.rectangle([0, 0, 1024, 18], fill=acc)
        dr.rectangle([0, 238, 1024, 256], fill=acc)
        # Racing checkered side accents
        for rx in (0, 928):
            for cy in range(24, 232, 24):
                for cx in range(rx, rx + 96, 24):
                    if ((cx // 24) + (cy // 24)) % 2 == 0:
                        dr.rectangle([cx, cy, cx + 24, cy + 24], fill=(238, 242, 246))
        f1 = load_ttf(96, bold=True)
        f2 = load_ttf(30, bold=True)
        b1 = f1.getbbox(title)
        dr.text((512 - (b1[2] - b1[0]) // 2, 42), title, font=f1, fill=(246, 248, 252))
        b2 = f2.getbbox(sub)
        dr.text((512 - (b2[2] - b2[0]) // 2, 170), sub, font=f2, fill=acc)
        im.save(os.path.join(out_dir, fname))

    # 2. Transparent Orange/Black Catch Safety Netting (512x512 RGBA)
    net = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    dr = ImageDraw.Draw(net)
    dr.rectangle([0, 0, 512, 26], fill=(230, 94, 22, 255))
    dr.rectangle([0, 486, 512, 512], fill=(230, 94, 22, 255))
    for off in range(-512, 1024, 36):
        dr.line([(off, 22), (off + 470, 492)], fill=(230, 94, 22, 235), width=5)
        dr.line([(off + 470, 22), (off, 492)], fill=(230, 94, 22, 235), width=5)
    net.save(os.path.join(out_dir, "safety_net_rgba.png"))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    make_broadleaf_card(os.path.join(OUT_DIR, "leaf_beech_oak.png"), (52, 82, 38), (94, 128, 56), seed=11)
    make_broadleaf_card(os.path.join(OUT_DIR, "leaf_tropical_canopy.png"), (38, 78, 34), (82, 134, 48), seed=12, leaf_scale=1.18)
    make_broadleaf_card(os.path.join(OUT_DIR, "leaf_silver_birch.png"), (74, 118, 52), (132, 168, 74), seed=13, leaf_scale=0.72, count=95)
    make_conifer_needle_card(os.path.join(OUT_DIR, "leaf_conifer_dark.png"), (32, 60, 34), (62, 98, 52), seed=21, needle_len=92.0, airy=False)
    make_conifer_needle_card(os.path.join(OUT_DIR, "leaf_blue_pine.png"), (46, 78, 62), (78, 116, 86), seed=22, needle_len=118.0, airy=True)
    make_conifer_needle_card(os.path.join(OUT_DIR, "leaf_alpine_larch.png"), (72, 104, 44), (144, 158, 66), seed=23, needle_len=85.0, airy=True)
    make_conifer_needle_card(os.path.join(OUT_DIR, "leaf_araucaria.png"), (28, 58, 34), (58, 92, 46), seed=24, needle_len=125.0, airy=False)
    make_bamboo_frond_card(os.path.join(OUT_DIR, "leaf_bamboo.png"))
    make_fern_frond_card(os.path.join(OUT_DIR, "leaf_tree_fern.png"))
    make_banana_blade_card(os.path.join(OUT_DIR, "leaf_banana.png"))
    make_shrub_tuft_card(os.path.join(OUT_DIR, "shrub_rhododendron.png"), (52, 84, 44), flower_rgb=(212, 88, 132), seed=91)
    make_shrub_tuft_card(os.path.join(OUT_DIR, "shrub_heather_bracken.png"), (104, 92, 48), flower_rgb=(132, 86, 116), seed=92)
    make_shrub_tuft_card(os.path.join(OUT_DIR, "grass_alpine_tussock.png"), (152, 144, 92), is_grass=True, seed=93)
    make_race_banners_and_net(OUT_DIR)
    print(f"Generated {len(os.listdir(OUT_DIR))} botanical & race textures in {OUT_DIR}")


if __name__ == "__main__":
    main()
