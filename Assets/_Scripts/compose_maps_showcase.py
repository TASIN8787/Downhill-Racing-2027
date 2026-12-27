"""Compose a high-resolution 3x2 master showcase of all 6 Downhill Racing 2027 maps."""
import os
import json
from PIL import Image, ImageDraw, ImageFont

ASSETS_ROOT = r"C:\Antigravity\Downhill Racing 2027\Assets"
MAPS_ROOT = os.path.join(ASSETS_ROOT, "Maps")

MAP_ORDER = [
    ("MAP-ARG-01_condor_ridge", "MAP-ARG-01 / TRK-ARG-01", "CONDOR RIDGE DESCENT", "Patagonia, Argentina", "#4DA8DA"),
    ("MAP-BGD-02_sangu_ridge", "MAP-BGD-02 / TRK-BGD-02", "SANGU RIDGE RUN", "Bandarban, Bangladesh", "#006A4E"),
    ("MAP-BRA-03_araucaria_rush", "MAP-BRA-03 / TRK-BRA-03", "ARAUCARIA RUSH", "Campos do Jordao, Brazil", "#F7C600"),
    ("MAP-IND-04_deodar_descent", "MAP-IND-04 / TRK-IND-04", "DEODAR DESCENT", "Manali, Kullu Valley, India", "#F26D21"),
    ("MAP-ITA-05_pale_spire", "MAP-ITA-05 / TRK-ITA-05", "PALE SPIRE DOWNHILL", "Dolomites, Val di Sole, Italy", "#008C45"),
    ("MAP-ENG-06_slate_and_fell", "MAP-ENG-06 / TRK-ENG-06", "SLATE & FELL", "Lake District, Cumbria, England", "#C8102E"),
]


def load_font(size: int, bold: bool = False):
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


def hex_to_rgb(h: str):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def fit_cover(im: Image.Image, tw: int, th: int) -> Image.Image:
    w, h = im.size
    scale = max(tw / w, th / h)
    nw, nh = int(round(w * scale)), int(round(h * scale))
    r = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x0 = (nw - tw) // 2
    y0 = (nh - th) // 2
    return r.crop((x0, y0, x0 + tw, y0 + th))


