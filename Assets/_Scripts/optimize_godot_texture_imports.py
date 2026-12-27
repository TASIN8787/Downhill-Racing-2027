"""Patch Godot 4.8 `.import` files across all 3D game asset folders to enable VRAM compression (S3TC/BPTC) + mipmaps.

- Strictly SKIPS `splatmap*.png`, `heightmap_16bit.png`, and `assets/ui_art/`.
- Sets `compress/mode=2`, `mipmaps/generate=true`, `"vram_texture": true`, `compress/normal_map=1` for normal maps.
- Sets `process/size_limit=1024` for environment/props/textures/open_assets & non-albedo maps,
  and `process/size_limit=2048` for hero bikes/characters/maps albedo textures.
"""

from __future__ import annotations

import os
import re

GODOT_ROOT = r"C:\Antigravity\Downhill Racing 2027\GodotProject"
TARGET_SUBDIRS = (
    ("assets", "bikes"),
    ("assets", "characters"),
    ("assets", "environment"),
    ("assets", "props"),
    ("assets", "maps"),
    ("assets", "textures"),
    ("assets", "open_assets"),
)
HERO_ALBEDO_GROUPS = {"bikes", "characters", "maps"}


def should_skip(rel_path_lower: str, filename_lower: str) -> bool:
    if "ui_art" in rel_path_lower:
        return True
    if "splatmap" in filename_lower or "heightmap" in filename_lower:
        return True
    return False


def patch_import_file(fp: str, group: str, is_normal: bool, is_rough_or_metal: bool) -> bool:
    with open(fp, "r", encoding="utf-8") as f:
        txt = f.read()
    orig = txt

    def set_kv(content: str, key: str, value: str) -> str:
        pat = re.compile(rf"^{re.escape(key)}=.*$", re.MULTILINE)
        line = f"{key}={value}"
        if pat.search(content):
            return pat.sub(line, content, count=1)
        return content + f"\n{line}\n"

    size_limit = "2048" if (group in HERO_ALBEDO_GROUPS and not is_normal and not is_rough_or_metal) else "1024"
    txt = set_kv(txt, "compress/mode", "2")
    txt = set_kv(txt, "mipmaps/generate", "true")
    txt = set_kv(txt, "compress/normal_map", "1" if is_normal else "0")
    txt = set_kv(txt, "process/size_limit", size_limit)
    txt = txt.replace('"vram_texture": false', '"vram_texture": true')

    if txt != orig:
        with open(fp, "w", encoding="utf-8") as f:
            f.write(txt)
        return True
    return False


def main() -> int:
    patched = 0
    checked = 0
    skipped = 0

    for sub in TARGET_SUBDIRS:
        group = sub[1]
        base = os.path.join(GODOT_ROOT, *sub)
        if not os.path.isdir(base):
            continue
        for root, _, files in os.walk(base):
            rel_low = os.path.relpath(root, GODOT_ROOT).lower()
            for fn in files:
                low = fn.lower()
                if not (low.endswith(".png.import") or low.endswith(".jpg.import")):
                    continue
                if should_skip(rel_low, low):
                    skipped += 1
                    continue
                checked += 1
                is_nrm = ("normal" in low) or ("nor_gl" in low) or ("_nrm" in low)
                is_rm = ("roughness" in low) or ("metallic" in low) or ("_rough" in low) or ("_arm_" in low) or ("_ao" in low)
                if patch_import_file(os.path.join(root, fn), group, is_nrm, is_rm):
                    patched += 1

    print(f"[VRAM OPT] checked={checked}, patched={patched}, skipped_data_maps={skipped}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
