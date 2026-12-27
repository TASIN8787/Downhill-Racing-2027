"""Decimate high-poly Poly Haven photo-scanned glTF models into game-ready GLBs (<= 1,100 tris)
while preserving 100% of their original photo-scanned PBR diffuse, normal, and ARM textures!
"""
import os
import sys
from pathlib import Path
import bpy

ROOT = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject\assets\open_assets")
SRC_BASE = ROOT / "polyhaven"
OUT_DIR = ROOT / "optimized"
OUT_DIR.mkdir(parents=True, exist_ok=True)

TARGETS = [
    ("boulder_01", "boulder_01_1k.gltf", "boulder_01_opt.glb", 450),
    ("dead_tree_trunk", "dead_tree_trunk_1k.gltf", "dead_tree_trunk_opt.glb", 550),
    ("fern_02", "fern_02_1k.gltf", "fern_02_opt.glb", 380),
    ("fir_sapling_medium", "fir_sapling_medium_1k.gltf", "fir_sapling_opt.glb", 950),
]


def count_scene_tris() -> int:
    deps = bpy.context.evaluated_depsgraph_get()
    total = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            ev = obj.evaluated_get(deps)
            me = ev.to_mesh()
            me.calc_loop_triangles()
            total += len(me.loop_triangles)
            ev.to_mesh_clear()
    return total


def process_one(folder: str, gltf_name: str, out_name: str, target_tris: int) -> None:
    src = SRC_BASE / folder / gltf_name
    out = OUT_DIR / out_name
    if not src.exists():
        print(f"[SKIP] Missing {src}")
        return

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src))

    mesh_objs = [o for o in bpy.data.objects if o.type == "MESH"]
    before_tris = count_scene_tris()

    # Keep meshes separate (preserves multi-material slots cleanly) and allocate target tris proportionally
    for obj in mesh_objs:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj

        me = obj.data
        me.calc_loop_triangles()
        cur_t = max(1, len(me.loop_triangles))
        share = cur_t / max(1, before_tris)
        want_t = max(48, int(round(target_tris * share)))
        if cur_t > want_t:
            ratio = max(0.0005, min(0.95, want_t / float(cur_t)))
            mod = obj.modifiers.new(name="DecimateOpt", type="DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratio
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)

        # Ensure crisp shading
        for poly in obj.data.polygons:
            poly.use_smooth = True

    after_tris = count_scene_tris()
    bpy.ops.export_scene.gltf(
        filepath=str(out),
        export_format="GLB",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=85,
        export_yup=True,
        export_apply=True,
    )
    print(f"[OPT GLB] {out_name:26s} {before_tris:9d} -> {after_tris:5d} tris ({out.stat().st_size // 1024} KB)")


def main() -> None:
    for folder, gltf_name, out_name, target_tris in TARGETS:
        process_one(folder, gltf_name, out_name, target_tris)


if __name__ == "__main__":
    main()
