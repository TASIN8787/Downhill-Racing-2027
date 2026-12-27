"""Process generated stylized UI art into crisp alpha-keyed RGBA logos, emblems,
resized 1280x720 hero banner, and a subtle diagonal carbon/tread tile texture.
"""
from __future__ import annotations

from collections import deque
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

UI_ART_DIR = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject\assets\ui_art")
UI_ART_DIR.mkdir(parents=True, exist_ok=True)


def flood_key_black(src_path: Path, dst_path: Path, target_w: int, target_h: int, thresh: int = 24, soft: int = 38) -> bool:
    if not src_path.exists():
        print(f"[SKIP] Missing {src_path}")
        return False
    im = Image.open(src_path).convert("RGBA")
    arr = np.array(im, dtype=np.uint8)
    rgb = arr[:, :, :3].astype(np.int16)
    lum = np.max(rgb, axis=2)  # max channel captures dark background best

    h, w = lum.shape
    is_bg = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()

    # Seed from all 4 borders
    for x in range(w):
        if lum[0, x] <= thresh:
            is_bg[0, x] = True
            q.append((0, x))
        if lum[h - 1, x] <= thresh:
            is_bg[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if lum[y, 0] <= thresh:
            is_bg[y, 0] = True
            q.append((y, 0))
        if lum[y, w - 1] <= thresh:
            is_bg[y, w - 1] = True
            q.append((y, w - 1))

    # Flood-fill connected pure-dark exterior only (protects dark chrome/shadows inside the logo!)
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not is_bg[ny, nx]:
                if lum[ny, nx] <= thresh:
                    is_bg[ny, nx] = True
                    q.append((ny, nx))

    # Also knock out tiny enclosed pure-black counter-holes inside bright chrome letters (O, A, 0)
    # without touching the dark knobby tire arcs!
    pure_black = lum <= 12
    from scipy.ndimage import label as nd_label
    labeled, n_comp = nd_label(pure_black)
    if n_comp > 0:
        for cid in range(1, n_comp + 1):
            ys, xs = np.where(labeled == cid)
            area = len(ys)
            if 60 <= area <= 12000:
                ym = float(np.mean(ys)) / float(h)
                if 0.30 <= ym <= 0.72:
                    is_bg[labeled == cid] = True

    alpha = np.full((h, w), 255, dtype=np.uint8)
    alpha[is_bg] = 0

    # Soft anti-aliased edge feathering strictly on pixels touching exterior background
    padded = np.pad(is_bg, 1, mode="constant", constant_values=True)
    touches_bg = (
        padded[:-2, 1:-1] | padded[2:, 1:-1] | padded[1:-1, :-2] | padded[1:-1, 2:]
        | padded[:-2, :-2] | padded[:-2, 2:] | padded[2:, :-2] | padded[2:, 2:]
    ) & (~is_bg)
    edge_soft = touches_bg & (lum < soft)
    if np.any(edge_soft):
        ramp = np.clip((lum[edge_soft].astype(np.float32) - thresh) / max(1.0, float(soft - thresh)), 0.0, 1.0)
        alpha[edge_soft] = (ramp * 255.0).astype(np.uint8)

    arr[:, :, 3] = alpha
    out_im = Image.fromarray(arr, mode="RGBA")

    # Tightly crop opaque bbox + small clean margin
    bbox = out_im.getbbox()
    if bbox is not None:
        out_im = out_im.crop(bbox)
    out_im.thumbnail((target_w - 24, target_h - 16), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    px = (target_w - out_im.width) // 2
    py = (target_h - out_im.height) // 2
    canvas.paste(out_im, (px, py), out_im)
    canvas.save(dst_path, "PNG")
    print(f"[UI ART] {dst_path.name} saved ({target_w}x{target_h}, bbox={bbox})")
    return True


def make_carbon_stripe_tile(dst_path: Path, sz: int = 256) -> None:
    im = Image.new("RGBA", (sz, sz), (10, 14, 22, 255))
    dr = ImageDraw.Draw(im)
    step = 16
    for y in range(-sz, sz * 2, step):
        dr.polygon(
            [(0, y), (sz, y - sz), (sz, y - sz + 6), (0, y + 6)],
            fill=(20, 26, 38, 255),
        )
        dr.line([(0, y + 7), (sz, y - sz + 7)], fill=(255, 107, 0, 22), width=1)
    im.save(dst_path, "PNG")
    print(f"[UI ART] {dst_path.name} saved ({sz}x{sz})")


def main() -> None:
    flood_key_black(UI_ART_DIR / "logo_downhill_2027_raw.png", UI_ART_DIR / "logo_downhill_2027.png", 1024, 384, thresh=22, soft=56)
    flood_key_black(UI_ART_DIR / "emblem_world_tour_raw.png", UI_ART_DIR / "emblem_world_tour.png", 384, 384, thresh=22, soft=54)

    banner_p = UI_ART_DIR / "keyart_hero_banner.png"
    if banner_p.exists():
        b_im = Image.open(banner_p).convert("RGB")
        if b_im.size != (1280, 720):
            # Cover-crop cleanly to 16:9
            target_r = 1280.0 / 720.0
            cur_r = b_im.width / float(max(1, b_im.height))
            if cur_r > target_r:
                nw = int(round(b_im.height * target_r))
                left = (b_im.width - nw) // 2
                b_im = b_im.crop((left, 0, left + nw, b_im.height))
            else:
                nh = int(round(b_im.width / target_r))
                top = (b_im.height - nh) // 2
                b_im = b_im.crop((0, top, b_im.width, top + nh))
            b_im = b_im.resize((1280, 720), Image.Resampling.LANCZOS)
        b_im.save(banner_p, "PNG")
        print(f"[UI ART] {banner_p.name} normalized (1280x720)")

    make_carbon_stripe_tile(UI_ART_DIR / "bg_carbon_stripe.png", 256)


if __name__ == "__main__":
    main()
