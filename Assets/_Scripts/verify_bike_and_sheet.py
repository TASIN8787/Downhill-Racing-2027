"""Verify realistic DH bike .glb in Godot 4.8 headless import & compose 6-view review_sheet.png."""

from __future__ import annotations

import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from PIL import Image, ImageDraw, ImageFont

COMPONENT_SIZES = {5120: (1, "b"), 5121: (1, "B"), 5122: (2, "h"), 5123: (2, "H"), 5125: (4, "I"), 5126: (4, "f")}
TYPE_COUNTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}


def parse_glb(glb_path: str):
    with open(glb_path, "rb") as f:
        data = f.read()
    magic, version, total_len = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise ValueError(f"Invalid GLB magic={hex(magic)}")
    off = 12
    gltf_json, bin_blob = None, b""
    while off < len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        chunk = data[off : off + clen]
        off += clen
        if ctype == 0x4E4F534A:
            gltf_json = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            bin_blob = chunk
    return gltf_json, bin_blob, version, total_len


def inspect_glb_metrics(gltf: dict, bin_blob: bytes):
    accessors = gltf.get("accessors", [])
    min_v = [1e9, 1e9, 1e9]
    max_v = [-1e9, -1e9, -1e9]
    tris = 0
    max_inf = 0
    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim.get("attributes", {})
            if "POSITION" in attrs:
                acc = accessors[attrs["POSITION"]]
                if acc.get("min") and acc.get("max"):
                    for i in range(3):
                        min_v[i] = min(min_v[i], acc["min"][i])
                        max_v[i] = max(max_v[i], acc["max"][i])
            if "indices" in prim:
                tris += accessors[prim["indices"]]["count"] // 3
            elif "POSITION" in attrs:
                tris += accessors[attrs["POSITION"]]["count"] // 3
            if "WEIGHTS_0" in attrs:
                wacc = accessors[attrs["WEIGHTS_0"]]
                bv = gltf["bufferViews"][wacc["bufferView"]]
                csize, fmt = COMPONENT_SIZES[wacc["componentType"]]
                tcnt = TYPE_COUNTS[wacc["type"]]
                stride = bv.get("byteStride", csize * tcnt)
                base = bv.get("byteOffset", 0) + wacc.get("byteOffset", 0)
                for idx in range(wacc["count"]):
                    vals = struct.unpack_from(f"<{tcnt}{fmt}", bin_blob, base + idx * stride)
                    nz = sum(1 for x in vals if x > 1e-5)
                    if nz > max_inf:
                        max_inf = nz
                if "WEIGHTS_1" in attrs:
                    max_inf = max(max_inf, 5)
    return min_v, max_v, tris, max_inf


def run_godot_import(glb_path: str):
    tmp = tempfile.mkdtemp(prefix=f"dh2027_bike_{os.path.splitext(os.path.basename(glb_path))[0]}_")
    try:
        with open(os.path.join(tmp, "project.godot"), "w", encoding="utf-8") as f:
            f.write('config_version=5\n\n[application]\nconfig/name="DH2027_BikeCheck"\nconfig/features=PackedStringArray("4.8")\n')
        dest = os.path.join(tmp, os.path.basename(glb_path))
        shutil.copy2(glb_path, dest)
        gbin = shutil.which("godot-console") or shutil.which("godot-console.cmd") or "godot-console"
        proc = subprocess.run([gbin, "--headless", "--path", tmp, "--import", "--quit"], capture_output=True, text=True, timeout=120)
        comb = (proc.stdout or "") + "\n" + (proc.stderr or "")
        errs = [ln.strip() for ln in comb.splitlines() if "ERROR:" in ln or "SCRIPT ERROR:" in ln]
        return {"ok": proc.returncode == 0 and len(errs) == 0 and os.path.exists(dest + ".import"), "returncode": proc.returncode, "error_count": len(errs), "errors": errs[:8]}
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def _check_lod_glb(lod_path: str | None, min_tris: int, max_tris: int):
    if not lod_path or not os.path.exists(lod_path):
        return False, "missing GLB", {}
    gltf, bin_blob, ver, tlen = parse_glb(lod_path)
    _, _, tris, max_inf = inspect_glb_metrics(gltf, bin_blob)
    skins = gltf.get("skins", [])
    joints = len(skins[0]["joints"]) if skins else 0
    g_ok = run_godot_import(lod_path)
    ok = (
        ver == 2
        and min_tris <= tris <= max_tris
        and 1 <= max_inf <= 4
        and joints >= 10
        and g_ok["ok"]
    )
    detail = f"{tris:,} tris, {joints}b, maxW={max_inf}, {tlen/(1024*1024):.2f}MB, godot={'OK' if g_ok['ok'] else 'ERR'}"
    return ok, detail, {"tris": tris, "joints": joints, "max_influences": max_inf, "file_size_mb": round(tlen / (1024*1024), 2), "godot_ok": g_ok["ok"]}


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


