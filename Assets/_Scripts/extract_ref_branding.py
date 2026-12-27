"""Extract the EXACT DOWNHILL RACING 2027 Logo and 2027 Neon Speed Emblem from the
user's uploaded UI/UX Design Sheet (2000x1125) into crisp transparent RGBA PNGs.
"""
from __future__ import annotations

from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

SRC = Path(r"C:\Users\tasin\.gemini\antigravity\brain\e126c697-4795-4258-aa27-ebcf6e0fe316\.user_uploaded\media_1798331935264_2be198b6.jpg")
OUT_DIR = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject\assets\ui_art")
OUT_DIR.mkdir(parents=True, exist_ok=True)


def flood_key_dark_panel(crop: Image.Image, target_w: int, target_h: int, dist_thresh: float = 34.0, soft_max: float = 64.0, knock_holes: bool = True) -> Image.Image:
    rgba = crop.convert("RGBA")
    arr = np.array(rgba, dtype=np.uint8)
    rgb = arr[:, :, :3].astype(np.float32)
    h, w, _ = rgb.shape

    # Sample border median color (the dark slate/carbon panel behind the logo)
    border_pixels = np.concatenate([rgb[0, :, :], rgb[h - 1, :, :], rgb[:, 0, :], rgb[:, w - 1, :]], axis=0)
    bg_col = np.median(border_pixels, axis=0)
    dist = np.sqrt(np.sum((rgb - bg_col[None, None, :]) ** 2, axis=2))
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    lum = np.max(rgb, axis=2)

    # Exterior background = low color-distance from panel color OR very dark low-sat diagonal grid lines
    bg_cand = (dist <= dist_thresh) | ((lum <= 48.0) & (sat <= 22.0))

    is_bg = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if bg_cand[0, x]:
            is_bg[0, x] = True; q.append((0, x))
        if bg_cand[h - 1, x]:
            is_bg[h - 1, x] = True; q.append((h - 1, x))
    for y in range(h):
        if bg_cand[y, 0]:
            is_bg[y, 0] = True; q.append((y, 0))
        if bg_cand[y, w - 1]:
            is_bg[y, w - 1] = True; q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not is_bg[ny, nx] and bg_cand[ny, nx]:
                is_bg[ny, nx] = True
                q.append((ny, nx))

    # Knock out enclosed dark holes ONLY in the left/center white & cyan letter zone (never touch black "2027" digits on yellow badge!)
    from scipy.ndimage import label as nd_label
    if knock_holes:
        hole_cand = (lum <= 28.0) & (sat <= 22.0)
        labeled, n_comp = nd_label(hole_cand)
        for cid in range(1, n_comp + 1):
            ys, xs = np.where(labeled == cid)
            if 10 <= len(ys) <= 2200:
                xm = float(np.mean(xs)) / float(w)
                ym = float(np.mean(ys)) / float(h)
                if not (xm > 0.56 and ym > 0.44):
                    is_bg[labeled == cid] = True

    alpha = np.full((h, w), 255, dtype=np.uint8)
    alpha[is_bg] = 0

    # Gentle anti-aliased feather strictly on edge pixels adjacent to exterior
    padded = np.pad(is_bg, 1, mode="constant", constant_values=True)
    touches = (
        padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
    ) & (~is_bg)
    soft_mask = touches & (dist < soft_max) & (sat < 35.0)
    if np.any(soft_mask):
        ramp = np.clip((dist[soft_mask] - dist_thresh) / max(1.0, soft_max - dist_thresh), 0.15, 1.0)
        alpha[soft_mask] = (ramp * 255.0).astype(np.uint8)

    arr[:, :, 3] = alpha
    out = Image.fromarray(arr, mode="RGBA")
    bbox = out.getbbox()
    if bbox is not None:
        out = out.crop(bbox)
    out = out.resize((int(round(out.width * min((target_w - 20) / out.width, (target_h - 14) / out.height))),
                      int(round(out.height * min((target_w - 20) / out.width, (target_h - 14) / out.height)))),
                     Image.Resampling.LANCZOS)
    # Crisp slight sharpening on upscaled typography
    r, g, b, a = out.split()
    rgb_sh = Image.merge("RGB", (r, g, b)).filter(ImageFilter.UnsharpMask(radius=1.0, percent=115, threshold=4))
    out = Image.merge("RGBA", (*rgb_sh.split(), a))

    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    canvas.paste(out, ((target_w - out.width) // 2, (target_h - out.height) // 2), out)
    return canvas


def main() -> None:
    sheet = Image.open(SRC).convert("RGB")
    w, h = sheet.size
    print(f"[SHEET] Loaded {SRC.name} ({w}x{h})")

    # Tightly cropped to exclude divider lines below and "Neon Speed Emblem" text to the right
    logo_box = (int(w * 0.145), int(h * 0.155), int(w * 0.292), int(h * 0.228))
    emb_box = (int(w * 0.326), int(h * 0.148), int(w * 0.382), int(h * 0.221))

    logo_im = flood_key_dark_panel(sheet.crop(logo_box), 960, 288, dist_thresh=42.0, soft_max=76.0, knock_holes=True)
    logo_im.save(OUT_DIR / "logo_downhill_2027.png", "PNG")
    print(f"[BRAND] Saved logo_downhill_2027.png from box={logo_box}")

    emb_im = flood_key_dark_panel(sheet.crop(emb_box), 320, 320, dist_thresh=42.0, soft_max=76.0, knock_holes=False)
    emb_im.save(OUT_DIR / "emblem_world_tour.png", "PNG")
    print(f"[BRAND] Saved emblem_world_tour.png from box={emb_box}")


if __name__ == "__main__":
    main()
