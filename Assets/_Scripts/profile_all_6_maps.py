#!/usr/bin/env python3
"""
Sequential Full-Course 6-Map Stutter & Finish-Line Profiler for Downhill Racing 2027.
Runs strictly ONE godot-console process at a time (safe on Intel Iris Xe & laptops).
"""

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path

PROJECT_DIR = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject")
OUT_DIR = PROJECT_DIR / "qa_interaction"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", required=True, help="Label e.g. before_720p, after_720p, after_1080p")
    ap.add_argument("--res", default="1280x720", help="Window resolution e.g. 1280x720 or 1920x1080")
    ap.add_argument("--maps", default="0,1,2,3,4,5", help="Comma-separated map indices")
    args = ap.parse_args()

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    map_indices = [int(x.strip()) for x in args.maps.split(",") if x.strip() != ""]
    results = []

    godot_exe = shutil.which("godot-console") or shutil.which("godot-console.cmd") or shutil.which("godot-console.bat") or "godot-console"
    for idx in map_indices:
        part_json = OUT_DIR / f"profile_{args.tag}_map{idx}.json"
        if part_json.exists():
            part_json.unlink()
        cmd = [
            godot_exe,
            "--path", str(PROJECT_DIR),
            "--resolution", args.res,
            "--",
            "--profile-map", str(idx),
            "--profile-out", str(part_json),
        ]
        print(f"\n>>> Profiling map {idx} ({args.res}) [{args.tag}]...", flush=True)
        proc = subprocess.run(cmd, timeout=240, check=False)
        if proc.returncode != 0 or not part_json.exists():
            print(f"ERROR: Map {idx} exited {proc.returncode} (json exists={part_json.exists()})", file=sys.stderr)
            return 1
        data = json.loads(part_json.read_text(encoding="utf-8"))
        results.append(data)

    merged_path = OUT_DIR / f"profile_{args.tag}.json"
    merged_path.write_text(json.dumps(results, indent=2), encoding="utf-8")

    print(f"\n=== SUMMARY [{args.tag}] ({args.res}) ===")
    print("| Map | Weather | Avg FPS | 1% Low | Max ms | >22ms | >33ms | 90-100% Avg | 90-100% 1% | 90-100% Max ms | Draws | Prims | VRAM MB |")
    print("|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
    for r in results:
        d9 = r["deciles"][9]
        print(
            f"| {r['map_id']} | {r['weather']} | {r['avg_fps']:.1f} | {r['p1_low_fps']:.1f} | {r['max_mspf']:.1f} "
            f"| {r['gt_22ms']} | {r['gt_33ms']} | {d9['avg_fps']:.1f} | {d9['p1_low_fps']:.1f} | {d9['max_mspf']:.1f} "
            f"| {r['max_draws']} | {r['max_prims']:,} | {r['max_vram_mb']:.1f} |"
        )
    print("\nTop worst frame spikes per map:")
    for r in results:
        sp = ", ".join(f"{s['pct']:.0f}%({s['mspf']:.1f}ms,d={s['draws']})" for s in r["top_spikes"][:4])
        print(f"  {r['map_id']}: {sp}")
    print(f"\nSaved -> {merged_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
