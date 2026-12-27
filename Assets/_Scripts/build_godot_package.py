"""Stage unified clean Godot 4.8 game package for Downhill Racing 2027.

Copies ONLY runtime game-ready files (NO .blend, .blend1, .npy, 4K raw textures, or studio renders)
into `C:\\Antigravity\\Downhill Racing 2027\\GodotProject\\assets\\`, downscales active PBR maps to
crisp 1024x1024 PNGs (for Intel Iris Xe VRAM efficiency), and writes `map_catalog.json`.
"""

from __future__ import annotations

import json
import os
import shutil
import sys
from typing import Dict

from PIL import Image

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

from realistic_map_specs import MAP_SPECS

ASSETS_ROOT = r"C:\Antigravity\Downhill Racing 2027\Assets"
GODOT_ROOT = r"C:\Antigravity\Downhill Racing 2027\GodotProject"
PBR_SRC_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
EXTRA_MANIFEST = os.path.join(PBR_SRC_ROOT, "_extra_packs_manifest.json")

CHAR_SLUGS = [
    "CHAR-001_pessi_penlassino",
    "CHAR-002_shahi_padnan",
    "CHAR-003_tassi_junior",
    "CHAR-004_samira_samiri",
    "CHAR-005_anito_papareo",
    "CHAR-006_rijlo_puff",
]
BIKE_SLUGS = [
    "BIKE-001_pessi_penlassino",
    "BIKE-002_shahi_padnan",
    "BIKE-003_tassi_junior",
    "BIKE-004_samira_samiri",
    "BIKE-005_anito_papareo",
    "BIKE-006_rijlo_puff",
]


def copy_if_exists(src: str, dst: str) -> bool:
    if not os.path.exists(src):
        return False
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copy2(src, dst)
    return True


def resize_png_1k(src: str, dst: str, size: int = 1024) -> bool:
    if not os.path.exists(src):
        return False
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with Image.open(src) as im:
        if im.size != (size, size):
            im = im.resize((size, size), Image.Resampling.LANCZOS)
        im.save(dst, "PNG", optimize=False)
    return True


def stage_pbr_pack(pack_id: str, dst_pbr_root: str) -> Dict[str, str]:
    src_dir = os.path.join(PBR_SRC_ROOT, pack_id)
    out_dir = os.path.join(dst_pbr_root, pack_id)
    res: Dict[str, str] = {}
    for ch_key, suffix in (
        ("albedo", "Color.png"),
        ("normal", "NormalGL.png"),
        ("roughness", "Roughness.png"),
    ):
        src = os.path.join(src_dir, f"{pack_id}_2K-PNG_{suffix}")
        dst = os.path.join(out_dir, f"{pack_id}_1K_{suffix}")
        if resize_png_1k(src, dst, 1024):
            res[ch_key] = f"res://assets/textures/pbr/{pack_id}/{pack_id}_1K_{suffix}"
    return res


