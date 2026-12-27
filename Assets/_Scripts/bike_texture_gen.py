"""Standalone 2K Supersampled Isotropic Graphic Texture Generator for Downhill Racing 2027 Bikes.

Uses exact 1:1 isotropic pixel-per-meter scaling (2048x2048 atlas: Top 2048x1024 = Right/Drive side,
Bottom 2048x1024 = Left/Non-Drive side; span_Y = 1.56m, span_Z = 0.78m -> 1312.8 px/m in BOTH axes!)
rendered at 2x supersampling (4096x2048 per side) and LANCZOS-downsampled for zero-jaggy factory decals!
"""

from __future__ import annotations

import math
import os
import sys
from typing import Tuple
import numpy as np
from PIL import Image, ImageDraw, ImageFont

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

from realistic_bike_specs import REALISTIC_BIKE_SPECS, hex_to_rgb255

# Exact 2:1 metric bounds -> matches 2048x1024 half-atlas at 1:1 isotropic px/m!
UV_Y_MIN, UV_Y_MAX = -0.78, +0.78   # span = 1.56 m
UV_Z_MIN, UV_Z_MAX = 0.24, 1.02     # span = 0.78 m
R_WHEEL_OUTER = 0.360
R_RIM_OUTER = 0.304
R_RIM_INNER = 0.278


