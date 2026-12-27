"""Download 8 additional free CC0 AmbientCG 2K-PNG PBR texture packs for Downhill Racing 2027 V2.

Logical roles mapped into `_extra_packs_manifest.json`:
  - metal_steel    : brushed stainless steel (bike rotors, chain, hardware)
  - metal_alum     : machined / anodized aluminum (CNC crowns, bolts, helmet vents)
  - metal_dark     : dark worn gunmetal / forged alloy (stems, cranks, hubs, calipers)
  - mud_wet        : wet dark mud (road puddles, wet trail soil, terrain wetness)
  - dirt_damp      : damp rutted trail dirt
  - gravel_wet     : coarse wet gravel / scree
  - rock_mossy     : mossy damp mountain cliff rock
  - fabric_ripstop : technical weave / ripstop fabric (jersey/trousers micro-weave)
"""

from __future__ import annotations

import io
import json
import os
import sys
import urllib.parse
import urllib.request
import zipfile
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image

PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
MANIFEST_PATH = os.path.join(PBR_ROOT, "_extra_packs_manifest.json")

USER_AGENT = "DownhillRacing2027AssetPipeline/2.0 (CC0 AmbientCG Downloader)"

ROLE_SPECS: List[Dict[str, object]] = [
    {"role": "metal_steel", "preferred": ["Metal032", "Metal034", "Metal009", "Metal029"], "query": "brushed metal"},
    {"role": "metal_alum", "preferred": ["Metal038", "Metal012", "Metal007", "Metal027"], "query": "aluminum metal"},
    {"role": "metal_dark", "preferred": ["Metal009", "Metal046B", "Metal049A", "Metal022"], "query": "dark metal"},
    {"role": "mud_wet", "preferred": ["Ground059", "Ground055", "Mud002", "Ground080"], "query": "wet mud"},
    {"role": "dirt_damp", "preferred": ["Ground068", "Ground067", "Ground025", "Ground026"], "query": "dirt mud"},
    {"role": "gravel_wet", "preferred": ["Gravel023", "Gravel022", "Gravel024", "Gravel015"], "query": "gravel"},
    {"role": "rock_mossy", "preferred": ["Rock037", "Rock031", "Moss002", "Rock051"], "query": "mossy rock"},
    {"role": "fabric_ripstop", "preferred": ["Fabric051", "Fabric030", "Fabric026", "Fabric061"], "query": "fabric weave"},
]


def http_get_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def find_2k_png_url(asset_info: dict) -> Optional[Tuple[str, str]]:
    aid = asset_info.get("assetId", "")
    cats = asset_info.get("downloadFolders", {}).get("default", {}).get("downloadFiletypeCategories", {})
    zip_list = cats.get("zip", {}).get("downloads", [])
    for entry in zip_list:
        attr = str(entry.get("attribute", "")).upper()
        if attr == "2K-PNG":
            url = entry.get("fullDownloadPath") or entry.get("downloadLink")
            if url:
                return aid, url
    return None


def validate_pack(folder: str, prefix: str) -> Dict[str, object]:
    required = {
        "color": f"{prefix}_2K-PNG_Color.png",
        "normal_gl": f"{prefix}_2K-PNG_NormalGL.png",
        "roughness": f"{prefix}_2K-PNG_Roughness.png",
    }
    paths = {}
    missing = []
    for k, fn in required.items():
        fp = os.path.join(folder, fn)
        if os.path.exists(fp):
            paths[k] = fp
        else:
            missing.append(fn)
    if missing:
        return {"ok": False, "missing": missing}

    # Verify PNG integrity + OpenGL normal green-up / mean blue > 180
    stats = {}
    for k, fp in paths.items():
        with Image.open(fp) as im:
            im.load()
            stats[k] = {"size": list(im.size), "mode": im.mode}
            if k == "normal_gl":
                arr = np.asarray(im.convert("RGB"), dtype=np.float32)
                mean_b = float(arr[:, :, 2].mean())
                stats["normal_mean_b"] = round(mean_b, 2)
                if mean_b <= 180.0:
                    return {"ok": False, "reason": f"Invalid NormalGL mean B={mean_b:.1f}", "stats": stats}
    return {"ok": True, "paths": paths, "stats": stats}


def download_and_extract(aid: str, url: str, target_dir: str) -> None:
    print(f"  Downloading {aid} from {url} ...")
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=120) as resp:
        blob = resp.read()
    os.makedirs(target_dir, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(blob)) as zf:
        zf.extractall(target_dir)


