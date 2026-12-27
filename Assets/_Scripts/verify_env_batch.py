"""Batch Godot 4.8 headless import verifier for environment, prop, architecture, and map GLB assets."""

from __future__ import annotations

import glob
import os
import shutil
import subprocess
import sys
import tempfile


def verify_glbs(folders: list[str]) -> int:
    glbs = []
    for fd in folders:
        glbs.extend(sorted(glob.glob(os.path.join(fd, "*.glb"))))
    if not glbs:
        print("No GLBs found!")
        return 1
    tmp = os.path.join(tempfile.gettempdir(), "dh2027_env_batch_check")
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp, exist_ok=True)
    with open(os.path.join(tmp, "project.godot"), "w", encoding="utf-8") as f:
        f.write('config_version=5\n\n[application]\nconfig/name="EnvBatchCheck"\nconfig/features=PackedStringArray("4.8")\n')
    for g in glbs:
        shutil.copy2(g, os.path.join(tmp, os.path.basename(g)))
    gbin = shutil.which("godot-console") or shutil.which("godot-console.cmd") or "godot-console"
    proc = subprocess.run([gbin, "--headless", "--path", tmp, "--import", "--quit"], capture_output=True, text=True, timeout=240)
    comb = (proc.stdout or "") + "\n" + (proc.stderr or "")
    errs = [ln.strip() for ln in comb.splitlines() if "ERROR:" in ln or "SCRIPT ERROR:" in ln]
    imported = sum(1 for g in glbs if os.path.exists(os.path.join(tmp, os.path.basename(g) + ".import")))
    total_mb = sum(os.path.getsize(g) for g in glbs) / (1024 * 1024)
    print(f"Godot 4.8 Batch Import: {imported}/{len(glbs)} imported ({total_mb:.2f} MB total) | rc={proc.returncode} | errs={len(errs)}")
    if errs:
        print("\n".join(errs[:10]))
    return 0 if (imported == len(glbs) and proc.returncode == 0 and len(errs) == 0) else 1


if __name__ == "__main__":
    sys.exit(verify_glbs(sys.argv[1:]))
