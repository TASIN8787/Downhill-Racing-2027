"""Compose 2x4 INTERACTION_PHYSICS_SHOWCASE.png contact sheet from Godot QA screenshots."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

QA_DIR = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject\qa_interaction")
OUT_PATH = QA_DIR / "INTERACTION_PHYSICS_SHOWCASE.png"

TILES = [
    ("01_riding_side_ortho.png", "01  ATTACK COAST — Side Ortho IK"),
    ("02_cockpit_grip_braking.png", "02  HARD BRAKING — Cockpit Grip & Lever"),
    ("03_startline_straddle.png", "03  START STRADDLE — Samira + BIKE-004"),
    ("04_downhill_riding_mud_puddles.png", "04  LIVE PHYSICS — Wet Mud & Roost"),
    ("05_airborne_whip_jump.png", "05  BUNNY-HOP — Airborne Whip Trick"),
    ("06_offbike_walk_push.png", "06  NON-VEHICLE — Off-Bike Push Walk"),
    ("07_crash_ragdoll_tumble.png", "07  CRASH PHYSICS — 11-Body Ragdoll"),
    ("08_podium_victory_snow.png", "08  VICTORY EMOTE — Tassi on Snow"),
]


def main() -> None:
    tw, th = 640, 360
    pad = 12
    hdr = 54
    cols, rows = 4, 2
    cw = cols * tw + (cols + 1) * pad
    ch = hdr + rows * th + (rows + 1) * pad
    canvas = Image.new("RGB", (cw, ch), (14, 17, 22))
    draw = ImageDraw.Draw(canvas)

    try:
        title_font = ImageFont.truetype("arialbd.ttf", 24)
        label_font = ImageFont.truetype("arialbd.ttf", 14)
    except OSError:
        title_font = ImageFont.load_default()
        label_font = ImageFont.load_default()

    draw.text(
        (pad, 14),
        "DOWNHILL RACING 2027 — Character & Bike Interaction, 22 Animations & Jolt 3D Physics Showcase",
        fill=(242, 246, 252),
        font=title_font,
    )

    for i, (fname, caption) in enumerate(TILES):
        r, c = divmod(i, cols)
        x = pad + c * (tw + pad)
        y = hdr + pad + r * (th + pad)
        fpath = QA_DIR / fname
        if fpath.exists():
            im = Image.open(fpath).convert("RGB").resize((tw, th), Image.Resampling.LANCZOS)
            canvas.paste(im, (x, y))
        else:
            draw.rectangle([x, y, x + tw, y + th], fill=(38, 22, 22))
            draw.text((x + 16, y + th // 2), f"MISSING: {fname}", fill=(255, 130, 130), font=label_font)

        draw.rectangle([x, y + th - 26, x + tw, y + th], fill=(10, 12, 16))
        draw.text((x + 10, y + th - 21), caption, fill=(235, 242, 250), font=label_font)

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(OUT_PATH, optimize=True)
    print(f"[SAVED] {OUT_PATH} ({canvas.size[0]}x{canvas.size[1]}, {OUT_PATH.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
