"""Build release branding, Windows icon, Inno Setup wizard BMPs & marketing showcases for Downhill Racing 2027 v1.0.0."""
from __future__ import annotations

import argparse
import shutil
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(r"C:\Antigravity\Downhill Racing 2027")
GODOT = ROOT / "GodotProject"
UI_ART = GODOT / "assets" / "ui_art"
QA = GODOT / "qa_interaction"
INSTALLER = GODOT / "installer"
MKT = ROOT / "marketing"

# Exact Brand Palette
COL_DARK = (12, 15, 20, 255)      # #0C0F14
COL_SLATE = (26, 34, 45, 255)     # #1A222D
COL_CYAN = (0, 229, 255, 255)     # #00E5FF
COL_VOLT = (223, 255, 0, 255)     # #DFFF00
COL_ORANGE = (255, 85, 0, 255)    # #FF5500
COL_WHITE = (255, 255, 255, 255)  # #FFFFFF
COL_MUTED = (180, 198, 218, 255)


def load_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\impact.ttf",
    ]
    for p in candidates:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def cover_crop(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    im = img.convert("RGBA")
    sw, sh = im.size
    scale = max(target_w / sw, target_h / sh)
    nw, nh = int(round(sw * scale)), int(round(sh * scale))
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x0 = (nw - target_w) // 2
    y0 = (nh - target_h) // 2
    return im.crop((x0, y0, x0 + target_w, y0 + target_h))


def make_squircle_icon(raw_icon: Path, out_png: Path, out_ico: Path) -> Image.Image:
    im = cover_crop(Image.open(raw_icon), 512, 512)
    mask = Image.new("L", (512, 512), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle([8, 8, 503, 503], radius=96, fill=255)
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    canvas.paste(im, (0, 0), mask)
    # Subtle outer neon cyan rim + thin volt inner highlight for taskbar pop
    rim = ImageDraw.Draw(canvas)
    rim.rounded_rectangle([10, 10, 501, 501], radius=94, outline=(0, 229, 255, 220), width=6)
    rim.rounded_rectangle([18, 18, 493, 493], radius=86, outline=(223, 255, 0, 110), width=2)
    out_png.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_png, "PNG")
    out_ico.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(
        out_ico,
        format="ICO",
        sizes=[(256, 256), (128, 128), (64, 64), (48, 48), (32, 32), (16, 16)],
    )
    print(f"[ICON] Saved {out_png} & {out_ico}")
    return canvas


def make_wizard_bmps(icon_rgba: Image.Image) -> None:
    # Large vertical sidebar BMP: 164x314 (24-bit RGB, no alpha)
    w, h = 164, 314
    bg = Image.new("RGBA", (w, h), COL_DARK)
    d = ImageDraw.Draw(bg)
    # Subtle diagonal speed lines
    for i in range(-h, w + h, 26):
        d.line([(i, h), (i + 120, 0)], fill=(26, 34, 45, 255), width=2)
    # Right accent divider stripe (Cyan -> Volt)
    d.rectangle([w - 5, 0, w - 1, h // 2], fill=COL_CYAN)
    d.rectangle([w - 5, h // 2, w - 1, h], fill=COL_VOLT)
    # Top glow
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([-20, 24, w + 10, 190], fill=(0, 229, 255, 45))
    glow = glow.filter(ImageFilter.GaussianBlur(24))
    bg = Image.alpha_composite(bg, glow)
    d = ImageDraw.Draw(bg)
    # Centered bike icon
    ic_sm = icon_rgba.resize((120, 120), Image.Resampling.LANCZOS)
    bg.paste(ic_sm, ((w - 120) // 2 - 2, 42), ic_sm)
    # Title text
    f_t = load_font(18, True)
    f_s = load_font(11, True)
    d.text((w // 2 - 2, 188), "DOWNHILL", font=f_t, fill=COL_WHITE, anchor="mm")
    d.text((w // 2 - 2, 210), "RACING", font=f_t, fill=COL_CYAN, anchor="mm")
    d.rounded_rectangle([w // 2 - 32, 224, w // 2 + 28, 246], radius=4, fill=COL_VOLT)
    d.text((w // 2 - 2, 235), "2027", font=load_font(15, True), fill=COL_DARK, anchor="mm")
    d.text((w // 2 - 2, 278), "RELEASE v1.0.0", font=f_s, fill=COL_MUTED, anchor="mm")
    d.text((w // 2 - 2, 294), "WINDOWS x64", font=load_font(9, True), fill=COL_CYAN, anchor="mm")
    bg.convert("RGB").save(INSTALLER / "wizard_banner.bmp", "BMP")

    # Small corner BMP: 55x55
    sm_bg = Image.new("RGBA", (55, 55), COL_DARK)
    ic_55 = icon_rgba.resize((49, 49), Image.Resampling.LANCZOS)
    sm_bg.paste(ic_55, (3, 3), ic_55)
    sm_bg.convert("RGB").save(INSTALLER / "wizard_small.bmp", "BMP")
    print("[BMP] Saved wizard_banner.bmp (164x314) & wizard_small.bmp (55x55)")


def paste_logo(canvas: Image.Image, box_x: int, box_y: int, target_h: int) -> int:
    lp = UI_ART / "logo_downhill_2027.png"
    if not lp.exists():
        return 0
    logo = Image.open(lp).convert("RGBA")
    lw = int(round(logo.width * (target_h / logo.height)))
    logo_r = logo.resize((lw, target_h), Image.Resampling.LANCZOS)
    canvas.paste(logo_r, (box_x, box_y), logo_r)
    return lw


def make_github_hero_banner(icon_rgba: Image.Image) -> None:
    w, h = 1280, 640
    bg_p = UI_ART / "keyart_hero_banner.png"
    bg = cover_crop(Image.open(bg_p), w, h) if bg_p.exists() else Image.new("RGBA", (w, h), COL_DARK)
    # Left-to-right carbon vignette so logo & badge pop cleanly
    grad = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    for x in range(w):
        t = max(0.0, 1.0 - (x / (w * 0.78)))
        a = int(min(238, 45 + (t ** 1.35) * 205))
        gd.line([(x, 0), (x, h)], fill=(12, 15, 20, a))
    for y in range(h - 140, h):
        t = (y - (h - 140)) / 140.0
        gd.line([(0, y), (w, y)], fill=(12, 15, 20, int(t * 215)))
    canvas = Image.alpha_composite(bg, grad)
    d = ImageDraw.Draw(canvas)
    # Top cyan accent rule + bottom volt rule
    d.rectangle([0, 0, w, 5], fill=COL_CYAN)
    d.rectangle([0, h - 5, w, h], fill=COL_VOLT)
    # Bike app icon badge
    ic = icon_rgba.resize((128, 128), Image.Resampling.LANCZOS)
    canvas.paste(ic, (58, 116), ic)
    # Main Logo
    paste_logo(canvas, 56, 266, 138)
    # Tagline + Feature pills
    f_tag = load_font(22, True)
    d.text((62, 424), "NATIVE WINDOWS 3D DOWNHILL MOUNTAIN-BIKE RACING", font=f_tag, fill=COL_WHITE)
    pills = [
        ("RELEASE v1.0.0", COL_VOLT, COL_DARK),
        ("6 GLOBAL TRACKS", COL_CYAN, COL_DARK),
        ("24/7 ONLINE MULTIPLAYER", COL_SLATE, COL_WHITE),
        ("XBOX / PS CONTROLLER", COL_SLATE, COL_WHITE),
    ]
    px = 62
    py = 474
    f_p = load_font(15, True)
    for txt, fill_c, txt_c in pills:
        bb = d.textbbox((0, 0), txt, font=f_p)
        pw = (bb[2] - bb[0]) + 28
        ph = 36
        d.rounded_rectangle([px, py, px + pw, py + ph], radius=5, fill=fill_c, outline=COL_CYAN if fill_c == COL_SLATE else fill_c, width=2)
        d.text((px + pw // 2, py + ph // 2), txt, font=f_p, fill=txt_c, anchor="mm")
        px += pw + 12
    # Bottom right spec note
    d.text((w - 42, h - 30), "Godot 4.8 • Jolt Physics 3D • Intel Iris Xe & RTX Forward+", font=load_font(15, False), fill=COL_MUTED, anchor="rm")
    out = MKT / "github_banner_hero.png"
    canvas.convert("RGB").save(out, "PNG", optimize=True)
    print(f"[BANNER] Saved {out}")


def make_grid_showcase(
    out_name: str,
    title: str,
    subtitle: str,
    tiles: list[tuple[str, str, str]],
    cols: int,
    rows: int,
    icon_rgba: Image.Image,
) -> None:
    w, h = 1920, 1080
    canvas = Image.new("RGBA", (w, h), COL_DARK)
    d = ImageDraw.Draw(canvas)
    # Subtle carbon stripe background
    for i in range(-h, w + h, 42):
        d.line([(i, h), (i + 320, 0)], fill=(19, 24, 32, 255), width=2)
    # Header bar
    d.rectangle([0, 0, w, 96], fill=(12, 15, 20, 245))
    d.rectangle([0, 96, w, 100], fill=COL_CYAN)
    ic_s = icon_rgba.resize((62, 62), Image.Resampling.LANCZOS)
    canvas.paste(ic_s, (30, 17), ic_s)
    lw = paste_logo(canvas, 106, 20, 56)
    hx = 106 + lw + 26
    d.rectangle([hx, 24, hx + 3, 72], fill=COL_VOLT)
    d.text((hx + 18, 22), title, font=load_font(28, True), fill=COL_WHITE)
    d.text((hx + 18, 56), subtitle, font=load_font(15, True), fill=COL_CYAN)
    d.text((w - 32, 48), "RELEASE v1.0.0  •  WINDOWS x64", font=load_font(16, True), fill=COL_VOLT, anchor="rm")

    # Grid layout
    pad_x, pad_y = 32, 24
    gap = 20
    top_y = 122
    bot_h = 34
    cell_w = (w - pad_x * 2 - gap * (cols - 1)) // cols
    cell_h = (h - top_y - bot_h - gap * (rows - 1)) // rows
    f_ct = load_font(19, True)
    f_cs = load_font(13, True)
    for idx, (fn, label_t, label_sub) in enumerate(tiles):
        r = idx // cols
        c = idx % cols
        x0 = pad_x + c * (cell_w + gap)
        y0 = top_y + r * (cell_h + gap)
        bar_h = 58
        img_h = cell_h - bar_h
        tp = QA / fn
        d.rectangle([x0, y0, x0 + cell_w, y0 + cell_h], fill=(12, 15, 20, 245))
        if tp.exists():
            src_im = Image.open(tp).convert("RGBA")
            # Contain-fit inside (cell_w, img_h) so ZERO UI/logo clipping!
            sw, sh = src_im.size
            sc = min(cell_w / sw, img_h / sh)
            nw, nh = int(round(sw * sc)), int(round(sh * sc))
            resized = src_im.resize((nw, nh), Image.Resampling.LANCZOS)
            canvas.paste(resized, (x0 + (cell_w - nw) // 2, y0 + (img_h - nh) // 2))
        d.rectangle([x0, y0 + img_h, x0 + cell_w, y0 + cell_h], fill=(16, 21, 29, 255))
        d.rectangle([x0, y0, x0 + cell_w, y0 + cell_h], outline=COL_CYAN, width=2)
        d.rectangle([x0, y0 + img_h, x0 + 5, y0 + cell_h], fill=COL_VOLT)
        d.text((x0 + 16, y0 + img_h + 10), label_t, font=f_ct, fill=COL_WHITE)
        d.text((x0 + 16, y0 + img_h + 34), label_sub, font=f_cs, fill=COL_VOLT)

    # Footer
    d.text((w // 2, h - 17), "DOWNHILL RACING 2027  •  371/371 AUTOMATED AUDIT PASS  •  56–60 FPS @ 1280×720 (INTEL IRIS XE SAFE)", font=load_font(12, True), fill=COL_MUTED, anchor="mm")
    out = MKT / out_name
    canvas.convert("RGB").save(out, "PNG", optimize=True)
    print(f"[SHOWCASE] Saved {out}")


def make_promo_poster(raw_poster: Path, icon_rgba: Image.Image) -> None:
    w, h = 1080, 1920
    bg = cover_crop(Image.open(raw_poster), w, h)
    grad = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    # Top 26% dark vignette for crisp logo readability
    for y in range(520):
        a = int(((1.0 - y / 520.0) ** 1.3) * 235)
        gd.line([(0, y), (w, y)], fill=(12, 15, 20, a))
    # Bottom 22% dark vignette for feature strip
    for y in range(h - 440, h):
        t = (y - (h - 440)) / 440.0
        a = int((t ** 1.15) * 245)
        gd.line([(0, y), (w, y)], fill=(12, 15, 20, a))
    canvas = Image.alpha_composite(bg, grad)
    d = ImageDraw.Draw(canvas)
    d.rectangle([0, 0, w, 10], fill=COL_CYAN)
    d.rectangle([0, h - 10, w, h], fill=COL_VOLT)
    # Centered bike icon emblem + main logo at top
    ic = icon_rgba.resize((132, 132), Image.Resampling.LANCZOS)
    canvas.paste(ic, ((w - 132) // 2, 54), ic)
    lp = UI_ART / "logo_downhill_2027.png"
    if lp.exists():
        logo = Image.open(lp).convert("RGBA")
        lh = 200
        lw = int(round(logo.width * (lh / logo.height)))
        if lw > 920:
            lw = 920
            lh = int(round(logo.height * (lw / logo.width)))
        canvas.paste(logo.resize((lw, lh), Image.Resampling.LANCZOS), ((w - lw) // 2, 206), logo.resize((lw, lh), Image.Resampling.LANCZOS))

    # Bottom promo callouts
    d.rounded_rectangle([w // 2 - 170, h - 332, w // 2 + 170, h - 278], radius=6, fill=COL_VOLT)
    d.text((w // 2, h - 305), "OUT NOW  •  RELEASE v1.0.0", font=load_font(22, True), fill=COL_DARK, anchor="mm")
    d.text((w // 2, h - 224), "CONQUER 6 GLOBAL MOUNTAINS", font=load_font(34, True), fill=COL_WHITE, anchor="mm")
    d.text((w // 2, h - 170), "ARGENTINA  •  BANGLADESH  •  BRAZIL  •  INDIA  •  ITALY  •  ENGLAND", font=load_font(18, True), fill=COL_CYAN, anchor="mm")
    d.line([(120, h - 128), (w - 120, h - 128)], fill=(0, 229, 255, 160), width=2)
    d.text((w // 2, h - 86), "24/7 FREE ONLINE MULTIPLAYER  •  JOLT PHYSICS 3D  •  XBOX & PS READY", font=load_font(18, True), fill=COL_WHITE, anchor="mm")
    d.text((w // 2, h - 46), "WINDOWS 10 / 11 x64  •  INTEL IRIS XE & RTX FORWARD+ MODES", font=load_font(15, False), fill=COL_MUTED, anchor="mm")
    out = MKT / "promo_poster_vertical.png"
    canvas.convert("RGB").save(out, "PNG", optimize=True)
    print(f"[POSTER] Saved {out}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--icon", required=True)
    ap.add_argument("--poster", required=True)
    args = ap.parse_args()

    MKT.mkdir(parents=True, exist_ok=True)
    INSTALLER.mkdir(parents=True, exist_ok=True)

    icon_rgba = make_squircle_icon(Path(args.icon), UI_ART / "app_icon.png", INSTALLER / "app_icon.ico")
    make_wizard_bmps(icon_rgba)
    make_github_hero_banner(icon_rgba)

    make_grid_showcase(
        "feature_showcase_tracks.png",
        "WORLD TOUR  //  6 DISTINCT GLOBAL BIOMES",
        "5.3 – 7.2 KM LONG ENDURANCE DESCENTS • DYNAMIC WEATHER • ZERO ROAD INTRUSIONS",
        [
            ("map_01_ARG.png", "01  CONDOR RIDGE DESCENT (ARGENTINA)", "6.1 KM  •  -820M DROP  •  Alpine Ridge & Lake Bowl"),
            ("map_02_BGD.png", "02  SANGU RIDGE RUN (BANGLADESH)", "5.3 KM  •  -650M DROP  •  Red Laterite & Bamboo Bridges"),
            ("map_03_BRA.png", "03  ARAUCARIA RUSH (BRAZIL)", "6.5 KM  •  -740M DROP  •  Freeride Flow Park & Big Air"),
            ("map_04_IND.png", "04  DEODAR DESCENT (INDIA)", "7.2 KM  •  -960M DROP  •  Himalayan Snow Corridor"),
            ("map_05_ITA.png", "05  PALE SPIRE DOWNHILL (ITALY)", "5.8 KM  •  -880M DROP  •  Steep Dolomite Scree Chutes"),
            ("map_06_ENG.png", "06  SLATE & FELL (ENGLAND)", "5.5 KM  •  -680M DROP  •  Wet Slate Quarry & Moorland"),
        ],
        cols=3,
        rows=2,
        icon_rgba=icon_rgba,
    )

    make_grid_showcase(
        "feature_showcase_ui_hud.png",
        "NEXT-GEN UI/UX  //  ONLINE MULTIPLAYER & GARAGE",
        "EXACT BRAND DESIGN SYSTEM • 24/7 SUPABASE CLOUD LOBBIES • FULL XBOX & PS SUPPORT",
        [
            ("22_main_menu_home.png", "MAIN MENU & LIVE 3D RIDER", "Carbon Dark / Neon Cyan / Volt Yellow • Full Gamepad Nav"),
            ("24_garage_bike_character.png", "BIKE & GEAR CUSTOMIZATION", "6 Riders • 6 Factory Downhill Bikes • 3D Orbit Garage"),
            ("26_multiplayer_lobby_menu.png", "24/7 ONLINE MULTIPLAYER", "Free Cloud Room Codes (DH-XXXX) + Public Lobbies + LAN"),
            ("28_nfs_camera_ai_combat.png", "NFS CHASE HUD & LIVE SPLITS", "Dynamic Minimap • Elevation Profile • Cadence/HR/Power"),
        ],
        cols=2,
        rows=2,
        icon_rgba=icon_rgba,
    )

    make_grid_showcase(
        "feature_showcase_physics_action.png",
        "PHYSICS, STUNTS & COMBAT  //  JOLT 3D ENGINE",
        "COUPLED DRIVETRAIN • 2-BONE IK • 11-BODY RAGDOLL • AI COMBAT • 22 ANIMATION STATES",
        [
            ("16_mega_obstacle_ramp.png", "MEGA KICKER RAMPS & BIG AIR", "High-Speed Launches • Dynamic Suspension Compression"),
            ("20_npc_race_start_countdown.png", "6-RIDER START GATE COUNTDOWN", "Randomized AI Rivals • 3-2-1-GO Launch • Start Audience"),
            ("21_stunts_combat_wheelie_stoppie.png", "WHEELIE, STOPPIE & COMBAT", "Manuals • Handbrake Drifts • Mid-Air Spins • Punch & Kick"),
            ("08_podium_victory_snow.png", "WORLD CUP FINISH ARENA & PODIUM", "Cheering Crowds • Victory Emotes • Live Weather Snow"),
        ],
        cols=2,
        rows=2,
        icon_rgba=icon_rgba,
    )

    make_promo_poster(Path(args.poster), icon_rgba)

    src_sc = QA / "INTERACTION_PHYSICS_SHOWCASE.png"
    if src_sc.exists():
        shutil.copy2(src_sc, MKT / "interaction_physics_showcase.png")
        print(f"[COPY] {MKT / 'interaction_physics_showcase.png'}")

    print("[DONE] Marketing kit & Windows branding generated cleanly!")


if __name__ == "__main__":
    main()