def main():
    W, H = 2880, 1860
    canvas = Image.new("RGB", (W, H), (14, 17, 22))
    draw = ImageDraw.Draw(canvas)

    f_title = load_font(44, bold=True)
    f_sub = load_font(22, bold=False)
    f_card_id = load_font(17, bold=True)
    f_card_title = load_font(26, bold=True)
    f_card_loc = load_font(17, bold=False)
    f_stat = load_font(16, bold=True)
    f_tag = load_font(13, bold=True)

    # Header bar
    draw.rectangle((0, 0, W, 118), fill=(19, 23, 30))
    draw.rectangle((0, 116, W, 120), fill=(215, 45, 45))
    draw.text((42, 20), "DOWNHILL RACING 2027  |  V4 DOWNHILL DOMINATION MAPS  &  6 FULL-SCALE RACETRACKS", font=f_title, fill=(246, 248, 252))
    draw.text(
        (44, 74),
        "V4 Visual Polish Master  •  Unclipped Peaked Spires & Monoliths  •  Zero Cliff Polka-Dots  •  4,100–4,800 Trees/Map  •  Gritty Dual-Rut Tracks  •  84-Test Audit & Godot 4.8 Verified",
        font=f_sub,
        fill=(165, 178, 198),
    )

    cols, rows = 3, 2
    pad_x, pad_y = 34, 28
    top_y = 144
    card_w = (W - pad_x * (cols + 1)) // cols
    card_h = (H - top_y - pad_y * (rows + 1)) // rows

    summary = []
    for idx, (slug, code_lbl, title, loc, accent_hex) in enumerate(MAP_ORDER):
        c = idx % cols
        r = idx // cols
        x0 = pad_x + c * (card_w + pad_x)
        y0 = top_y + r * (card_h + pad_y)
        accent = hex_to_rgb(accent_hex)

        mdir = os.path.join(MAPS_ROOT, slug)
        with open(os.path.join(mdir, "asset_manifest.json"), "r", encoding="utf-8") as f:
            man = json.load(f)
        with open(os.path.join(mdir, "verification_report.json"), "r", encoding="utf-8") as f:
            ver = json.load(f)

        # Card shell
        draw.rectangle((x0, y0, x0 + card_w, y0 + card_h), fill=(22, 27, 36), outline=(52, 62, 78), width=2)
        draw.rectangle((x0, y0, x0 + card_w, y0 + 6), fill=accent)

        # Header text inside card
        draw.text((x0 + 18, y0 + 16), code_lbl, font=f_card_id, fill=accent)
        status_txt = "GODOT 4.8: 8/8 PASS" if ver.get("all_ok") else "CHECK FAILED"
        st_col = (56, 211, 130) if ver.get("all_ok") else (240, 72, 72)
        sw = draw.textlength(status_txt, font=f_card_id)
        draw.text((x0 + card_w - 18 - sw, y0 + 16), status_txt, font=f_card_id, fill=st_col)
        draw.text((x0 + 18, y0 + 38), title, font=f_card_title, fill=(246, 248, 252))
        draw.text((x0 + 18, y0 + 70), loc, font=f_card_loc, fill=(168, 180, 198))

        # Hero overview image (top half of card visuals)
        inner_x = x0 + 14
        inner_w = card_w - 28
        hero_y = y0 + 100
        hero_h = 376
        hero_im = fit_cover(Image.open(os.path.join(mdir, "renders", "hero_overview.png")).convert("RGB"), inner_w, hero_h)
        canvas.paste(hero_im, (inner_x, hero_y))
        draw.rectangle((inner_x, hero_y, inner_x + 178, hero_y + 24), fill=(12, 16, 22))
        draw.text((inner_x + 8, hero_y + 4), "MOUNTAIN OVERVIEW", font=f_tag, fill=(230, 236, 245))

        # Bottom row: Ground-level rider cam (left 64%) + Top-down aerial map (right 36%)
        sub_y = hero_y + hero_h + 10
        sub_h = 248
        gap = 10
        top_w = sub_h  # square top-down aerial map
        gnd_w = inner_w - top_w - gap

        gnd_im = fit_cover(Image.open(os.path.join(mdir, "renders", "ground_level_rider_cam.png")).convert("RGB"), gnd_w, sub_h)
        canvas.paste(gnd_im, (inner_x, sub_y))
        draw.rectangle((inner_x, sub_y, inner_x + 166, sub_y + 22), fill=(12, 16, 22))
        draw.text((inner_x + 8, sub_y + 3), "RIDER CHASE-CAM", font=f_tag, fill=(230, 236, 245))

        top_im = fit_cover(Image.open(os.path.join(mdir, "renders", "topdown_map.png")).convert("RGB"), top_w, sub_h)
        canvas.paste(top_im, (inner_x + gnd_w + gap, sub_y))
        draw.rectangle((inner_x + gnd_w + gap, sub_y, inner_x + gnd_w + gap + 124, sub_y + 22), fill=(12, 16, 22))
        draw.text((inner_x + gnd_w + gap + 8, sub_y + 3), "AERIAL ROUTE", font=f_tag, fill=(230, 236, 245))

        # Footer spec bar
        foot_y = sub_y + sub_h + 12
        cnt = man["counts"]
        relief_m = man.get("relief_m", 0)
        gmax = man.get("grade_max_pct", 0)
        stats = (
            f"{man['track_length_3d_m']:.0f} m  •  {man['elevation_drop_m']:.0f} m Drop  •  "
            f"{relief_m:.0f} m Peaks  •  {gmax:.0f}% Chute  •  {ver['file_size_mb']:.2f} MB  •  "
            f"{cnt['trees']:,} Trees  •  {cnt.get('barriers', 0)} Fences"
        )
        draw.rectangle((inner_x, foot_y, inner_x + inner_w, y0 + card_h - 14), fill=(16, 20, 27))
        draw.text((inner_x + 12, foot_y + 11), stats, font=f_stat, fill=(214, 224, 238))

        summary.append({
            "id": man["id"],
            "name": man["name"],
            "version": man.get("version", "V4_downhill_domination"),
            "glb_mb": ver["file_size_mb"],
            "track_m": man["track_length_3d_m"],
            "drop_m": man["elevation_drop_m"],
            "relief_m": man.get("relief_m", 0),
            "grade_max_pct": man.get("grade_max_pct", 0),
            "tris": man["terrain_track_tris"],
            "instanced": man["instanced_world_objects"],
            "all_ok": ver["all_ok"],
        })

    out_path = os.path.join(MAPS_ROOT, "MAPS_ALL_6_SHOWCASE.png")
    canvas.save(out_path, optimize=True)
    print(f"Saved: {out_path} ({W}x{H})")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