def load_ttf(size: int, bold: bool = True):
    cands = (
        ["C:/Windows/Fonts/arialbd.ttf", "C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/impact.ttf"]
        if bold
        else ["C:/Windows/Fonts/arial.ttf", "C:/Windows/Fonts/segoeui.ttf"]
    )
    for fp in cands:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def draw_rotated_text(base_img: Image.Image, text: str, center_xy: Tuple[int, int], angle_deg: float, font, fill_rgb: Tuple[int, int, int], outline_rgb: Tuple[int, int, int] | None = None, outline_w: int = 3) -> None:
    bbox = font.getbbox(text)
    pad = 24 + outline_w * 2
    tw, th = bbox[2] - bbox[0] + pad * 2, bbox[3] - bbox[1] + pad * 2
    txt_im = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    td = ImageDraw.Draw(txt_im)
    if outline_rgb is not None:
        for ox in range(-outline_w, outline_w + 1, max(1, outline_w)):
            for oy in range(-outline_w, outline_w + 1, max(1, outline_w)):
                if ox or oy:
                    td.text((pad - bbox[0] + ox, pad - bbox[1] + oy), text, font=font, fill=(*outline_rgb, 240))
    td.text((pad - bbox[0], pad - bbox[1]), text, font=font, fill=(*fill_rgb, 255))
    rot = txt_im.rotate(angle_deg, resample=Image.Resampling.BICUBIC, expand=True)
    x0 = int(center_xy[0] - rot.width // 2)
    y0 = int(center_xy[1] - rot.height // 2)
    base_img.alpha_composite(rot, (x0, y0))


def generate_bike_livery_texture(spec: dict, out_path: str) -> str:
    """Generate 2x supersampled 2048x2048 isotropic dual-sided bike livery texture (zero jaggies, 1:1 text!)."""
    W, H = 2048, 2048
    SS = 2  # 2x supersampling -> 4096x2048 per side then LANCZOS downsample to 2048x1024!
    C = spec["colors"]
    col_frame = hex_to_rgb255(C["frame_hex"])
    col_rear = hex_to_rgb255(C["rear_hex"])
    col_acc = hex_to_rgb255(C["accent_hex"])
    col_acc2 = hex_to_rgb255(C["accent2_hex"])
    col_fork = hex_to_rgb255(C["fork_lower_hex"])
    col_fdec = hex_to_rgb255(C["fork_decal_hex"])
    col_fdec2 = hex_to_rgb255(C["fork_decal2_hex"])
    col_txt = hex_to_rgb255(C["text_hex"])
    col_code = hex_to_rgb255(C["code_hex"])
    col_guard = (20, 22, 26)
    style = spec["livery_style"]

    canvas = Image.new("RGBA", (W, H), (*col_frame, 255))

    def paint_side(is_right: bool) -> Image.Image:
        sw, sh = W * SS, (H // 2) * SS  # 4096 x 2048
        im = Image.new("RGBA", (sw, sh), (*col_frame, 255))
        dr = ImageDraw.Draw(im)

        def to_px(y_m: float, z_m: float) -> Tuple[int, int]:
            un = (y_m - UV_Y_MIN) / (UV_Y_MAX - UV_Y_MIN)
            vn = (z_m - UV_Z_MIN) / (UV_Z_MAX - UV_Z_MIN)
            u = (1.0 - un) if is_right else un
            return int(round(u * sw)), int(round((1.0 - vn) * sh))

        # 1. Rear triangle base zone (Y > +0.245, Z < 0.68)
        if col_rear != col_frame:
            p1, p2 = to_px(+0.245, 0.24), to_px(+0.78, 0.68)
            dr.rectangle([min(p1[0], p2[0]), min(p1[1], p2[1]), max(p1[0], p2[0]), max(p1[1], p2[1])], fill=(*col_rear, 255))

        # 2. Fork lower + curved fork arch base zone (Y < -0.365, Z < 0.81 — clears arch completely!)
        pf1, pf2 = to_px(-0.78, 0.24), to_px(-0.365, 0.81)
        dr.rectangle([min(pf1[0], pf2[0]), min(pf1[1], pf2[1]), max(pf1[0], pf2[0]), max(pf1[1], pf2[1])], fill=(*col_fork, 255))

        def band_poly(p_a, p_b, width_m: float, col):
            ax, ay = to_px(*p_a)
            bx, by = to_px(*p_b)
            dx, dy = bx - ax, by - ay
            L = max(1.0, math.hypot(dx, dy))
            w_px = width_m * (sw / (UV_Y_MAX - UV_Y_MIN))
            nx, ny = -dy / L * w_px * 0.5, dx / L * w_px * 0.5
            dr.polygon([(ax + nx, ay + ny), (bx + nx, by + ny), (bx - nx, by - ny), (ax - nx, ay - ny)], fill=(*col, 255))

        # 3. Main Frame & Rear Stay Racing Graphics (isotropic metric widths!)
        if style == "arg_stripes":
            band_poly((-0.30, 0.86), (+0.11, 0.42), 0.022, col_acc)
            band_poly((-0.26, 0.89), (+0.18, 0.70), 0.015, col_acc)
            band_poly((+0.63, 0.39), (+0.31, 0.60), 0.022, col_acc)
            band_poly((+0.62, 0.36), (+0.23, 0.40), 0.012, col_acc2)
        elif style == "bgd_slash":
            band_poly((-0.29, 0.91), (+0.18, 0.70), 0.018, col_acc)
            band_poly((-0.31, 0.83), (+0.13, 0.40), 0.020, col_acc)
            band_poly((+0.62, 0.39), (+0.31, 0.60), 0.018, col_acc)
            band_poly((+0.60, 0.36), (+0.25, 0.40), 0.012, col_frame)
        elif style == "bra_chevron":
            band_poly((-0.28, 0.92), (+0.18, 0.72), 0.020, col_acc)
            band_poly((-0.30, 0.82), (+0.12, 0.41), 0.022, col_acc)
            band_poly((+0.62, 0.39), (+0.31, 0.60), 0.020, col_acc)
            band_poly((+0.58, 0.36), (+0.25, 0.40), 0.014, col_frame)
        elif style == "ind_sweep":
            band_poly((-0.28, 0.93), (+0.18, 0.72), 0.016, col_acc)
            band_poly((-0.27, 0.90), (+0.18, 0.69), 0.010, col_acc2)
            band_poly((-0.31, 0.84), (+0.13, 0.42), 0.018, col_acc)
            band_poly((-0.28, 0.80), (+0.16, 0.39), 0.011, col_acc2)
            band_poly((+0.62, 0.40), (+0.31, 0.61), 0.016, col_acc)
            band_poly((+0.62, 0.37), (+0.31, 0.58), 0.010, col_acc2)
        elif style == "ita_pinstripe":
            band_poly((-0.28, 0.93), (+0.22, 0.70), 0.012, col_acc)
            band_poly((-0.28, 0.91), (+0.22, 0.68), 0.007, col_acc2)
            band_poly((+0.62, 0.39), (+0.31, 0.60), 0.013, col_acc)
            band_poly((+0.62, 0.37), (+0.31, 0.58), 0.007, col_acc2)
        elif style == "eng_crosscut":
            band_poly((-0.28, 0.93), (+0.18, 0.70), 0.022, col_acc)
            band_poly((-0.31, 0.83), (+0.14, 0.41), 0.024, col_acc)
            band_poly((+0.62, 0.40), (+0.31, 0.60), 0.022, col_acc)
            band_poly((+0.55, 0.36), (+0.24, 0.40), 0.014, col_acc2)

        # 4. Fork Lower Geometric Racing Graphics
        band_poly((-0.59, 0.45), (-0.49, 0.64), 0.024, col_fdec)
        band_poly((-0.55, 0.44), (-0.46, 0.61), 0.012, col_fdec2)

        # 5. Matte Black Rubber Rock Guard along underside of downtube belly (with beveled border)!
        band_poly((-0.18, 0.56), (+0.16, 0.33), 0.030, (34, 38, 44))
        band_poly((-0.18, 0.56), (+0.16, 0.33), 0.025, col_guard)

        # 5b. Subtle diagonal 2x2 twill carbon-fiber micro-weave over raw/dark regions + protective frame tape patches
        arr = np.asarray(im, dtype=np.int16)
        yy = np.arange(sh, dtype=np.int16)[:, None]
        xx = np.arange(sw, dtype=np.int16)[None, :]
        # Crisp subtle twill weave pattern (period 12 px at 2x supersample)
        twill = (((xx + yy) % 12) < 6).astype(np.int16) * 2 - 1
        twill2 = (((xx - yy + 4096) % 12) < 6).astype(np.int16) * 2 - 1
        weave_delta = (twill * 4 + twill2 * 2)
        lum = (arr[:, :, 0] + arr[:, :, 1] + arr[:, :, 2]) // 3
        dark_mask = (lum < 85).astype(np.int16)
        for ch in range(3):
            arr[:, :, ch] = np.clip(arr[:, :, ch] + weave_delta * dark_mask, 0, 255)
        im = Image.fromarray(arr.astype(np.uint8), mode="RGBA")
        dr = ImageDraw.Draw(im)

        # Factory rubber chainstay protection pad strip border
        band_poly((+0.29, 0.39), (+0.57, 0.37), 0.022, (36, 40, 46))
        band_poly((+0.29, 0.39), (+0.57, 0.37), 0.017, (16, 18, 22))

        # 5c. Crisp factory technical micro-decals (fork lower spec + seatstay monocoque label + sag ticks!)
        f_micro = load_ttf(20, bold=True)
        fk_p0, fk_p1 = to_px(-0.62, 0.44), to_px(-0.49, 0.68)
        fk_l, fk_r = (fk_p1, fk_p0) if fk_p0[0] > fk_p1[0] else (fk_p0, fk_p1)
        fk_ang = -math.degrees(math.atan2(fk_r[1] - fk_l[1], fk_r[0] - fk_l[0]))
        fk_mid = ((fk_l[0] + fk_r[0]) // 2, (fk_l[1] + fk_r[1]) // 2)
        fk_txt_col = (240, 244, 248) if sum(col_fork) < 380 else (20, 24, 28)
        draw_rotated_text(im, "200MM DH FACTORY", fk_mid, fk_ang, f_micro, fk_txt_col, None, outline_w=0)

        ss_p0, ss_p1 = to_px(+0.36, 0.56), to_px(+0.58, 0.43)
        ss_l, ss_r = (ss_p1, ss_p0) if ss_p0[0] > ss_p1[0] else (ss_p0, ss_p1)
        ss_ang = -math.degrees(math.atan2(ss_r[1] - ss_l[1], ss_r[0] - ss_l[0]))
        ss_mid = ((ss_l[0] + ss_r[0]) // 2, (ss_l[1] + ss_r[1]) // 2)
        ss_txt_col = (232, 236, 240) if sum(col_rear) < 380 else (26, 30, 36)
        draw_rotated_text(im, "29/27.5 MONOCOQUE", ss_mid, ss_ang, load_ttf(17, bold=True), ss_txt_col, None, outline_w=0)

        # Suspension sag-percentage ruler ticks near upper seat tube
        sag_col = (232, 236, 240, 230) if sum(col_frame) < 380 else (28, 32, 38, 220)
        for ti, lbl in enumerate(("10", "20", "30")):
            tx, ty = to_px(+0.255 + ti * 0.004, 0.695 + ti * 0.022)
            dr.line([(tx - 14, ty), (tx + 14, ty)], fill=sag_col, width=3)
            dr.text((tx + 18, ty - 10), f"{lbl}%", font=load_ttf(14, bold=True), fill=sag_col)

        # 6. Crisp Isotropic Rider Name & Country Code Typography (Always Left-to-Right Readable!)
        dt_p0 = to_px(-0.27, 0.80)
        dt_p1 = to_px(+0.05, 0.48)
        dt_l, dt_r = (dt_p1, dt_p0) if dt_p0[0] > dt_p1[0] else (dt_p0, dt_p1)
        dt_ang = -math.degrees(math.atan2(dt_r[1] - dt_l[1], dt_r[0] - dt_l[0]))
        dt_mid = ((dt_l[0] + dt_r[0]) // 2, (dt_l[1] + dt_r[1]) // 2)
        f_dt = load_ttf(68, bold=True)
        f_code = load_ttf(44, bold=True)
        outline = (16, 18, 22) if sum(col_txt) > 380 else (244, 246, 248)
        draw_rotated_text(im, spec["brand_text"], dt_mid, dt_ang, f_dt, col_txt, outline, outline_w=3)

        # Offset country code cleanly perpendicular to downtube centerline
        rad_a = math.radians(-dt_ang)
        perp_x = int(-math.sin(rad_a) * 58)
        perp_y = int(math.cos(rad_a) * 58)
        draw_rotated_text(im, spec["country_code"], (dt_mid[0] + perp_x, dt_mid[1] + perp_y), dt_ang, f_code, col_code, (14, 16, 20), outline_w=3)

        # Crisp top-tube rider typography
        tt_p0, tt_p1 = to_px(-0.22, 0.89), to_px(+0.06, 0.76)
        tt_l, tt_r = (tt_p1, tt_p0) if tt_p0[0] > tt_p1[0] else (tt_p0, tt_p1)
        tt_ang = -math.degrees(math.atan2(tt_r[1] - tt_l[1], tt_r[0] - tt_l[0]))
        tt_mid = ((tt_l[0] + tt_r[0]) // 2, (tt_l[1] + tt_r[1]) // 2)
        draw_rotated_text(im, spec["brand_text"], tt_mid, tt_ang, load_ttf(38, bold=True), col_txt, outline, outline_w=2)

        return im.resize((W, H // 2), Image.Resampling.LANCZOS)

    right_im = paint_side(is_right=True)
    left_im = paint_side(is_right=False)
    canvas.paste(right_im, (0, 0))
    canvas.paste(left_im, (0, H // 2))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.convert("RGB").save(out_path, quality=95)
    return out_path


def generate_wheel_sidewall_texture(spec: dict, out_path: str) -> str:
    """Generate 2x supersampled 1024x1024 radial tire+rim texture with 'DOWNHILL DH' sidewall text & colored rim decals."""
    S = 1024
    SS = 2
    B = S * SS
    C = spec["colors"]
    col_rim1 = hex_to_rgb255(C["rim_decal_hex"])
    col_rim2 = hex_to_rgb255(C["rim_decal2_hex"])

    im = Image.new("RGBA", (B, B), (22, 24, 27, 255))
    dr = ImageDraw.Draw(im)
    cx, cy = B // 2, B // 2
    scale_px = (B * 0.48) / (R_WHEEL_OUTER * 1.02)

    r_bead = int(R_RIM_OUTER * scale_px)
    r_inner = int(R_RIM_INNER * scale_px)
    # Concentric molded tire sidewall rings for authentic rubber carcass realism
    for rr_m, r_col, rw in (
        (R_RIM_OUTER + 0.041, (30, 33, 38, 255), 4),
        (R_RIM_OUTER + 0.036, (18, 20, 23, 255), 3),
        (R_RIM_OUTER + 0.011, (32, 36, 42, 255), 4),
    ):
        rr = int(rr_m * scale_px)
        dr.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], outline=r_col, width=rw)
    dr.ellipse([cx - r_bead, cy - r_bead, cx + r_bead, cy + r_bead], fill=(24, 26, 30, 255), outline=(44, 48, 54, 255), width=8)
    # High-contrast subtle rim bead pinstripe
    r_pin = int((R_RIM_OUTER - 0.004) * scale_px)
    dr.ellipse([cx - r_pin, cy - r_pin, cx + r_pin, cy + r_pin], outline=(*col_rim1, 210), width=4)
    dr.ellipse([cx - r_inner, cy - r_inner, cx + r_inner, cy + r_inner], fill=(20, 22, 26, 255))

    # Colored racing rim decal arcs (4 quadrants on carbon rim sidewall!)
    r_rim_mid = int(0.5 * (r_bead + r_inner))
    rim_w = max(14, int((r_bead - r_inner) * 0.44))
    for start_a, col in ((20, col_rim1), (110, col_rim2), (200, col_rim1), (290, col_rim2)):
        dr.arc([cx - r_rim_mid, cy - r_rim_mid, cx + r_rim_mid, cy + r_rim_mid], start=start_a, end=start_a + 40, fill=(*col, 248), width=rim_w)

    # Crisp radial "DOWNHILL DH" white tire sidewall typography (tight kerning, top & bottom!)
    r_txt = int((R_RIM_OUTER + 0.025) * scale_px)
    f_tire = load_ttf(44, bold=True)
    label = "DOWNHILL DH"
    for base_deg, flip_dir in ((90.0, 1.0), (270.0, -1.0)):
        span_deg = 28.0
        for idx, ch in enumerate(label):
            if ch == " ":
                continue
            t = idx / float(max(1, len(label) - 1)) - 0.5
            ang_d = base_deg - flip_dir * t * span_deg
            ar = math.radians(ang_d)
            px = int(cx + math.cos(ar) * r_txt)
            py = int(cy - math.sin(ar) * r_txt)
            rot_deg = (ang_d - 90.0) if flip_dir > 0 else (ang_d + 90.0)
            draw_rotated_text(im, ch, (px, py), rot_deg, f_tire, (235, 238, 242), None, outline_w=0)

    # Secondary tire casing spec arcs at left/right quadrants (0 deg & 180 deg)
    f_spec = load_ttf(28, bold=True)
    spec_lbl = "29x2.50 WT  DH CASING  3C GRIP"
    for base_deg, flip_dir in ((0.0, 1.0), (180.0, -1.0)):
        span_deg = 42.0
        for idx, ch in enumerate(spec_lbl):
            if ch == " ":
                continue
            t = idx / float(max(1, len(spec_lbl) - 1)) - 0.5
            ang_d = base_deg - flip_dir * t * span_deg
            ar = math.radians(ang_d)
            px = int(cx + math.cos(ar) * r_txt)
            py = int(cy - math.sin(ar) * r_txt)
            rot_deg = (ang_d - 90.0) if flip_dir > 0 else (ang_d + 90.0)
            draw_rotated_text(im, ch, (px, py), rot_deg, f_spec, (212, 218, 224), None, outline_w=0)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    im.resize((S, S), Image.Resampling.LANCZOS).convert("RGB").save(out_path, quality=95)
    return out_path


def generate_for_bike(bike_id: str, assets_root: str = r"C:\Antigravity\Downhill Racing 2027\Assets") -> Tuple[str, str]:
    spec = REALISTIC_BIKE_SPECS[bike_id]
    tex_dir = os.path.join(assets_root, "Vehicles", spec["slug"], "textures")
    os.makedirs(tex_dir, exist_ok=True)
    p1 = generate_bike_livery_texture(spec, os.path.join(tex_dir, f"{bike_id}_frame_livery.png"))
    p2 = generate_wheel_sidewall_texture(spec, os.path.join(tex_dir, f"{bike_id}_wheel_sidewall.png"))
    return p1, p2


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "ALL"
    ids = list(REALISTIC_BIKE_SPECS.keys()) if arg.upper() == "ALL" else [arg]
    for bid in ids:
        p1, p2 = generate_for_bike(bid)
        print(f"Generated 2x supersampled isotropic textures for {bid}: {os.path.basename(p1)}, {os.path.basename(p2)}")
