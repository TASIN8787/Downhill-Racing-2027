"""Verify realistic character .glb in Godot 4.8 headless import & compose labeled review_sheet.png."""

from __future__ import annotations

import argparse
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
    tmp = tempfile.mkdtemp(prefix=f"dh2027_char_{os.path.splitext(os.path.basename(glb_path))[0]}_")
    try:
        with open(os.path.join(tmp, "project.godot"), "w", encoding="utf-8") as f:
            f.write('config_version=5\n\n[application]\nconfig/name="DH2027_Check"\nconfig/features=PackedStringArray("4.8")\n')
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
        and joints >= 50
        and g_ok["ok"]
    )
    detail = f"{tris:,} tris, {joints}b, maxW={max_inf}, {tlen/(1024*1024):.2f}MB, godot={'OK' if g_ok['ok'] else 'ERR'}"
    return ok, detail, {"tris": tris, "joints": joints, "max_influences": max_inf, "file_size_mb": round(tlen / (1024*1024), 2), "godot_ok": g_ok["ok"]}


def verify_and_compose(char_dir: str) -> int:
    manifest_p = os.path.join(char_dir, "asset_manifest.json")
    with open(manifest_p, "r", encoding="utf-8") as f:
        meta = json.load(f)
    glb_path = meta["glb_path"]
    gltf, bin_blob, version, total_len = parse_glb(glb_path)
    min_v, max_v, tris, max_inf = inspect_glb_metrics(gltf, bin_blob)
    height_m = max_v[1] - min_v[1]
    x_mid = 0.5 * (min_v[0] + max_v[0])
    mats = len(gltf.get("materials", []))
    texs = len(gltf.get("textures", []))
    skins = gltf.get("skins", [])
    joints = len(skins[0]["joints"]) if skins else 0
    godot = run_godot_import(glb_path)
    lod1_path = meta.get("glb_lod1_path") or os.path.join(char_dir, f"{meta['slug']}_lod1.glb")
    lod2_path = meta.get("glb_lod2_path") or os.path.join(char_dir, f"{meta['slug']}_lod2.glb")
    lod1_ok, lod1_detail, lod1_meta = _check_lod_glb(lod1_path, 8000, 26000)
    lod2_ok, lod2_detail, lod2_meta = _check_lod_glb(lod2_path, 2500, 11000)

    checks = [
        {"name": "GLB Version", "ok": version == 2, "detail": f"v{version} ({total_len / (1024*1024):.2f} MB)"},
        {"name": "Triangles (LOD0)", "ok": 25000 <= tris <= 78000, "detail": f"{tris:,} (LOD0 near-AAA target)"},
        {"name": "Materials", "ok": 4 <= mats <= 18, "detail": f"{mats} PBR materials"},
        {"name": "Textures", "ok": texs >= 6, "detail": f"{texs} embedded maps"},
        {"name": "Skeleton", "ok": joints >= 50, "detail": f"{joints} game_engine bones"},
        {"name": "Max Weights", "ok": 1 <= max_inf <= 4, "detail": f"{max_inf} / vertex (max 4)"},
        {"name": "Height (+Y)", "ok": 1.65 <= height_m <= 1.88, "detail": f"{height_m:.3f} m"},
        {"name": "Ground Y=0", "ok": abs(min_v[1]) <= 0.02, "detail": f"min_y = {min_v[1]:+.4f} m"},
        {"name": "Centered X", "ok": abs(x_mid) <= 0.03, "detail": f"x_mid = {x_mid:+.4f} m"},
        {"name": "Godot 4.8 Import", "ok": godot["ok"], "detail": f"rc={godot['returncode']}, errs={godot['error_count']}"},
        {"name": "LOD1 Mesh", "ok": lod1_ok, "detail": lod1_detail},
        {"name": "LOD2 Mesh", "ok": lod2_ok, "detail": lod2_detail},
    ]
    all_ok = all(c["ok"] for c in checks)
    report = {
        "glb_path": glb_path, "all_ok": all_ok, "godot_import_ok": godot["ok"], "godot_details": godot,
        "metrics": {
            "file_size_mb": round(total_len / (1024*1024), 2), "triangles": tris, "materials": mats,
            "textures": texs, "joints": joints, "max_influences": max_inf, "height_m": round(height_m, 3),
            "lod1": lod1_meta, "lod2": lod2_meta,
        },
        "checks": checks,
    }
    with open(os.path.join(char_dir, "verification_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    # Compose labeled review sheet
    W, H = 2360, 1420
    canvas = Image.new("RGB", (W, H), (16, 20, 25))
    dr = ImageDraw.Draw(canvas)
    ft = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 28)
    fl = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 15)
    fs = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 14)

    acc = meta.get("accent_hex", "#74C8EA").lstrip("#")
    acc_rgb = (int(acc[0:2], 16), int(acc[2:4], 16), int(acc[4:6], 16))
    dr.rectangle([0, 0, W, 62], fill=(12, 15, 19))
    dr.line([(0, 62), (W, 62)], fill=acc_rgb, width=3)
    dr.text((26, 15), f"{meta['id']}  |  {meta['name'].upper()}  ({meta['country'].upper()})  —  REALISTIC 3D CHARACTER SHEET", fill=(244, 246, 248), font=ft)

    def paste_box(img_file, box, lbl):
        x0, y0, x1, y1 = box
        dr.rectangle([x0, y0, x1, y1], fill=(26, 31, 37), outline=(74, 86, 98), width=2)
        p = os.path.join(char_dir, "renders", img_file)
        if os.path.exists(p):
            im = Image.open(p).convert("RGB")
            sc = min((x1 - x0 - 8) / im.width, (y1 - y0 - 40) / im.height)
            nw, nh = int(im.width * sc), int(im.height * sc)
            im = im.resize((nw, nh), Image.Resampling.LANCZOS)
            canvas.paste(im, (x0 + (x1 - x0 - nw) // 2, y0 + 34 + (y1 - y0 - 40 - nh) // 2))
        dr.rectangle([x0 + 1, y0 + 1, x1 - 1, y0 + 32], fill=(20, 24, 29))
        dr.text((x0 + 12, y0 + 7), lbl, fill=(214, 224, 236), font=fl)

    paste_box("hero_34.png", (24, 80, 760, 1340), "HERO RENDER (3/4 VIEW)")
    paste_box("side_34.png", (778, 80, 1280, 880), "SIDE PROFILE")
    paste_box("rear_34.png", (1298, 80, 1800, 880), "REAR 3/4 VIEW")
    paste_box("helmet_closeup.png", (1818, 80, 2336, 680), "HELMET, GOGGLES & REAL FACE")
    paste_box("riding_pose_check.png", (1818, 698, 2336, 1340), "RIG QA: DH ATTACK CROUCH")

    # Verification checklist panel (12 checks in 2 columns x 6 rows)
    dr.rectangle([778, 898, 1800, 1340], fill=(24, 28, 34), outline=(74, 86, 98), width=2)
    dr.rectangle([779, 899, 1799, 930], fill=(20, 24, 29))
    dr.text((792, 905), "GODOT 4.8 & TECHNICAL VERIFICATION (V2 + LOD1/LOD2)", fill=(214, 224, 236), font=fl)
    for i, c in enumerate(checks):
        col_idx, row_idx = i // 6, i % 6
        tx = 796 + col_idx * 505
        ty = 946 + row_idx * 62
        col = (94, 214, 142) if c["ok"] else (244, 98, 98)
        dr.text((tx, ty), f"[{'PASS' if c['ok'] else 'FAIL'}] {c['name']}", fill=col, font=fl)
        dr.text((tx + 12, ty + 22), c["detail"], fill=(210, 218, 226), font=fs)

    dr.rectangle([0, 1362, W, H], fill=(12, 15, 19))
    dr.text((26, 1380), f"ID: {meta['id']} (V2)  |  HEIGHT: {height_m:.3f} m  |  LOD0/1/2: {tris:,} / {lod1_meta.get('tris',0):,} / {lod2_meta.get('tris',0):,} tris  |  BONES: {joints}  |  GODOT 4.8: {'12/12 PASS' if all_ok else 'FAIL'}", fill=(224, 232, 240), font=fl)

    out_sheet = os.path.join(char_dir, "review_sheet.png")
    canvas.save(out_sheet, "PNG")
    print(f"=== VERIFY {meta['id']} ({meta['name']}) ===")
    for c in checks:
        print(f"  [{'PASS' if c['ok'] else 'FAIL'}] {c['name']}: {c['detail']}")
    print("Saved:", out_sheet)
    return 0 if all_ok else 1


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("char_dir")
    args = ap.parse_args()
    sys.exit(verify_and_compose(args.char_dir))
