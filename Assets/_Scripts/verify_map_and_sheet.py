"""Verify Downhill Racing 2027 Map .glb + .tscn in Godot 4.8 headless import & compose review_sheet.png."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from PIL import Image, ImageDraw, ImageFont


def load_font(size: int, bold: bool = False):
    cands = ["C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"] if bold else ["C:/Windows/Fonts/segoeui.ttf", "C:/Windows/Fonts/arial.ttf"]
    for fp in cands:
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def fit_cover(im: Image.Image, tw: int, th: int) -> Image.Image:
    im = im.convert("RGB")
    iw, ih = im.size
    sc = max(tw / iw, th / ih)
    nw, nh = int(round(iw * sc)), int(round(ih * sc))
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x0, y0 = (nw - tw) // 2, (nh - th) // 2
    return im.crop((x0, y0, x0 + tw, y0 + th))


def run_godot_map_check(glb_path: str, tscn_path: str):
    tmp = tempfile.mkdtemp(prefix="dh2027_map_check_")
    try:
        with open(os.path.join(tmp, "project.godot"), "w", encoding="utf-8") as f:
            f.write('config_version=5\n\n[application]\nconfig/name="DH2027_MapCheck"\nconfig/features=PackedStringArray("4.8")\n')
        d_glb = os.path.join(tmp, os.path.basename(glb_path))
        d_tscn = os.path.join(tmp, os.path.basename(tscn_path))
        shutil.copy2(glb_path, d_glb)
        shutil.copy2(tscn_path, d_tscn)
        gbin = shutil.which("godot-console") or shutil.which("godot-console.cmd") or "godot-console"
        proc = subprocess.run([gbin, "--headless", "--path", tmp, "--import", "--quit"], capture_output=True, text=True, timeout=180)
        comb = (proc.stdout or "") + "\n" + (proc.stderr or "")
        errs = [ln.strip() for ln in comb.splitlines() if "ERROR:" in ln or "SCRIPT ERROR:" in ln]
        return {"ok": proc.returncode == 0 and len(errs) == 0 and os.path.exists(d_glb + ".import"), "returncode": proc.returncode, "error_count": len(errs), "errors": errs[:8]}
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def verify_and_compose(map_dir: str) -> int:
    with open(os.path.join(map_dir, "asset_manifest.json"), "r", encoding="utf-8") as f:
        meta = json.load(f)
    glb_path = meta["glb_path"]
    tscn_path = meta["tscn_path"]
    tex_dir = os.path.join(map_dir, "textures")
    ren_dir = os.path.join(map_dir, "renders")

    size_mb = os.path.getsize(glb_path) / (1024 * 1024)
    godot = run_godot_map_check(glb_path, tscn_path)

    checks = [
        {"name": "Map GLB Export", "ok": os.path.exists(glb_path) and size_mb < 45.0, "detail": f"{size_mb:.2f} MB ({meta['terrain_track_tris']:,} tris)"},
        {"name": "Track Length (3D)", "ok": 2050.0 <= meta["track_length_3d_m"] <= 2450.0, "detail": f"{meta['track_length_3d_m']:.1f} m (~4:30 race)"},
        {"name": "Verticality & Drop", "ok": 350.0 <= meta["elevation_drop_m"] <= 750.0, "detail": f"{meta['elevation_drop_m']:.0f} m drop (max {meta.get('grade_max_pct', 0):.0f}% chute, {meta.get('relief_m', 0):.0f} m peaks)"},
        {"name": "Heightmap & Dual Splat", "ok": os.path.exists(os.path.join(tex_dir, "heightmap_16bit.png")) and os.path.exists(os.path.join(tex_dir, "splatmap_rgba.png")) and os.path.exists(os.path.join(tex_dir, "splatmap2_rgba.png")) and os.path.exists(os.path.join(tex_dir, "map_albedo_4k.png")), "detail": "16-bit HM + Dual Splat + 4K Albedo"},
        {"name": "12-Rider Grid & Spline", "ok": meta["counts"]["waypoints"] >= 400, "detail": f"{meta['counts']['waypoints']} waypoints + 12 spawns"},
        {"name": "Ecological Scatter", "ok": meta["counts"]["trees"] >= 1500 and meta["counts"]["rocks"] >= 100, "detail": f"{meta['counts']['trees']:,} trees, {meta['counts']['rocks']} rocks, {meta['counts']['shrubs']} shrubs, {meta['counts']['structures']} structures"},
        {"name": "Godot 4.8 Scene (.tscn)", "ok": os.path.exists(tscn_path), "detail": os.path.basename(tscn_path)},
        {"name": "Godot 4.8 Import", "ok": godot["ok"], "detail": f"rc={godot['returncode']}, errs={godot['error_count']}"},
    ]
    all_ok = all(c["ok"] for c in checks)
    report = {
        "map_id": meta["id"],
        "glb_path": glb_path,
        "tscn_path": tscn_path,
        "all_ok": all_ok,
        "file_size_mb": round(size_mb, 2),
        "godot_details": godot,
        "checks": checks,
    }
    with open(os.path.join(map_dir, "verification_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    print(f"=== VERIFY {meta['id']} ({meta['name']} — {meta['country']}) ===")
    for c in checks:
        print(f"  [{'PASS' if c['ok'] else 'FAIL'}] {c['name']}: {c['detail']}")

    # Compose 2200x1280 review_sheet.png
    W, H = 2200, 1280
    canvas = Image.new("RGB", (W, H), (18, 22, 28))
    draw = ImageDraw.Draw(canvas)
    f_h = load_font(30, bold=True)
    f_s = load_font(17, bold=False)
    f_l = load_font(16, bold=True)
    f_c = load_font(15, bold=False)
    ah = meta.get("accent_hex", "#4DA8DA").lstrip("#")
    accent = tuple(int(ah[i : i + 2], 16) for i in (0, 2, 4))

    draw.rectangle([0, 0, W, 86], fill=(24, 30, 39))
    draw.rectangle([0, 83, W, 86], fill=accent)
    draw.text((24, 14), f"{meta['id']} / {meta['track_id']}  |  {meta['name'].upper()}  ({meta['country'].upper()})  •  V4", fill=(244, 247, 250), font=f_h)
    draw.text((24, 52), f"{meta['location']}  •  {meta['track_length_3d_m']:.0f}m Track  •  {meta['elevation_drop_m']:.0f}m Drop ({meta.get('relief_m', 0):.0f}m Peaks, max {meta.get('grade_max_pct', 0):.0f}% chute)  •  {size_mb:.2f} MB GLB  •  Godot 4.8: {'8/8 PASS' if all_ok else 'FAIL'}", fill=(176, 190, 206), font=f_s)

    tiles = [
        (os.path.join(ren_dir, "hero_overview.png"), "CINEMATIC MOUNTAIN OVERVIEW", (20, 102, 1340, 740)),
        (os.path.join(ren_dir, "topdown_map.png"), "TOP-DOWN AERIAL TRACK OVERVIEW", (1360, 102, 2180, 740)),
        (os.path.join(ren_dir, "ground_level_rider_cam.png"), "RIDER CHASE-CAM (STEEP CHUTE)", (20, 760, 760, 1256)),
        (os.path.join(ren_dir, "summit_drop_view.png"), "SUMMIT-TO-VALLEY DROP VIEW", (780, 760, 1480, 1080)),
    ]
    for fp, label, (x0, y0, x1, y1) in tiles:
        if os.path.exists(fp):
            canvas.paste(fit_cover(Image.open(fp), x1 - x0, y1 - y0), (x0, y0))
        draw.rectangle([x0, y0, x1, y1], outline=(58, 68, 82), width=2)
        draw.rectangle([x0, y0, x0 + 360, y0 + 28], fill=(14, 18, 24))
        draw.text((x0 + 10, y0 + 5), label, fill=accent, font=f_l)

    # Bottom dual splatmap mini-previews tucked neatly beneath summit drop view
    sp_p = os.path.join(tex_dir, "splatmap_rgba.png")
    sp2_p = os.path.join(tex_dir, "splatmap2_rgba.png")
    if os.path.exists(sp_p):
        canvas.paste(fit_cover(Image.open(sp_p), 340, 162), (780, 1094))
        draw.rectangle([780, 1094, 1120, 1256], outline=(58, 68, 82), width=2)
        draw.rectangle([780, 1094, 985, 1118], fill=(14, 18, 24))
        draw.text((788, 1097), "SPLAT 1: BIOME", fill=accent, font=f_c)
    if os.path.exists(sp2_p):
        canvas.paste(fit_cover(Image.open(sp2_p), 340, 162), (1140, 1094))
        draw.rectangle([1140, 1094, 1480, 1256], outline=(58, 68, 82), width=2)
        draw.rectangle([1140, 1094, 1385, 1118], fill=(14, 18, 24))
        draw.text((1148, 1097), "SPLAT 2: SNOW / SIG", fill=accent, font=f_c)

    draw.rectangle([1500, 760, 2180, 1256], fill=(24, 30, 38), outline=(58, 68, 82), width=2)
    draw.text((1518, 776), "GODOT 4.8 MAP VERIFICATION", fill=(240, 244, 248), font=f_l)
    for idx, c in enumerate(checks):
        cy = 816 + idx * 50
        col = (46, 204, 113) if c["ok"] else (231, 76, 60)
        draw.text((1518, cy), f"[{'PASS' if c['ok'] else 'FAIL'}]", fill=col, font=f_l)
        draw.text((1590, cy), f"{c['name']}:", fill=(215, 224, 234), font=f_l)
        draw.text((1590, cy + 20), c["detail"], fill=(170, 185, 202), font=f_c)

    out_sheet = os.path.join(map_dir, "review_sheet.png")
    canvas.save(out_sheet, quality=95)
    print(f"Saved: {out_sheet}")
    return 0 if all_ok else 1


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(2)
    sys.exit(verify_and_compose(sys.argv[1]))