def resolve_candidate_ids(preferred: List[str], query: str, already_used: set[str]) -> List[Tuple[str, str]]:
    candidates: List[Tuple[str, str]] = []
    seen = set()

    # 1. Try exact preferred IDs first
    for pid in preferred:
        if pid in already_used or pid in seen:
            continue
        url = f"https://ambientcg.com/api/v2/full_json?id={urllib.parse.quote(pid)}&include=downloadData"
        try:
            data = http_get_json(url)
            for asset in data.get("foundAssets", []):
                found = find_2k_png_url(asset)
                if found and found[0] not in already_used and found[0] not in seen:
                    candidates.append(found)
                    seen.add(found[0])
        except Exception as exc:
            print(f"  [warn] API lookup failed for {pid}: {exc}")

    # 2. Search fallback
    if len(candidates) < 2:
        q_url = f"https://ambientcg.com/api/v2/full_json?q={urllib.parse.quote(query)}&type=Material&limit=12&include=downloadData"
        try:
            data = http_get_json(q_url)
            for asset in data.get("foundAssets", []):
                found = find_2k_png_url(asset)
                if found and found[0] not in already_used and found[0] not in seen:
                    candidates.append(found)
                    seen.add(found[0])
        except Exception as exc:
            print(f"  [warn] API search failed for '{query}': {exc}")

    return candidates


def main() -> int:
    os.makedirs(PBR_ROOT, exist_ok=True)
    existing_dirs = {
        d for d in os.listdir(PBR_ROOT)
        if os.path.isdir(os.path.join(PBR_ROOT, d)) and not d.startswith("_")
    }

    manifest: Dict[str, Dict[str, object]] = {}
    if os.path.exists(MANIFEST_PATH):
        try:
            with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
                manifest = json.load(f)
        except Exception:
            manifest = {}

    used_ids: set[str] = set()
    # Keep already valid roles from prior runs
    for role_spec in ROLE_SPECS:
        role = str(role_spec["role"])
        prev = manifest.get(role)
        if prev and isinstance(prev, dict):
            folder = prev.get("folder", "")
            prefix = prev.get("prefix", "")
            if folder and prefix and os.path.isdir(folder):
                val = validate_pack(folder, prefix)
                if val.get("ok"):
                    used_ids.add(prefix)
                    print(f"[SKIP OK] {role} -> {prefix} (already validated)")
                    continue
        manifest.pop(role, None)

    for role_spec in ROLE_SPECS:
        role = str(role_spec["role"])
        if role in manifest:
            continue

        print(f"\n[ROLE] {role}")
        # Check if any preferred ID is already downloaded on disk (and unused by another role)
        satisfied = False
        for pid in role_spec["preferred"]:
            if pid in used_ids:
                continue
            cand_dir = os.path.join(PBR_ROOT, pid)
            if pid in existing_dirs and os.path.isdir(cand_dir):
                val = validate_pack(cand_dir, pid)
                if val.get("ok"):
                    manifest[role] = {
                        "role": role,
                        "prefix": pid,
                        "folder": cand_dir,
                        "source": "AmbientCG CC0 (existing)",
                        "normal_mean_b": val["stats"]["normal_mean_b"],
                        "color_path": val["paths"]["color"],
                        "normal_gl_path": val["paths"]["normal_gl"],
                        "roughness_path": val["paths"]["roughness"],
                    }
                    used_ids.add(pid)
                    print(f"  [REUSED] {role} -> {pid}")
                    satisfied = True
                    break

        if satisfied:
            continue

        # Query AmbientCG API and download first valid pack that has Color + NormalGL + Roughness
        cands = resolve_candidate_ids(list(role_spec["preferred"]), str(role_spec["query"]), used_ids)
        for aid, dl_url in cands:
            target_dir = os.path.join(PBR_ROOT, aid)
            try:
                if not (os.path.isdir(target_dir) and validate_pack(target_dir, aid).get("ok")):
                    download_and_extract(aid, dl_url, target_dir)
                val = validate_pack(target_dir, aid)
                if val.get("ok"):
                    manifest[role] = {
                        "role": role,
                        "prefix": aid,
                        "folder": target_dir,
                        "source": f"AmbientCG CC0 ({dl_url})",
                        "normal_mean_b": val["stats"]["normal_mean_b"],
                        "color_path": val["paths"]["color"],
                        "normal_gl_path": val["paths"]["normal_gl"],
                        "roughness_path": val["paths"]["roughness"],
                    }
                    used_ids.add(aid)
                    existing_dirs.add(aid)
                    print(f"  [OK] {role} -> {aid} (NormalGL mean B={val['stats']['normal_mean_b']})")
                    satisfied = True
                    break
                else:
                    print(f"  [warn] {aid} failed validation: {val}")
            except Exception as exc:
                print(f"  [warn] Download/extract failed for {aid}: {exc}")

        if not satisfied:
            print(f"  [ERROR] Could not resolve valid 2K-PNG pack for role: {role}")

    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    print(f"\n=== Summary: {len(manifest)}/{len(ROLE_SPECS)} roles ready in {MANIFEST_PATH} ===")
    for role, info in manifest.items():
        print(f"  {role:16s} -> {info['prefix']:12s}  normal_B={info['normal_mean_b']}")
    return 0 if len(manifest) == len(ROLE_SPECS) else 1


if __name__ == "__main__":
    raise SystemExit(main())