def verify_and_compose(bike_dir: str) -> int:
    with open(os.path.join(bike_dir, "asset_manifest.json"), "r", encoding="utf-8") as f:
        meta = json.load(f)
    glb_path = meta["glb_path"]
    gltf, bin_blob, version, total_len = parse_glb(glb_path)
    min_v, max_v, tris, max_inf = inspect_glb_metrics(gltf, bin_blob)
    length_m = max_v[2] - min_v[2]
    height_m = max_v[1] - min_v[1]
    width_m = max_v[0] - min_v[0]
    x_mid = 0.5 * (min_v[0] + max_v[0])
    mats = len(gltf.get("materials", []))
    texs = len(gltf.get("textures", []))
    skins = gltf.get("skins", [])
    joints = len(skins[0]["joints"]) if skins else 0
    godot = run_godot_import(glb_path)
    lod1_path = meta.get("glb_lod1_path") or os.path.join(bike_dir, f"{meta['slug']}_lod1.glb")
    lod2_path = meta.get("glb_lod2_path") or os.path.join(bike_dir, f"{meta['slug']}_lod2.glb")
    lod1_ok, lod1_detail, lod1_meta = _check_lod_glb(lod1_path, 14000, 32000)
    lod2_ok, lod2_detail, lod2_meta = _check_lod_glb(lod2_path, 4000, 14500)

    checks = [
        {"name": "GLB Version", "ok": version == 2, "detail": f"v{version} ({total_len / (1024*1024):.2f} MB)"},
        {"name": "Triangles (LOD0)", "ok": 30000 <= tris <= 150000, "detail": f"{tris:,} (LOD0 pro DH mechanical)"},
        {"name": "Materials", "ok": 6 <= mats <= 18, "detail": f"{mats} PBR materials"},
        {"name": "Textures", "ok": texs >= 3, "detail": f"{texs} embedded maps"},
        {"name": "Vehicle Rig", "ok": joints >= 10, "detail": f"{joints} articulated DH vehicle bones"},
        {"name": "Max Weights", "ok": 1 <= max_inf <= 4, "detail": f"{max_inf} / vertex (max 4)"},
        {"name": "Length (Z)", "ok": 1.85 <= length_m <= 2.15, "detail": f"{length_m:.3f} m"},
        {"name": "Height (+Y)", "ok": 0.98 <= height_m <= 1.22, "detail": f"{height_m:.3f} m (bar width {width_m:.3f} m)"},
        {"name": "Ground Y=0", "ok": abs(min_v[1]) <= 0.015, "detail": f"min_y = {min_v[1]:+.4f} m"},
        {"name": "Godot 4.8 Import", "ok": godot["ok"], "detail": f"rc={godot['returncode']}, errs={godot['error_count']}"},
        {"name": "LOD1 Mesh", "ok": lod1_ok, "detail": lod1_detail},
        {"name": "LOD2 Mesh", "ok": lod2_ok, "detail": lod2_detail},
    ]
    all_ok = all(c["ok"] for c in checks)
    report = {
        "glb_path": glb_path,
        "all_ok": all_ok,
        "godot_import_ok": godot["ok"],
        "godot_details": godot,
        "metrics": {
            "file_size_mb": round(total_len / (1024 * 1024), 2),
            "triangles": tris,
            "materials": mats,
            "textures": texs,
            "joints": joints,
            "max_influences": max_inf,
            "length_m": round(length_m, 3),
            "height_m": round(height_m, 3),
            "width_m": round(width_m, 3),
            "min_y": round(min_v[1], 4),
            "x_mid": round(x_mid, 4),
            "lod1": lod1_meta,
            "lod2": lod2_meta,
        },
        "checks": checks,
    }
    with open(os.path.join(bike_dir, "verification_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    print(f"=== VERIFY {meta['id']} ({meta['rider_name']} — {meta['country']}) ===")
    for c in checks:
        print(f"  [{'PASS' if c['ok'] else 'FAIL'}] {c['name']}: {c['detail']}")

    # Compose clean 6-panel studio review_sheet.png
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
    draw.text((24, 14), f"{meta['id']}  |  {meta['rider_name'].upper()} ({meta['country'].upper()})  —  PRO DOWNHILL RACE BIKE", fill=(244, 247, 250), font=f_h)
    draw.text((24, 52), f"LOD0/1/2: {tris:,} / {lod1_meta.get('tris',0):,} / {lod2_meta.get('tris',0):,} tris  •  {joints} Vehicle Bones  •  {length_m:.3f}m L × {height_m:.3f}m H × {width_m:.3f}m W  •  {report['metrics']['file_size_mb']:.2f} MB GLB  •  Godot 4.8: {'12/12 PASS' if all_ok else 'FAIL'}", fill=(176, 190, 206), font=f_s)

    ren_dir = os.path.join(bike_dir, "renders")
    panels = [
        ("hero_34.png", "HERO 3/4 DRIVE-SIDE", (20, 102, 860, 700)),
        ("drive_side_ortho.png", "RIGHT-SIDE ORTHO (DRIVE-SIDE)", (880, 102, 1520, 440)),
        ("nondrive_side_ortho.png", "LEFT-SIDE ORTHO (NON-DRIVE / ROTORS)", (880, 456, 1520, 794)),
        ("cockpit_closeup.png", "COCKPIT & DUAL-CROWN UPPER", (1540, 102, 2180, 440)),
        ("suspension_closeup.png", "REAR LINKAGE & COIL SHOCK", (1540, 456, 2180, 794)),
        ("drivetrain_closeup.png", "7-SPEED DH DRIVETRAIN & REAR BRAKE", (1540, 810, 2180, 1256)),
    ]
    for fn, label, (x0, y0, x1, y1) in panels:
        fp = os.path.join(ren_dir, fn)
        if os.path.exists(fp):
            tile = fit_cover(Image.open(fp), x1 - x0, y1 - y0)
            canvas.paste(tile, (x0, y0))
        draw.rectangle([x0, y0, x1, y1], outline=(58, 68, 82), width=2)
        draw.rectangle([x0, y0, x0 + 360, y0 + 28], fill=(14, 18, 24))
        draw.text((x0 + 10, y0 + 5), label, fill=accent, font=f_l)

    # Bottom-left verification readout card
    bx0, by0, bx1, by1 = 20, 718, 1520, 1256
    # Use left half for front_rear_top or extra hero detail? Wait: put checklist neatly in (20, 810, 1520, 1256) and front/rear ortho if present!
    draw.rectangle([20, 718, 860, 1256], fill=(24, 30, 38), outline=(58, 68, 82), width=2)
    draw.text((38, 734), "GODOT 4.8 TECHNICAL VERIFICATION CHECKLIST (V2 + LOD1/LOD2)", fill=(240, 244, 248), font=f_l)
    for idx, c in enumerate(checks):
        cy = 770 + idx * 38
        col = (46, 204, 113) if c["ok"] else (231, 76, 60)
        draw.text((38, cy), f"[{'PASS' if c['ok'] else 'FAIL'}]", fill=col, font=f_l)
        draw.text((112, cy), f"{c['name']}:", fill=(215, 224, 234), font=f_l)
        draw.text((305, cy), c["detail"], fill=(170, 185, 202), font=f_c)

    # Front/Rear ortho preview panel if rendered
    fr_fp = os.path.join(ren_dir, "front_34.png")
    if os.path.exists(fr_fp):
        tile = fit_cover(Image.open(fr_fp), 1520 - 880, 1256 - 810)
        canvas.paste(tile, (880, 810))
        draw.rectangle([880, 810, 1520, 1256], outline=(58, 68, 82), width=2)
        draw.rectangle([880, 810, 1220, 838], fill=(14, 18, 24))
        draw.text((890, 815), "FRONT 3/4 VIEW (STANCE & FORK)", fill=accent, font=f_l)

    sheet_path = os.path.join(bike_dir, "review_sheet.png")
    canvas.save(sheet_path, quality=95)
    print(f"Saved: {sheet_path}")
    return 0 if all_ok else 1


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: verify_bike_and_sheet.py <bike_dir>")
        sys.exit(2)
    sys.exit(verify_and_compose(sys.argv[1]))