def main() -> int:
    dst_assets = os.path.join(GODOT_ROOT, "assets")
    os.makedirs(dst_assets, exist_ok=True)

    # 1. Stage 6 V2 Characters (LOD0 + LOD1 + LOD2 + manifest)
    c_count = 0
    for slug in CHAR_SLUGS:
        sd = os.path.join(ASSETS_ROOT, "Characters", slug)
        dd = os.path.join(dst_assets, "characters", slug)
        for fn in (f"{slug}.glb", f"{slug}_lod1.glb", f"{slug}_lod2.glb", "asset_manifest.json"):
            if copy_if_exists(os.path.join(sd, fn), os.path.join(dd, fn)):
                if fn.endswith(".glb"):
                    c_count += 1

    # 2. Stage 6 V2 Bikes (LOD0 + LOD1 + LOD2 + manifest)
    b_count = 0
    for slug in BIKE_SLUGS:
        sd = os.path.join(ASSETS_ROOT, "Vehicles", slug)
        dd = os.path.join(dst_assets, "bikes", slug)
        for fn in (f"{slug}.glb", f"{slug}_lod1.glb", f"{slug}_lod2.glb", "asset_manifest.json"):
            if copy_if_exists(os.path.join(sd, fn), os.path.join(dd, fn)):
                if fn.endswith(".glb"):
                    b_count += 1

    # 3. Stage all 34 reusable Environment & Prop GLBs
    env_count = 0
    for rel_sub, dst_sub in (
        (r"Environment\Vegetation", "environment/vegetation"),
        (r"Environment\Rocks", "environment/rocks"),
        (r"Environment\Architecture", "environment/architecture"),
        (r"Props\TrackObjects", "props/track_objects"),
        (r"Props\Bridges", "props/bridges"),
        (r"Props\Obstacles", "props/obstacles"),
    ):
        src_folder = os.path.join(ASSETS_ROOT, rel_sub)
        if not os.path.isdir(src_folder):
            continue
        for fn in sorted(os.listdir(src_folder)):
            if fn.lower().endswith(".glb"):
                copy_if_exists(os.path.join(src_folder, fn), os.path.join(dst_assets, dst_sub, fn))
                env_count += 1

    # 4. Stage ALL active PBR packs referenced by EVERY map (incl. V2 overrides -> zero empty slots!)
    extra_manifest = {}
    if os.path.exists(EXTRA_MANIFEST):
        with open(EXTRA_MANIFEST, "r", encoding="utf-8") as f:
            extra_manifest = json.load(f)

    packs_needed = {
        "Ground037", "Ground048", "Ground033", "Ground054",
        "Grass001", "Grass004", "Gravel021",
        "Rock020", "Rock023", "Rock028", "Rock030", "Rock035", "Snow006",
    }
    for _mid, _mspec in MAP_SPECS.items():
        for _role, _val in _mspec.get("pbr_layers", {}).items():
            if isinstance(_val, (list, tuple)) and _val:
                packs_needed.add(str(_val[0]))
    for role in ("mud_wet", "dirt_damp", "gravel_wet", "rock_mossy", "metal_steel", "metal_alum", "metal_dark", "fabric_ripstop"):
        info = extra_manifest.get(role)
        if isinstance(info, dict) and info.get("prefix"):
            packs_needed.add(info["prefix"])

    dst_pbr = os.path.join(dst_assets, "textures", "pbr")
    staged_pbr: Dict[str, Dict[str, str]] = {}
    for pid in sorted(packs_needed):
        staged_pbr[pid] = stage_pbr_pack(pid, dst_pbr)

    mud_id = extra_manifest.get("mud_wet", {}).get("prefix", "Ground048")
    if mud_id not in staged_pbr or not staged_pbr[mud_id]:
        mud_id = "Ground048"
    mud_maps = staged_pbr.get(mud_id, staged_pbr.get("Ground048", {}))

    sig_default = extra_manifest.get("gravel_wet", {}).get("prefix", "Gravel021")
    sig_maps = staged_pbr.get(sig_default, staged_pbr.get("Gravel021", {}))

    # 5. Stage all 6 V4 Maps & generate map_catalog.json
    catalog: Dict[str, object] = {}
    m_count = 0
    for map_id, spec in MAP_SPECS.items():
        slug = spec["slug"]
        sd = os.path.join(ASSETS_ROOT, "Maps", slug)
        dd = os.path.join(dst_assets, "maps", slug)
        copy_if_exists(os.path.join(sd, f"{slug}_terrain_and_track.glb"), os.path.join(dd, f"{slug}_terrain_and_track.glb"))
        copy_if_exists(os.path.join(sd, "track_data.json"), os.path.join(dd, "track_data.json"))
        copy_if_exists(os.path.join(sd, "asset_manifest.json"), os.path.join(dd, "asset_manifest.json"))
        for tf in ("splatmap_rgba.png", "splatmap2_rgba.png", "heightmap_16bit.png", "map_albedo_2k.png"):
            copy_if_exists(os.path.join(sd, "textures", tf), os.path.join(dd, "textures", tf))

        pl = spec["pbr_layers"]
        trk_id, trk_tint = pl["track"]
        rck_id, _ = pl["rock"]
        for_id, _ = pl["forest"]
        mdw_id, _ = pl["meadow"]
        sig_pair = pl.get("signature")
        sig_id = sig_pair[0] if isinstance(sig_pair, (list, tuple)) and sig_pair else ""
        def _pick(pid: str, fb: str) -> Dict[str, str]:
            d = staged_pbr.get(pid, {})
            if d.get("albedo") and d.get("normal"):
                return d
            return staged_pbr.get(fb, {})

        trk_maps = _pick(trk_id, "Ground037")
        rck_maps = _pick(rck_id, "Rock020")
        for_maps = _pick(for_id, "Ground037")
        mdw_maps = _pick(mdw_id, "Grass001")
        snw_maps = _pick("Snow006", "Gravel023")
        map_sig_maps = _pick(sig_id, sig_default) if sig_id else sig_maps

        bridge_fn = os.path.basename(spec["bridge_asset"])
        trees_res = []
        for tp in spec.get("trees_mid", []):
            trees_res.append(f"res://assets/environment/vegetation/{os.path.basename(tp)}")

        td_path = os.path.join(sd, "track_data.json")
        td_meta = {}
        if os.path.exists(td_path):
            with open(td_path, "r", encoding="utf-8") as f:
                td_meta = json.load(f)

        def _p26(pid: str) -> Dict[str, str]:
            d = os.path.join(GODOT_ROOT, "assets", "textures", "pbr_2026", pid)
            out: Dict[str, str] = {}
            for k, suf in (("albedo", "Color.png"), ("normal", "NormalGL.png"), ("roughness", "Roughness.png")):
                fp = os.path.join(d, f"{pid}_1K_{suf}")
                if os.path.exists(fp):
                    out[k] = f"res://assets/textures/pbr_2026/{pid}/{pid}_1K_{suf}"
            return out

        p26_mud = _p26("brown_mud_02")
        p26_mud_rock = _p26("brown_mud_rocks_01")
        p26_gravel = _p26("aerial_ground_rock")
        p26_forest = _p26("forest_floor")
        p26_cliff = _p26("cliff_side")
        p26_lichen = _p26("lichen_rock")

        use_mud = p26_mud if p26_mud.get("albedo") else mud_maps
        use_forest_alb = p26_forest.get("albedo", for_maps.get("albedo", ""))
        use_rock_alb = (p26_cliff if map_id in ("MAP-ARG-01", "MAP-IND-04", "MAP-ITA-05") else p26_lichen).get("albedo", rck_maps.get("albedo", ""))
        use_rock_nrm = (p26_cliff if map_id in ("MAP-ARG-01", "MAP-IND-04", "MAP-ITA-05") else p26_lichen).get("normal", rck_maps.get("normal", ""))
        use_sig_alb = p26_gravel.get("albedo", map_sig_maps.get("albedo", rck_maps.get("albedo", "")))
        if map_id == "MAP-BGD-02" and p26_mud_rock.get("albedo"):
            use_mud = p26_mud_rock

        catalog[map_id] = {
            "id": map_id,
            "slug": slug,
            "name": spec["name"],
            "country": spec["country"],
            "discipline": spec.get("discipline", "Downhill Race"),
            "difficulty": spec.get("difficulty", "MEDIUM"),
            "target_gold_sec": float(spec.get("target_gold_sec", 145.0)),
            "track_length_3d_m": float(td_meta.get("track_length_3d_m", spec.get("target_length_m", 3500.0))),
            "elevation_drop_m": float(td_meta.get("elevation_drop_m", spec.get("elevation_drop_m", 550.0))),
            "total_turn_deg": float(td_meta.get("total_turn_deg", 0.0)),
            "glb_res": f"res://assets/maps/{slug}/{slug}_terrain_and_track.glb",
            "track_data_res": f"res://assets/maps/{slug}/track_data.json",
            "bridge_res": f"res://assets/props/bridges/{bridge_fn}",
            "trees_res": trees_res,
            "track_tint": list(trk_tint),
            "water_color": list(spec.get("water_color", (0.09, 0.30, 0.38))),
            "tile_scale": 44.0,
            "macro_blend": 0.28,
            "textures": {
                "splatmap_1": f"res://assets/maps/{slug}/textures/splatmap_rgba.png",
                "splatmap_2": f"res://assets/maps/{slug}/textures/splatmap2_rgba.png",
                "macro_albedo": f"res://assets/maps/{slug}/textures/map_albedo_2k.png",
                "track_albedo": trk_maps.get("albedo", ""),
                "track_normal": trk_maps.get("normal", ""),
                "rock_albedo": use_rock_alb,
                "rock_normal": use_rock_nrm,
                "forest_albedo": use_forest_alb,
                "meadow_albedo": mdw_maps.get("albedo", ""),
                "meadow_normal": mdw_maps.get("normal", ""),
                "snow_albedo": snw_maps.get("albedo", ""),
                "snow_normal": snw_maps.get("normal", ""),
                "signature_albedo": use_sig_alb,
                "mud_albedo": use_mud.get("albedo", trk_maps.get("albedo", "")),
                "mud_normal": use_mud.get("normal", trk_maps.get("normal", "")),
                "mud_roughness": use_mud.get("roughness", ""),
            },
        }
        m_count += 1

    cat_path = os.path.join(dst_assets, "maps", "map_catalog.json")
    os.makedirs(os.path.dirname(cat_path), exist_ok=True)
    with open(cat_path, "w", encoding="utf-8") as f:
        json.dump(catalog, f, indent=2)

    print(f"[STAGED] chars={c_count} GLBs, bikes={b_count} GLBs, env/props={env_count} GLBs, maps={m_count}, pbr_packs={len(staged_pbr)}")
    print(f"[CATALOG] {cat_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
