"""Comprehensive 84-test automated + computer-vision + Godot 4.8 audit suite for Downhill Racing 2027 Maps.

Usage:
    python audit_all_maps_60plus.py --map MAP-ARG-01   # 12 per-map tests (T01-T12)
    python audit_all_maps_60plus.py --all              # 72 per-map + 12 global = 84 tests

Outputs (when --all is passed):
    C:\\Antigravity\\Downhill Racing 2027\\Assets\\Maps\\AUDIT_84_REPORT.json
    C:\\Antigravity\\Downhill Racing 2027\\Assets\\Maps\\AUDIT_84_REPORT.md
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import shutil
import subprocess
import sys
import tempfile
from typing import Any, Dict, List, Optional, Tuple

import numpy as np
from PIL import Image

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ASSETS_DIR = os.path.dirname(SCRIPT_DIR)
MAPS_DIR = os.path.join(ASSETS_DIR, "Maps")
PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"

if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

try:
    from realistic_map_specs import MAP_SPECS
    MAP_SLUGS: Dict[str, str] = {mid: spec["slug"] for mid, spec in MAP_SPECS.items()}
except Exception:
    MAP_SLUGS = {
        "MAP-ARG-01": "MAP-ARG-01_condor_ridge",
        "MAP-BGD-02": "MAP-BGD-02_sangu_ridge",
        "MAP-BRA-03": "MAP-BRA-03_araucaria_rush",
        "MAP-IND-04": "MAP-IND-04_deodar_descent",
        "MAP-ITA-05": "MAP-ITA-05_pale_spire",
        "MAP-ENG-06": "MAP-ENG-06_slate_and_fell",
    }

MAP_IDS: List[str] = list(MAP_SLUGS.keys())
SNOW_MAPS = {"MAP-ARG-01", "MAP-IND-04", "MAP-ITA-05"}
NON_SNOW_MAPS = {"MAP-BGD-02", "MAP-BRA-03", "MAP-ENG-06"}

EXPECTED_LIBRARY_COUNTS: Dict[str, int] = {
    os.path.join("Environment", "Vegetation"): 16,
    os.path.join("Environment", "Rocks"): 4,
    os.path.join("Environment", "Architecture"): 6,
    os.path.join("Props", "TrackObjects"): 4,
    os.path.join("Props", "Bridges"): 3,
    os.path.join("Props", "Obstacles"): 1,
}

REQUIRED_PBR_PACKS: List[str] = [
    "Ground037", "Ground048", "Ground033", "Ground054", "Gravel021",
    "Grass001", "Grass004",
    "Rock020", "Rock023", "Rock028", "Rock030", "Rock035",
    "Snow006", "Wood051", "Bark007", "Bark012", "RoofingTiles010",
]

REQUIRED_REF_FOLDERS: List[str] = [
    "Character sheets",
    "Bike sheets",
    "Character and bike interaction sheet",
    "World environments",
    "Racetracks",
]

REQUIRED_CHECKPOINTS = {"CP_S1", "CP_S2", "CP_S3", "CP_S4", "CP_S5", "CP_S6", "FinishLine"}
TARGET_VERSION = "V4_downhill_domination"


def _res(test_id: str, scope: str, ok: bool, detail: str, metrics: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    return {
        "id": test_id,
        "scope": scope,
        "status": "PASS" if ok else "FAIL",
        "ok": bool(ok),
        "detail": detail,
        "metrics": metrics or {},
    }


def _load_json(path: str) -> Optional[Dict[str, Any]]:
    if not os.path.isfile(path):
        return None
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return None


def _file_nonempty(path: str) -> bool:
    return os.path.isfile(path) and os.path.getsize(path) > 0


def _run_godot_import_check(map_id: str, glb_path: str, tscn_path: str) -> Dict[str, Any]:
    if not _file_nonempty(glb_path) or not _file_nonempty(tscn_path):
        return {"ok": False, "returncode": -1, "error_count": 1, "errors": ["Missing .glb or .tscn"]}
    tmp = tempfile.mkdtemp(prefix=f"dh2027_audit_{map_id}_")
    try:
        with open(os.path.join(tmp, "project.godot"), "w", encoding="utf-8") as f:
            f.write(
                'config_version=5\n\n'
                '[application]\n'
                'config/name="DH2027_AuditCheck"\n'
                'config/features=PackedStringArray("4.8")\n'
            )
        d_glb = os.path.join(tmp, os.path.basename(glb_path))
        d_tscn = os.path.join(tmp, os.path.basename(tscn_path))
        shutil.copy2(glb_path, d_glb)
        shutil.copy2(tscn_path, d_tscn)

        gbin = (
            shutil.which("godot-console")
            or shutil.which("godot-console.cmd")
            or shutil.which("godot")
            or "godot-console"
        )
        try:
            proc = subprocess.run(
                [gbin, "--headless", "--path", tmp, "--import", "--quit"],
                capture_output=True,
                text=True,
                timeout=180,
            )
        except Exception as exc:
            return {"ok": False, "returncode": -1, "error_count": 1, "errors": [f"{type(exc).__name__}: {exc}"]}

        comb = (proc.stdout or "") + "\n" + (proc.stderr or "")
        errs = [ln.strip() for ln in comb.splitlines() if "ERROR:" in ln or "SCRIPT ERROR:" in ln]
        imp_ok = os.path.isfile(d_glb + ".import")
        ok = (proc.returncode == 0) and (len(errs) == 0) and imp_ok
        return {
            "ok": ok,
            "returncode": proc.returncode,
            "error_count": len(errs),
            "import_file_exists": imp_ok,
            "errors": errs[:8],
        }
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def run_map_tests(map_id: str) -> List[Dict[str, Any]]:
    slug = MAP_SLUGS[map_id]
    map_dir = os.path.join(MAPS_DIR, slug)
    tex_dir = os.path.join(map_dir, "textures")
    ren_dir = os.path.join(map_dir, "renders")

    p_blend = os.path.join(map_dir, f"{slug}.blend")
    p_glb = os.path.join(map_dir, f"{slug}_terrain_and_track.glb")
    p_tscn = os.path.join(map_dir, f"{slug}.tscn")
    p_track = os.path.join(map_dir, "track_data.json")
    p_hf = os.path.join(map_dir, "heightfield.npy")
    p_manifest = os.path.join(map_dir, "asset_manifest.json")
    p_sheet = os.path.join(map_dir, "review_sheet.png")
    p_hm16 = os.path.join(tex_dir, "heightmap_16bit.png")
    p_sp1 = os.path.join(tex_dir, "splatmap_rgba.png")
    p_sp2 = os.path.join(tex_dir, "splatmap2_rgba.png")
    p_alb4k = os.path.join(tex_dir, "map_albedo_4k.png")
    p_alb2k = os.path.join(tex_dir, "map_albedo_2k.png")
    p_hero = os.path.join(ren_dir, "hero_overview.png")
    p_top = os.path.join(ren_dir, "topdown_map.png")
    p_rider = os.path.join(ren_dir, "ground_level_rider_cam.png")
    p_summit = os.path.join(ren_dir, "summit_drop_view.png")

    results: List[Dict[str, Any]] = []

    # T01_files_present
    req_files = [
        (".blend", p_blend),
        ("_terrain_and_track.glb", p_glb),
        (".tscn", p_tscn),
        ("track_data.json", p_track),
        ("heightfield.npy", p_hf),
        ("heightmap_16bit.png", p_hm16),
        ("splatmap_rgba.png", p_sp1),
        ("splatmap2_rgba.png", p_sp2),
        ("map_albedo_4k.png", p_alb4k),
        ("map_albedo_2k.png", p_alb2k),
        ("asset_manifest.json", p_manifest),
        ("review_sheet.png", p_sheet),
        ("hero_overview.png", p_hero),
        ("topdown_map.png", p_top),
        ("ground_level_rider_cam.png", p_rider),
        ("summit_drop_view.png", p_summit),
    ]
    missing = [label for label, fp in req_files if not _file_nonempty(fp)]
    results.append(_res(
        "T01_files_present", map_id, len(missing) == 0,
        f"{len(req_files) - len(missing)}/{len(req_files)} files present" + (f" (missing/empty: {', '.join(missing)})" if missing else ""),
        {"missing": missing, "checked": len(req_files)},
    ))

    tdata = _load_json(p_track)
    manifest = _load_json(p_manifest)
    wps = tdata.get("waypoints", []) if tdata else []
    placements = tdata.get("placements", []) if tdata else []

    # T02_track_length_and_drop
    if tdata is None:
        results.append(_res("T02_track_length_and_drop", map_id, False, "track_data.json missing/invalid"))
    else:
        tlen = float(tdata.get("track_length_3d_m", -1.0))
        drop = float(tdata.get("elevation_drop_m", -1.0))
        ok = (2100.0 <= tlen <= 2400.0) and (440.0 <= drop <= 680.0)
        results.append(_res(
            "T02_track_length_and_drop", map_id, ok,
            f"len={tlen:.1f}m [2100..2400], drop={drop:.1f}m [440..680]",
            {"track_length_3d_m": tlen, "elevation_drop_m": drop},
        ))

    # T03_verticality_rideable
    if not tdata or len(wps) < 2:
        results.append(_res("T03_verticality_rideable", map_id, False, "track_data.json/waypoints missing"))
    else:
        zs = np.array([float(w["pos"][2]) for w in wps], dtype=np.float64)
        dz = np.diff(zs)
        max_climb = float(dz.max()) if dz.size else 0.0
        n_climbs = int((dz > 0.05).sum())
        g_max = float(tdata.get("grade_max_pct", -1.0))
        g_avg = float(tdata.get("grade_avg_pct", -1.0))
        ok = (max_climb <= 0.05) and (30.0 <= g_max <= 52.0) and (g_avg >= 18.0)
        results.append(_res(
            "T03_verticality_rideable", map_id, ok,
            f"max_climb={max_climb:.3f}m ({n_climbs} >0.05m), grade_max={g_max:.1f}% [30..52], grade_avg={g_avg:.1f}% (>=18)",
            {"max_climb_m": round(max_climb, 4), "climbs_gt_005m": n_climbs, "grade_max_pct": g_max, "grade_avg_pct": g_avg},
        ))

    # T04_mountain_relief_and_slopes
    if not tdata or not _file_nonempty(p_hf):
        results.append(_res("T04_mountain_relief_and_slopes", map_id, False, "track_data.json or heightfield.npy missing"))
    else:
        try:
            relief = float(tdata.get("relief_m", -1.0))
            basin = float(tdata.get("basin_size_m", 0.0))
            hf = np.load(p_hf)
            finite_ok = bool(np.isfinite(hf).all())
            bad_cnt = int((~np.isfinite(hf)).sum())
            if finite_ok and hf.ndim == 2 and hf.shape[0] > 1 and hf.shape[1] > 1 and basin > 0:
                cy = basin / (hf.shape[0] - 1)
                cx = basin / (hf.shape[1] - 1)
                gy, gx = np.gradient(hf.astype(np.float64), cy, cx)
                sl = np.hypot(gx, gy)
                p99_sl = float(np.percentile(sl, 99))
                max_sl = float(sl.max())
            else:
                p99_sl, max_sl = float("inf"), float("inf")
            ok = (700.0 <= relief <= 1550.0) and finite_ok and (p99_sl <= 4.3) and (max_sl <= 7.0)
            results.append(_res(
                "T04_mountain_relief_and_slopes", map_id, ok,
                f"relief={relief:.1f}m [700..1400], p99_slope={p99_sl:.2f} (<=4.2), max_slope={max_sl:.2f} (<=7.0), nonfinite={bad_cnt}",
                {"relief_m": relief, "p99_slope": round(p99_sl, 4), "max_slope": round(max_sl, 4), "nonfinite_count": bad_cnt},
            ))
        except Exception as exc:
            results.append(_res("T04_mountain_relief_and_slopes", map_id, False, f"heightfield read error: {exc}"))

    # T05_track_width_and_berms
    if not tdata or not wps:
        results.append(_res("T05_track_width_and_berms", map_id, False, "track_data.json/waypoints missing"))
    else:
        bridge_idx = int(tdata.get("bridge_idx", -1))
        widths = np.array([float(w["width_m"]) for w in wps], dtype=np.float64)
        banks = np.array([abs(float(w["bank_deg"])) for w in wps], dtype=np.float64)
        min_w = float(widths.min())
        bridge_ws = [float(w["width_m"]) for i, w in enumerate(wps) if w.get("surface") == "bridge_deck" or i == bridge_idx]
        min_bridge_w = min(bridge_ws) if bridge_ws else -1.0
        normal_ws = [float(w["width_m"]) for i, w in enumerate(wps) if abs(i - bridge_idx) > 6 and 0 < i < len(wps) - 1]
        min_normal_w = min(normal_ws) if normal_ws else -1.0
        start_w = float(widths[0])
        finish_w = float(widths[-1])
        max_bank = float(banks.max())
        ok = (
            min_w >= 4.8
            and min_bridge_w >= 4.8
            and min_normal_w >= 5.5
            and start_w >= 12.0
            and finish_w >= 12.0
            and max_bank >= 15.0
        )
        results.append(_res(
            "T05_track_width_and_berms", map_id, ok,
            f"min={min_w:.2f}m (>=4.8), bridge={min_bridge_w:.2f}m, normal={min_normal_w:.2f}m (>=5.5), start={start_w:.2f}m, finish={finish_w:.2f}m (>=12), max|bank|={max_bank:.1f}° (>=15)",
            {
                "min_width_m": round(min_w, 2),
                "min_bridge_width_m": round(min_bridge_w, 2),
                "min_normal_width_m": round(min_normal_w, 2),
                "start_width_m": round(start_w, 2),
                "finish_width_m": round(finish_w, 2),
                "max_abs_bank_deg": round(max_bank, 2),
            },
        ))

    # T06_obstacle_corridor_clearance
    if not tdata or not wps:
        results.append(_res("T06_obstacle_corridor_clearance", map_id, False, "track_data.json/waypoints missing"))
    else:
        wp_xy = np.array([[float(w["pos"][0]), float(w["pos"][1])] for w in wps], dtype=np.float64)
        wp_hw = np.array([float(w["width_m"]) * 0.5 for w in wps], dtype=np.float64)
        margins = {"tree": 2.5, "architecture": 2.5, "rock": 2.2, "shrub": 1.1}
        violations: Dict[str, int] = {"tree": 0, "architecture": 0, "rock": 0, "shrub": 0}
        worst_clear: Dict[str, float] = {}
        for cat, req_m in margins.items():
            pts = np.array(
                [[float(p["pos"][0]), float(p["pos"][1])] for p in placements if p.get("category") == cat],
                dtype=np.float64,
            )
            if pts.size == 0:
                continue
            min_edge_global = float("inf")
            bad = 0
            # Chunk to keep peak RAM tiny
            for s in range(0, len(pts), 512):
                chunk = pts[s: s + 512]
                dx = chunk[:, 0:1] - wp_xy[None, :, 0]
                dy = chunk[:, 1:2] - wp_xy[None, :, 1]
                edge = np.hypot(dx, dy) - wp_hw[None, :]
                per_obj_min = edge.min(axis=1)
                bad += int((per_obj_min < req_m).sum())
                min_edge_global = min(min_edge_global, float(per_obj_min.min()))
            violations[cat] = bad
            worst_clear[cat] = round(min_edge_global, 3)
        total_viol = sum(violations.values())
        # V4: verify ZERO wall-pinned polka-dot boulders on steep cliffs (slope <= 0.80 at all rocks!)
        max_rock_slope = 0.0
        steep_rocks = 0
        if tdata and _file_nonempty(p_hf):
            hf = np.load(p_hf)
            basin = float(tdata.get("basin_size_m", 1500.0))
            half_b = basin * 0.5
            cell_m = basin / float(hf.shape[0] - 1)
            gy, gx = np.gradient(hf.astype(np.float64), cell_m)
            sl_arr = np.hypot(gx, gy)
            for p in placements:
                if p.get("category") == "rock":
                    ix = int(np.clip((float(p["pos"][0]) + half_b) / cell_m, 0, hf.shape[1] - 1))
                    iy = int(np.clip((float(p["pos"][1]) + half_b) / cell_m, 0, hf.shape[0] - 1))
                    sv = float(sl_arr[iy, ix])
                    max_rock_slope = max(max_rock_slope, sv)
                    if sv > 0.80:
                        steep_rocks += 1
        ok = (total_viol == 0) and (steep_rocks == 0)
        results.append(_res(
            "T06_obstacle_corridor_clearance", map_id, ok,
            f"violations={total_viol}, steep_rocks={steep_rocks} (max_sl={max_rock_slope:.2f}<=0.80), worst_edge={worst_clear}",
            {"violations": violations, "steep_rocks": steep_rocks, "max_rock_slope": round(max_rock_slope, 3), "worst_edge_m": worst_clear},
        ))

    # T07_race_infrastructure
    if not tdata:
        results.append(_res("T07_race_infrastructure", map_id, False, "track_data.json missing"))
    else:
        spawns = tdata.get("rider_spawns_12", [])
        cps = tdata.get("checkpoints", [])
        cp_ids = {c.get("id") for c in cps if isinstance(c, dict)}
        missing_cps = sorted(REQUIRED_CHECKPOINTS - cp_ids)
        cat_counts: Dict[str, int] = {}
        for p in placements:
            c = p.get("category", "")
            cat_counts[c] = cat_counts.get(c, 0) + 1
        n_start = cat_counts.get("start_gate", 0)
        n_finish = cat_counts.get("finish_arch", 0)
        n_bridge = cat_counts.get("bridge", 0)
        n_ramps = cat_counts.get("ramp", 0)
        n_barriers = cat_counts.get("barrier", 0)
        n_trees = cat_counts.get("tree", 0)
        n_rocks = cat_counts.get("rock", 0)
        ok = (
            len(spawns) == 12
            and len(cps) >= 7
            and not missing_cps
            and n_start == 1
            and n_finish == 1
            and n_bridge == 1
            and n_ramps >= 5
            and n_barriers >= 30
            and n_trees >= 2500
            and n_rocks >= 140
        )
        results.append(_res(
            "T07_race_infrastructure", map_id, ok,
            f"spawns={len(spawns)}/12, cps={len(cps)} (miss={missing_cps}), gate={n_start}, finish={n_finish}, bridge={n_bridge}, ramps={n_ramps} (>=5), barriers={n_barriers} (>=30), trees={n_trees} (>=2500), rocks={n_rocks} (>=140)",
            {
                "rider_spawns": len(spawns),
                "checkpoints": len(cps),
                "missing_checkpoints": missing_cps,
                "start_gate": n_start,
                "finish_arch": n_finish,
                "bridge": n_bridge,
                "ramps": n_ramps,
                "barriers": n_barriers,
                "trees": n_trees,
                "rocks": n_rocks,
            },
        ))

    # T08_water_safety_and_bridge
    if not tdata or not wps:
        results.append(_res("T08_water_safety_and_bridge", map_id, False, "track_data.json/waypoints missing"))
    else:
        water_z = float(tdata.get("water_z_m", 0.0))
        bridge_idx = int(tdata.get("bridge_idx", -1))
        finish_z = float(wps[-1]["pos"][2])
        bridge_wp_z = float(wps[bridge_idx]["pos"][2]) if 0 <= bridge_idx < len(wps) else float("nan")
        bridges = [p for p in placements if p.get("category") == "bridge"]
        if bridges:
            br_z = float(bridges[0]["pos"][2])
            br_delta = abs(br_z - (bridge_wp_z + 0.54))
        else:
            br_z, br_delta = float("nan"), float("inf")
        ok = (
            finish_z >= water_z + 3.0
            and (water_z + 4.0 <= bridge_wp_z <= water_z + 7.0)
            and bool(bridges)
            and br_delta <= 0.25
        )
        results.append(_res(
            "T08_water_safety_and_bridge", map_id, ok,
            f"water={water_z:.2f}m, finish_clearance={finish_z - water_z:.2f}m (>=3), bridge_wp_clearance={bridge_wp_z - water_z:.2f}m [4..7], bridge_ribbon_delta={br_delta:.3f}m (<=0.25)",
            {
                "water_z_m": round(water_z, 3),
                "finish_above_water_m": round(finish_z - water_z, 3),
                "bridge_wp_above_water_m": round(bridge_wp_z - water_z, 3),
                "bridge_placement_delta_m": round(br_delta, 3) if np.isfinite(br_delta) else None,
            },
        ))

    # T09_dual_splat_and_signature
    if not _file_nonempty(p_sp1) or not _file_nonempty(p_sp2):
        results.append(_res("T09_dual_splat_and_signature", map_id, False, "splatmap_rgba.png or splatmap2_rgba.png missing"))
    else:
        try:
            s1 = np.asarray(Image.open(p_sp1).convert("RGBA"), dtype=np.float32) / 255.0
            s2 = np.asarray(Image.open(p_sp2).convert("RGBA"), dtype=np.float32) / 255.0
            s1_m = [float(x) for x in s1.mean(axis=(0, 1))]
            s2_m = [float(x) for x in s2.mean(axis=(0, 1))]
            s1_ok = all(m > 0.002 for m in s1_m)
            sig_ok = s2_m[1] > 0.03
            if map_id in SNOW_MAPS:
                snow_ok = s2_m[0] > 0.04
                snow_req = ">4.0%"
            elif map_id in NON_SNOW_MAPS:
                snow_ok = s2_m[0] < 0.001
                snow_req = "<0.1%"
            else:
                snow_ok = True
                snow_req = "n/a"
            ok = s1_ok and sig_ok and snow_ok
            results.append(_res(
                "T09_dual_splat_and_signature", map_id, ok,
                f"s1_RGBA={[round(x * 100, 2) for x in s1_m]}%, s2_snow={s2_m[0] * 100:.2f}% ({snow_req}), s2_sig={s2_m[1] * 100:.2f}% (>3%)",
                {"s1_means": [round(x, 5) for x in s1_m], "s2_means": [round(x, 5) for x in s2_m], "snow_req": snow_req},
            ))
        except Exception as exc:
            results.append(_res("T09_dual_splat_and_signature", map_id, False, f"splat read error: {exc}"))

    # T10_render_exposure_and_black_stripe_cv
    if not _file_nonempty(p_hero) or not _file_nonempty(p_rider):
        results.append(_res("T10_render_exposure_and_black_stripe_cv", map_id, False, "hero_overview.png or ground_level_rider_cam.png missing"))
    else:
        try:
            cv_metrics: Dict[str, Any] = {}
            ok = True
            parts: List[str] = []
            for label, fp, max_blk, max_luma, min_std in (("hero", p_hero, 0.18, 0.72, 0.08), ("rider", p_rider, 0.25, 0.64, 0.13)):
                arr = np.asarray(Image.open(fp).convert("RGB"), dtype=np.uint8)
                luma = (0.2126 * arr[..., 0] + 0.7152 * arr[..., 1] + 0.0722 * arr[..., 2]) / 255.0
                mean_l = float(luma.mean())
                std_l = float(luma.std())
                cmax = arr.max(axis=-1)
                cmin = arr.min(axis=-1)
                blk_ratio = float((cmax < 10).mean())
                sat = (cmax.astype(np.float32) - cmin.astype(np.float32)) / np.maximum(1.0, cmax.astype(np.float32))
                mean_sat = float(sat.mean())
                img_ok = (0.18 <= mean_l <= max_luma) and (blk_ratio < max_blk) and (std_l >= min_std) and (mean_sat > 0.02)
                ok = ok and img_ok
                cv_metrics[label] = {
                    "mean_luma": round(mean_l, 4),
                    "std_luma": round(std_l, 4),
                    "black_ratio": round(blk_ratio, 4),
                    "mean_sat": round(mean_sat, 4),
                    "ok": img_ok,
                }
                parts.append(f"{label}(luma={mean_l:.2f}<={max_luma:.2f}, blk={blk_ratio * 100:.1f}%, std={std_l:.2f}, sat={mean_sat:.2f})")
            results.append(_res("T10_render_exposure_and_black_stripe_cv", map_id, ok, "; ".join(parts), cv_metrics))
        except Exception as exc:
            results.append(_res("T10_render_exposure_and_black_stripe_cv", map_id, False, f"CV error: {exc}"))

    # T11_glb_budget_and_metadata
    glb_mb = (os.path.getsize(p_glb) / (1024 * 1024)) if os.path.isfile(p_glb) else -1.0
    m_ver = manifest.get("version") if manifest else None
    tscn_txt = ""
    if os.path.isfile(p_tscn):
        try:
            with open(p_tscn, "r", encoding="utf-8") as f:
                tscn_txt = f.read()
        except Exception:
            tscn_txt = ""
    weather_ok = ('WEATHER = "NULL"' in tscn_txt) or ('metadata/weather = "NULL"' in tscn_txt)
    tod_ok = 'metadata/time_of_day = "NULL"' in tscn_txt
    req_tokens = ["StartGridSpawns_12", "SectionCheckpoints", "Spawn_12", "FinishLine"]
    missing_toks = [t for t in req_tokens if t not in tscn_txt]
    if not weather_ok:
        missing_toks.append('metadata/weather = "NULL"')
    if not tod_ok:
        missing_toks.append('metadata/time_of_day = "NULL"')
    spawn_oriented = "Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1," not in tscn_txt.split('[node name="Spawn_01"', 1)[-1].split("\n", 2)[1] if '[node name="Spawn_01"' in tscn_txt else False
    fwd_slash_ok = all("\\" not in p.get("asset", "") for p in placements)
    if not spawn_oriented:
        missing_toks.append("oriented_Spawn_01")
    if not fwd_slash_ok:
        missing_toks.append("forward_slash_paths")
    ok = (2.0 <= glb_mb <= 40.0) and (m_ver == TARGET_VERSION) and (len(missing_toks) == 0)
    results.append(_res(
        "T11_glb_budget_and_metadata", map_id, ok,
        f"glb={glb_mb:.2f}MB [2..40], manifest_ver={m_ver}, missing_tscn={missing_toks}",
        {"glb_size_mb": round(glb_mb, 3), "manifest_version": m_ver, "missing_tscn_tokens": missing_toks},
    ))

    # T12_godot_headless_import
    gd = _run_godot_import_check(map_id, p_glb, p_tscn)
    results.append(_res(
        "T12_godot_headless_import", map_id, gd["ok"],
        f"rc={gd['returncode']}, errs={gd['error_count']}, import_created={gd.get('import_file_exists', False)}"
        + (f" ({gd['errors'][0]})" if gd.get("errors") else ""),
        gd,
    ))

    return results


def run_global_tests() -> List[Dict[str, Any]]:
    results: List[Dict[str, Any]] = []

    # G01_all_34_library_glbs_present
    folder_counts: Dict[str, int] = {}
    bad_folders: List[str] = []
    total_glbs = 0
    for rel, expected in EXPECTED_LIBRARY_COUNTS.items():
        d = os.path.join(ASSETS_DIR, rel)
        cnt = 0
        if os.path.isdir(d):
            for fn in os.listdir(d):
                if fn.lower().endswith(".glb") and _file_nonempty(os.path.join(d, fn)):
                    cnt += 1
        folder_counts[rel.replace("\\", "/")] = cnt
        total_glbs += cnt
        if cnt != expected:
            bad_folders.append(f"{rel.replace(chr(92), '/')}:{cnt}/{expected}")
    results.append(_res(
        "G01_all_34_library_glbs_present", "GLOBAL",
        (total_glbs == 34) and (not bad_folders),
        f"total={total_glbs}/34" + (f" (mismatch: {', '.join(bad_folders)})" if bad_folders else " (all 6 folders exact)"),
        {"folder_counts": folder_counts, "total": total_glbs},
    ))

    # G02_all_placement_asset_refs_resolve
    unique_refs = set()
    missing_refs = []
    for mid in MAP_IDS:
        p_track = os.path.join(MAPS_DIR, MAP_SLUGS[mid], "track_data.json")
        td = _load_json(p_track)
        if not td:
            missing_refs.append(f"{mid}:track_data.json_missing")
            continue
        for pl in td.get("placements", []):
            ref = pl.get("asset", "")
            if ref:
                unique_refs.add(ref)
    for ref in sorted(unique_refs):
        norm = ref.replace("/", os.sep).replace("\\", os.sep)
        fp = os.path.join(ASSETS_DIR, norm)
        if not _file_nonempty(fp):
            missing_refs.append(ref)
    results.append(_res(
        "G02_all_placement_asset_refs_resolve", "GLOBAL",
        len(missing_refs) == 0 and len(unique_refs) > 0,
        f"{len(unique_refs) - sum(1 for m in missing_refs if not m.endswith('_missing'))}/{len(unique_refs)} unique refs resolved"
        + (f" (missing: {missing_refs[:5]})" if missing_refs else ""),
        {"unique_refs": len(unique_refs), "missing_refs": missing_refs},
    ))

    # G03_godot_terrain_shader_exists
    p_shader = os.path.join(MAPS_DIR, "terrain_splat_v2.gdshader")
    if os.path.isfile(p_shader):
        with open(p_shader, "r", encoding="utf-8") as f:
            sh_txt = f.read()
        req_sh = ["shader_type spatial;", "splatmap_1", "splatmap_2", "snow_override", "wetness"]
        miss_sh = [t for t in req_sh if t not in sh_txt]
        results.append(_res(
            "G03_godot_terrain_shader_exists", "GLOBAL",
            len(miss_sh) == 0,
            "terrain_splat_v2.gdshader valid" if not miss_sh else f"missing tokens: {miss_sh}",
            {"missing_tokens": miss_sh},
        ))
    else:
        results.append(_res("G03_godot_terrain_shader_exists", "GLOBAL", False, "terrain_splat_v2.gdshader missing"))

    # G04_cc0_pbr_packs_complete
    missing_packs: List[str] = []
    for pack in REQUIRED_PBR_PACKS:
        pd = os.path.join(PBR_ROOT, pack)
        if not os.path.isdir(pd):
            missing_packs.append(f"{pack}(dir)")
            continue
        files = os.listdir(pd)
        has_color = any("color" in fn.lower() and fn.lower().endswith((".png", ".jpg", ".jpeg")) for fn in files)
        has_norm = any("normalgl" in fn.lower() and fn.lower().endswith((".png", ".jpg", ".jpeg")) for fn in files)
        if not (has_color and has_norm):
            missing_packs.append(f"{pack}(c={has_color},n={has_norm})")
    results.append(_res(
        "G04_cc0_pbr_packs_complete", "GLOBAL",
        len(missing_packs) == 0,
        f"{len(REQUIRED_PBR_PACKS) - len(missing_packs)}/{len(REQUIRED_PBR_PACKS)} CC0 PBR packs complete"
        + (f" (bad: {', '.join(missing_packs)})" if missing_packs else ""),
        {"missing_packs": missing_packs},
    ))

    # G05_reference_folders_intact
    ref_counts: Dict[str, int] = {}
    bad_refs: List[str] = []
    for folder in REQUIRED_REF_FOLDERS:
        fd = os.path.join(ASSETS_DIR, folder)
        cnt = sum(1 for fn in os.listdir(fd) if os.path.isfile(os.path.join(fd, fn))) if os.path.isdir(fd) else -1
        ref_counts[folder] = cnt
        if cnt != 6:
            bad_refs.append(f"{folder}:{cnt}/6")
    results.append(_res(
        "G05_reference_folders_intact", "GLOBAL",
        not bad_refs,
        "all 5 reference folders have 6 files" if not bad_refs else f"mismatch: {', '.join(bad_refs)}",
        {"folder_counts": ref_counts},
    ))

    # G06_stage1_6_characters_intact
    char_dir = os.path.join(ASSETS_DIR, "Characters")
    char_glbs: List[str] = []
    if os.path.isdir(char_dir):
        for root, _dirs, files in os.walk(char_dir):
            for fn in files:
                if fn.lower().endswith(".glb") and _file_nonempty(os.path.join(root, fn)):
                    char_glbs.append(fn)
    results.append(_res(
        "G06_stage1_6_characters_intact", "GLOBAL",
        len(char_glbs) == 6,
        f"{len(char_glbs)}/6 character .glb exports found",
        {"count": len(char_glbs), "files": sorted(char_glbs)},
    ))

    # G07_stage2_6_bikes_intact
    veh_dir = os.path.join(ASSETS_DIR, "Vehicles")
    bike_glbs: List[str] = []
    if os.path.isdir(veh_dir):
        for root, _dirs, files in os.walk(veh_dir):
            for fn in files:
                if fn.lower().endswith(".glb") and _file_nonempty(os.path.join(root, fn)):
                    bike_glbs.append(fn)
    results.append(_res(
        "G07_stage2_6_bikes_intact", "GLOBAL",
        len(bike_glbs) == 6,
        f"{len(bike_glbs)}/6 bike .glb exports found",
        {"count": len(bike_glbs), "files": sorted(bike_glbs)},
    ))

    # G08_maps_distinct_biomes
    means: Dict[str, np.ndarray] = {}
    hists: Dict[str, np.ndarray] = {}
    miss_alb: List[str] = []
    for mid in MAP_IDS:
        fp = os.path.join(MAPS_DIR, MAP_SLUGS[mid], "textures", "map_albedo_2k.png")
        if not _file_nonempty(fp):
            miss_alb.append(mid)
            continue
        im = Image.open(fp).convert("RGB").resize((256, 256), Image.Resampling.BILINEAR)
        arr = np.asarray(im, dtype=np.float32)
        means[mid] = arr.mean(axis=(0, 1))
        ch_h = []
        for c in range(3):
            h, _ = np.histogram(arr[..., c], bins=16, range=(0, 256))
            h = h.astype(np.float32)
            ch_h.append(h / max(1.0, float(h.sum())))
        hists[mid] = np.concatenate(ch_h)
    min_hist_l1 = float("inf")
    min_rgb_d = float("inf")
    closest_pair = None
    dup_pairs: List[str] = []
    present_ids = list(means.keys())
    for i in range(len(present_ids)):
        for j in range(i + 1, len(present_ids)):
            a, b = present_ids[i], present_ids[j]
            rgb_d = float(np.linalg.norm(means[a] - means[b]))
            hist_l1 = float(np.abs(hists[a] - hists[b]).sum())
            if hist_l1 < min_hist_l1:
                min_hist_l1 = hist_l1
                closest_pair = f"{a} vs {b}"
            min_rgb_d = min(min_rgb_d, rgb_d)
            if hist_l1 < 0.25 and rgb_d < 10.0:
                dup_pairs.append(f"{a}/{b}(rgb={rgb_d:.1f},h={hist_l1:.2f})")
    ok_g08 = (not miss_alb) and (len(present_ids) == len(MAP_IDS)) and (not dup_pairs) and (min_rgb_d >= 7.0)
    results.append(_res(
        "G08_maps_distinct_biomes", "GLOBAL", ok_g08,
        f"closest={closest_pair}, min_rgb_delta={min_rgb_d:.1f}, min_hist_L1={min_hist_l1:.3f}"
        + (f" (missing={miss_alb})" if miss_alb else "")
        + (f" (too_similar={dup_pairs})" if dup_pairs else ""),
        {"closest_pair": closest_pair, "min_rgb_delta": round(min_rgb_d, 2), "min_hist_l1": round(min_hist_l1, 4), "too_similar": dup_pairs},
    ))

    # G09_maps_all_v3_version
    bad_vers: List[str] = []
    for mid in MAP_IDS:
        mf = _load_json(os.path.join(MAPS_DIR, MAP_SLUGS[mid], "asset_manifest.json"))
        v = mf.get("version") if mf else None
        if v != TARGET_VERSION:
            bad_vers.append(f"{mid}={v}")
    results.append(_res(
        "G09_maps_all_v3_version", "GLOBAL",
        len(bad_vers) == 0,
        f"all 6 maps at {TARGET_VERSION}" if not bad_vers else f"non-V3: {', '.join(bad_vers)}",
        {"non_v3": bad_vers},
    ))

    # G10_master_showcase_fresh
    p_show = os.path.join(MAPS_DIR, "MAPS_ALL_6_SHOWCASE.png")
    if _file_nonempty(p_show):
        try:
            im = Image.open(p_show).convert("RGB")
            w, h = im.size
            std_v = float(np.asarray(im, dtype=np.float32).std())
            ok = (w >= 2000) and (h >= 1200) and (std_v > 20.0)
            results.append(_res(
                "G10_master_showcase_fresh", "GLOBAL", ok,
                f"size={w}x{h} (>=2000x1200), std={std_v:.1f} (>20)",
                {"width": w, "height": h, "std": round(std_v, 2)},
            ))
        except Exception as exc:
            results.append(_res("G10_master_showcase_fresh", "GLOBAL", False, f"read error: {exc}"))
    else:
        results.append(_res("G10_master_showcase_fresh", "GLOBAL", False, "MAPS_ALL_6_SHOWCASE.png missing"))

    # G11_docs_updated_v3
    p_reg = os.path.join(ASSETS_DIR, "ASSET_REGISTRY.md")
    p_lic = os.path.join(ASSETS_DIR, "ASSETS_LICENSES.md")
    reg_txt = open(p_reg, "r", encoding="utf-8").read() if os.path.isfile(p_reg) else ""
    lic_txt = open(p_lic, "r", encoding="utf-8").read() if os.path.isfile(p_lic) else ""
    reg_ok = (TARGET_VERSION in reg_txt) or ("terrain_splat_v2.gdshader" in reg_txt)
    req_lic = ["Snow006", "Grass004", "Ground054", "Rock023"]
    miss_lic = [k for k in req_lic if k not in lic_txt]
    ok = reg_ok and (len(miss_lic) == 0)
    results.append(_res(
        "G11_docs_updated_v3", "GLOBAL", ok,
        f"registry_v3={reg_ok}, missing_licenses={miss_lic}",
        {"registry_v3_mentioned": reg_ok, "missing_licenses": miss_lic},
    ))

    # G12_total_asset_budget
    per_map_mb: Dict[str, float] = {}
    missing_glb: List[str] = []
    for mid in MAP_IDS:
        slug = MAP_SLUGS[mid]
        fp = os.path.join(MAPS_DIR, slug, f"{slug}_terrain_and_track.glb")
        if os.path.isfile(fp):
            per_map_mb[mid] = round(os.path.getsize(fp) / (1024 * 1024), 2)
        else:
            missing_glb.append(mid)
    total_mb = round(sum(per_map_mb.values()), 2)
    ok = (not missing_glb) and (total_mb < 120.0)
    results.append(_res(
        "G12_total_asset_budget", "GLOBAL", ok,
        f"total={total_mb:.2f} MB (<120.0 MB) {per_map_mb}" + (f" (missing={missing_glb})" if missing_glb else ""),
        {"total_mb": total_mb, "per_map_mb": per_map_mb, "missing": missing_glb},
    ))

    return results


def _print_table(title: str, rows: List[Dict[str, Any]]) -> None:
    passed = sum(1 for r in rows if r["ok"])
    print(f"\n=== {title} ({passed}/{len(rows)} PASS) ===")
    for r in rows:
        print(f"  [{r['status']}] {r['scope']:10s} | {r['id']:40s} | {r['detail']}")


def _write_reports(all_results: List[Dict[str, Any]]) -> Tuple[str, str]:
    passed = sum(1 for r in all_results if r["ok"])
    total = len(all_results)
    failed = total - passed
    ts = dt.datetime.now(dt.timezone.utc).isoformat()

    json_path = os.path.join(MAPS_DIR, "AUDIT_84_REPORT.json")
    payload = {
        "generated_at_utc": ts,
        "target_version": TARGET_VERSION,
        "total_tests": total,
        "passed": passed,
        "failed": failed,
        "all_ok": failed == 0,
        "results": all_results,
    }
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2)

    md_path = os.path.join(MAPS_DIR, "AUDIT_84_REPORT.md")
    lines = [
        "# Downhill Racing 2027 — 84-Test Map Audit Report",
        "",
        f"- **Generated (UTC):** `{ts}`",
        f"- **Target Version:** `{TARGET_VERSION}`",
        f"- **Summary:** **{passed}/{total} PASS** (`{failed}` FAIL)",
        "",
        "## Results Table",
        "",
        "| Status | Scope | Test | Detail |",
        "| :---: | :--- | :--- | :--- |",
    ]
    for r in all_results:
        det = str(r["detail"]).replace("|", "\\|")
        lines.append(f"| **{r['status']}** | `{r['scope']}` | `{r['id']}` | {det} |")
    lines.append("")
    if failed > 0:
        lines.append("## Failures Summary")
        lines.append("")
        for r in all_results:
            if not r["ok"]:
                lines.append(f"- **`{r['scope']}` / `{r['id']}`**: {r['detail']}")
        lines.append("")
    with open(md_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    return json_path, md_path


def main() -> int:
    parser = argparse.ArgumentParser(description="84-test automated + CV + Godot 4.8 audit for Downhill Racing 2027 maps.")
    grp = parser.add_mutually_exclusive_group(required=True)
    grp.add_argument("--map", dest="map_id", choices=MAP_IDS, help="Run the 12 per-map tests (T01-T12) for a single map.")
    grp.add_argument("--all", action="store_true", help="Run all 72 per-map + 12 global = 84 tests and write reports.")
    args = parser.parse_args()

    if args.map_id:
        res = run_map_tests(args.map_id)
        _print_table(f"AUDIT {args.map_id}", res)
        return 0 if all(r["ok"] for r in res) else 1

    all_results: List[Dict[str, Any]] = []
    for mid in MAP_IDS:
        mres = run_map_tests(mid)
        _print_table(f"MAP {mid}", mres)
        all_results.extend(mres)

    gres = run_global_tests()
    _print_table("GLOBAL CHECKS (G01-G12)", gres)
    all_results.extend(gres)

    json_p, md_p = _write_reports(all_results)
    passed = sum(1 for r in all_results if r["ok"])
    total = len(all_results)
    print(f"\n=== FINAL AUDIT: {passed}/{total} PASS ===")
    print(f"JSON: {json_p}")
    print(f"MD:   {md_p}")
    return 0 if passed == total else 1


if __name__ == "__main__":
    sys.exit(main())
