"""Patch Godot 4.8 `.import` files for PBR & map macro albedo textures to enable VRAM compression + mipmaps.

- `*Color.png`, `*Roughness.png`, and `map_albedo_2k.png` -> compress/mode=2 (VRAM Compressed), mipmaps/generate=true
- `*NormalGL.png` -> compress/mode=2, mipmaps/generate=true, compress/normal_map=1
- `splatmap*.png` and `heightmap_16bit.png` -> stay Lossless (compress/mode=0) with mipmaps/generate=false!
"""

from __future__ import annotations

import os
import re

GODOT_ROOT = r"C:\Antigravity\Downhill Racing 2027\GodotProject"


def patch_import_file(fp: str, is_normal: bool) -> bool:
    with open(fp, "r", encoding="utf-8") as f:
        txt = f.read()
    orig = txt

    def set_kv(content: str, key: str, value: str) -> str:
        pat = re.compile(rf"^{re.escape(key)}=.*$", re.MULTILINE)
        line = f"{key}={value}"
        if pat.search(content):
            return pat.sub(line, content, count=1)
        return content + f"\n{line}\n"

    txt = set_kv(txt, "compress/mode", "2")
    txt = set_kv(txt, "mipmaps/generate", "true")
    txt = set_kv(txt, "compress/normal_map", "1" if is_normal else "0")
    txt = set_kv(txt, "vram_texture", "true") if "vram_texture=" in txt and "metadata=" not in txt else txt
    # Replace metadata={"vram_texture": false}
    txt = txt.replace('"vram_texture": false', '"vram_texture": true')

    if txt != orig:
        with open(fp, "w", encoding="utf-8") as f:
            f.write(txt)
        return True
    return False


def main() -> int:
    patched = 0
    checked = 0

    for sub_rel in (("assets", "textures", "pbr"), ("assets", "textures", "pbr_2026"), ("assets", "open_assets")):
        pbr_root = os.path.join(GODOT_ROOT, *sub_rel)
        if not os.path.isdir(pbr_root):
            continue
        for root, _, files in os.walk(pbr_root):
            for fn in files:
                low = fn.lower()
                if low.endswith(".png.import") or low.endswith(".jpg.import"):
                    checked += 1
                    is_nrm = ("normalgl" in low) or ("_nor_gl_" in low)
                    if patch_import_file(os.path.join(root, fn), is_nrm):
                        patched += 1

    maps_root = os.path.join(GODOT_ROOT, "assets", "maps")
    for root, _, files in os.walk(maps_root):
        for fn in files:
            if fn == "map_albedo_2k.png.import":
                checked += 1
                if patch_import_file(os.path.join(root, fn), False):
                    patched += 1

    print(f"[OPTIMIZED] checked={checked} import files, patched={patched} (VRAM compressed + mipmaps)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
