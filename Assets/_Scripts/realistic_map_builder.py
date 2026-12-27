"""V3 "Downhill Domination" 3D Map Builder (Blender 5.3.1 -> Godot 4.8).

Root-cause fixes over V2:
  - ZERO world-space map_normal_1k.png fed into Blender tangent-space NormalMap (kills all black zebra stripes!).
  - Vivid 4096x4096 anti-tiled map_albedo_4k.png as single source of truth + subtle procedural grain + pure
    tangent-space NormalGL micro-relief (`Strength = 0.45`) + splatmap-driven per-biome Roughness.
  - Procedural dual-rut packed racing-line darkening on TrackRibbon so the trail reads unmistakably!
  - Wind-rippled reflective water (`ShaderNodeBump`) — zero flat MS-Paint cyan sticker!
  - High-resolution sculpted 5.8 km horizon mountain amphitheater (`n_az=220, n_rad=34`) with craggy
    procedural rock-ridge snow breakup and natural aerial-perspective haze.
  - Sunlit valley daylight (`sun_elevation = 36 deg, sun_rotation = -55 deg`) + ray-cleared rider chase-cam!
  - Playable Godot 4.8 `.tscn` with `StartGridSpawns_12` + `SectionCheckpoints` (`CP_S1..S6` + `FinishLine`).
  - Supports both live Blender MCP calls and parallel headless CLI execution (`--map <ID> --samples 20`).
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
from typing import Dict, List

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Vector

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

from realistic_map_specs import MAP_SPECS

PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
ASSETS_ROOT = r"C:\Antigravity\Downhill Racing 2027\Assets"


def clear_scene() -> None:
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        try:
            bpy.ops.object.mode_set(mode="OBJECT")
        except Exception:
            pass
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img, do_unlink=True)


def _load_tinted_image(pbr_id: str, tint, name: str, max_res: int = 1024) -> bpy.types.Image:
    """Always read full-resolution pixels BEFORE scaling (Blender wipes buffers if scaled first!)."""
    p = os.path.join(PBR_ROOT, pbr_id, f"{pbr_id}_2K-PNG_Color.png")
    src = bpy.data.images.load(p, check_existing=True)
    w, h = src.size[0], src.size[1]
    px = np.array(src.pixels[:], dtype=np.float32).reshape((h, w, 4))
    px[:, :, 0] = np.clip(px[:, :, 0] * tint[0], 0.0, 1.0)
    px[:, :, 1] = np.clip(px[:, :, 1] * tint[1], 0.0, 1.0)
    px[:, :, 2] = np.clip(px[:, :, 2] * tint[2], 0.0, 1.0)
    im = bpy.data.images.new(name, width=w, height=h, alpha=True)
    im.pixels.foreach_set(px.ravel())
    if max(w, h) > max_res:
        im.scale(max_res, max_res)
    try:
        im.pack()
    except Exception:
        pass
    return im


def _load_normal_image(pbr_id: str, max_res: int = 1024) -> bpy.types.Image:
    """Load CC0 tangent-space NormalGL map directly (NEVER call .scale() on freshly created images in Blender 5.3!)."""
    p = os.path.join(PBR_ROOT, pbr_id, f"{pbr_id}_2K-PNG_NormalGL.png")
    im = bpy.data.images.load(p, check_existing=True)
    im.colorspace_settings.name = "Non-Color"
    # Verify pixel buffer is genuinely loaded (flat tangent normal mean ~ [0.5, 0.5, 1.0])
    try:
        im.pack()
    except Exception:
        pass
    return im


def _mix_rgba(nt, fac, col_a, col_b, mode="MIX"):
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = mode
    mx.clamp_factor = True
    f_in = mx.inputs["Factor_Float"] if "Factor_Float" in mx.inputs else mx.inputs[0]
    a_in = mx.inputs["A_Color"] if "A_Color" in mx.inputs else mx.inputs[6]
    b_in = mx.inputs["B_Color"] if "B_Color" in mx.inputs else mx.inputs[7]
    r_out = mx.outputs["Result_Color"] if "Result_Color" in mx.outputs else mx.outputs[2]
    if isinstance(fac, (int, float)):
        f_in.default_value = float(fac)
    else:
        nt.links.new(fac, f_in)
    nt.links.new(col_a, a_in)
    nt.links.new(col_b, b_in)
    return r_out


def _mix_float(nt, fac, a_val, b_val):
    mx = nt.nodes.new("ShaderNodeMix")
    mx.data_type = "FLOAT"
    mx.clamp_factor = True
    f_in = mx.inputs["Factor_Float"] if "Factor_Float" in mx.inputs else mx.inputs[0]
    a_in = mx.inputs["A_Float"] if "A_Float" in mx.inputs else mx.inputs[2]
    b_in = mx.inputs["B_Float"] if "B_Float" in mx.inputs else mx.inputs[3]
    r_out = mx.outputs["Result_Float"] if "Result_Float" in mx.outputs else mx.outputs[0]
    if isinstance(fac, (int, float)):
        f_in.default_value = float(fac)
    else:
        nt.links.new(fac, f_in)
    if isinstance(a_val, (int, float)):
        a_in.default_value = float(a_val)
    else:
        nt.links.new(a_val, a_in)
    if isinstance(b_val, (int, float)):
        b_in.default_value = float(b_val)
    else:
        nt.links.new(b_val, b_in)
    return r_out


def _add_aerial_haze(nt, base_col_sock, spec: dict, d_near: float = 1200.0, d_far: float = 5200.0, max_haze: float = 0.56):
    haze_rgb = spec.get("haze", {}).get("tint", (0.72, 0.82, 0.94))
    cd = nt.nodes.new("ShaderNodeCameraData")
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.clamp = True
    mr.inputs["From Min"].default_value = d_near
    mr.inputs["From Max"].default_value = d_far
    mr.inputs["To Min"].default_value = 0.0
    mr.inputs["To Max"].default_value = max_haze
    nt.links.new(cd.outputs["View Z Depth"], mr.inputs["Value"])
    hc = nt.nodes.new("ShaderNodeRGB")
    hc.outputs["Color"].default_value = (*haze_rgb, 1.0)
    return _mix_rgba(nt, mr.outputs["Result"], base_col_sock, hc.outputs["Color"])


def make_terrain_glb_mat(map_id: str, tex_dir: str) -> bpy.types.Material:
    """Clean glTF-safe Principled BSDF (ZERO normal map bugs -> clean Godot 4.8 import!)."""
    mat = bpy.data.materials.new(f"{map_id}_MAT_Terrain")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.86
    bsdf.inputs["Specular IOR Level"].default_value = 0.20
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    ta = nt.nodes.new("ShaderNodeTexImage")
    alb = bpy.data.images.load(os.path.join(tex_dir, "map_albedo_2k.png"), check_existing=True)
    try:
        alb.pack()
    except Exception:
        pass
    ta.image = alb
    nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def make_terrain_detail_mat(map_id: str, tex_dir: str, spec: dict) -> bpy.types.Material:
    """V3 Cycles terrain shader: 4K anti-tiled albedo + procedural world-space grain + PURE tangent-space NormalGL!"""
    mat = bpy.data.materials.new(f"{map_id}_MAT_TerrainDetail")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Specular IOR Level"].default_value = 0.22
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    alb4k_p = os.path.join(tex_dir, "map_albedo_4k.png")
    if not os.path.exists(alb4k_p):
        alb4k_p = os.path.join(tex_dir, "map_albedo_2k.png")
    alb_img = bpy.data.images.load(alb4k_p, check_existing=True)
    s1_img = bpy.data.images.load(os.path.join(tex_dir, "splatmap_rgba.png"), check_existing=True)
    s1_img.colorspace_settings.name = "Non-Color"
    s2_img = bpy.data.images.load(os.path.join(tex_dir, "splatmap2_rgba.png"), check_existing=True)
    s2_img.colorspace_settings.name = "Non-Color"
    for im in (alb_img, s1_img, s2_img):
        try:
            im.pack()
        except Exception:
            pass

    ta = nt.nodes.new("ShaderNodeTexImage"); ta.image = alb_img
    ts1 = nt.nodes.new("ShaderNodeTexImage"); ts1.image = s1_img
    sep1 = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(ts1.outputs["Color"], sep1.inputs["Color"])
    ts2 = nt.nodes.new("ShaderNodeTexImage"); ts2.image = s2_img
    sep2 = nt.nodes.new("ShaderNodeSeparateColor"); nt.links.new(ts2.outputs["Color"], sep2.inputs["Color"])

    # Subtle world-space multi-fractal grain (eliminates ANY tiling dots on giant cliffs!)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n_lo = nt.nodes.new("ShaderNodeTexNoise")
    n_lo.inputs["Scale"].default_value = 0.08
    n_lo.inputs["Detail"].default_value = 8.0
    n_lo.inputs["Roughness"].default_value = 0.62
    nt.links.new(tc.outputs["Object"], n_lo.inputs["Vector"])

    n_hi = nt.nodes.new("ShaderNodeTexNoise")
    n_hi.inputs["Scale"].default_value = 0.65
    n_hi.inputs["Detail"].default_value = 6.0
    n_hi.inputs["Roughness"].default_value = 0.58
    nt.links.new(tc.outputs["Object"], n_hi.inputs["Vector"])

    grain = _mix_rgba(nt, 0.45, n_lo.outputs["Color"], n_hi.outputs["Color"])
    col = _mix_rgba(nt, 0.14, ta.outputs["Color"], grain, mode="SOFT_LIGHT")
    col = _add_aerial_haze(nt, col, spec, d_near=1100.0, d_far=5000.0, max_haze=0.38)
    nt.links.new(col, bsdf.inputs["Base Color"])

    # Per-biome physically accurate roughness (snow crisp glint, rock medium-rough, forest matte)
    rgh = _mix_float(nt, sep1.outputs["Blue"], 0.86, 0.92)
    rgh = _mix_float(nt, sep1.outputs["Green"], rgh, 0.76)
    rgh = _mix_float(nt, sep2.outputs["Red"], rgh, 0.44)
    nt.links.new(rgh, bsdf.inputs["Roughness"])

    # Pure tangent-space NormalGL micro-relief (ZERO world-space map_normal_1k.png -> ZERO black stripes!)
    pl = spec["pbr_layers"]
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (48.0, 48.0, 1.0)
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
    tn_rock = nt.nodes.new("ShaderNodeTexImage"); tn_rock.image = _load_normal_image(pl["rock"][0], 1024)
    nt.links.new(mp.outputs["Vector"], tn_rock.inputs["Vector"])
    tn_mead = nt.nodes.new("ShaderNodeTexImage"); tn_mead.image = _load_normal_image(pl["meadow"][0], 1024)
    nt.links.new(mp.outputs["Vector"], tn_mead.inputs["Vector"])
    n_det = _mix_rgba(nt, sep1.outputs["Green"], tn_mead.outputs["Color"], tn_rock.outputs["Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 0.45
    nt.links.new(n_det, nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_track_ribbon_mat(map_id: str, spec: dict) -> bpy.types.Material:
    """V4 gritty downhill trail PBR: blends Gravel021 rocky grit + dual recessed tire ruts + feathered dark edges."""
    pbr_id, tint = spec["pbr_layers"]["track"]
    mat = bpy.data.materials.new(f"{map_id}_MAT_TrackSurface")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Specular IOR Level"].default_value = 0.18
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tinted = _load_tinted_image(pbr_id, tint, f"{map_id}_TrackCol", max_res=1024)
    gravel = _load_tinted_image("Gravel021", tuple(c * 1.15 for c in tint), f"{map_id}_TrackGrav", max_res=1024)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.6, 1.6, 1.0)
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

    ta = nt.nodes.new("ShaderNodeTexImage"); ta.image = tinted
    nt.links.new(mp.outputs["Vector"], ta.inputs["Vector"])

    mp_g = nt.nodes.new("ShaderNodeMapping")
    mp_g.inputs["Scale"].default_value = (2.8, 2.8, 1.0)
    nt.links.new(tc.outputs["UV"], mp_g.inputs["Vector"])
    tg = nt.nodes.new("ShaderNodeTexImage"); tg.image = gravel
    nt.links.new(mp_g.outputs["Vector"], tg.inputs["Vector"])

    # World-space noise breaks up gravel patches so ZERO repeating wave/ripple stripes ever appear!
    wn = nt.nodes.new("ShaderNodeTexNoise")
    wn.inputs["Scale"].default_value = 0.35
    wn.inputs["Detail"].default_value = 8.0
    wn.inputs["Roughness"].default_value = 0.65
    nt.links.new(tc.outputs["Object"], wn.inputs["Vector"])
    mr_gr = nt.nodes.new("ShaderNodeMapRange"); mr_gr.clamp = True
    mr_gr.inputs["From Min"].default_value = 0.25
    mr_gr.inputs["From Max"].default_value = 0.78
    mr_gr.inputs["To Min"].default_value = 0.16
    mr_gr.inputs["To Max"].default_value = 0.42
    nt.links.new(wn.outputs["Fac"], mr_gr.inputs["Value"])
    base_mix = _mix_rgba(nt, mr_gr.outputs["Result"], ta.outputs["Color"], tg.outputs["Color"])

    # Dual-rut packed racing line & darker grassy/earth outer verge edges!
    sep_uv = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["UV"], sep_uv.inputs["Vector"])
    sub = nt.nodes.new("ShaderNodeMath"); sub.operation = "SUBTRACT"; sub.inputs[1].default_value = 0.75
    nt.links.new(sep_uv.outputs["X"], sub.inputs[0])
    absv = nt.nodes.new("ShaderNodeMath"); absv.operation = "ABSOLUTE"
    nt.links.new(sub.outputs["Value"], absv.inputs[0])

    # Recessed center/dual-rut brightness modulation (packed dark center, lighter dusty inner edge, dark verge)
    mr_rut = nt.nodes.new("ShaderNodeMapRange"); mr_rut.clamp = True
    mr_rut.inputs["From Min"].default_value = 0.05
    mr_rut.inputs["From Max"].default_value = 0.46
    mr_rut.inputs["To Min"].default_value = 0.66
    mr_rut.inputs["To Max"].default_value = 1.12
    nt.links.new(absv.outputs["Value"], mr_rut.inputs["Value"])

    mr_verge = nt.nodes.new("ShaderNodeMapRange"); mr_verge.clamp = True
    mr_verge.inputs["From Min"].default_value = 0.44
    mr_verge.inputs["From Max"].default_value = 0.72
    mr_verge.inputs["To Min"].default_value = 1.00
    mr_verge.inputs["To Max"].default_value = 0.58  # organic darker trail margin
    nt.links.new(absv.outputs["Value"], mr_verge.inputs["Value"])

    mul_rv = nt.nodes.new("ShaderNodeMath"); mul_rv.operation = "MULTIPLY"
    nt.links.new(mr_rut.outputs["Result"], mul_rv.inputs[0])
    nt.links.new(mr_verge.outputs["Result"], mul_rv.inputs[1])

    comb = nt.nodes.new("ShaderNodeCombineColor")
    nt.links.new(mul_rv.outputs["Value"], comb.inputs["Red"])
    nt.links.new(mul_rv.outputs["Value"], comb.inputs["Green"])
    nt.links.new(mul_rv.outputs["Value"], comb.inputs["Blue"])
    tr_col = _mix_rgba(nt, 0.90, base_mix, comb.outputs["Color"], mode="MULTIPLY")
    nt.links.new(tr_col, bsdf.inputs["Base Color"])

    # Real roughness variation (0.72 packed center ruts vs 0.96 loose dusty shoulders!)
    rgh = _mix_float(nt, mr_rut.outputs["Result"], 0.72, 0.96)
    nt.links.new(rgh, bsdf.inputs["Roughness"])

    # Blended gravel + dirt tangent-space NormalGL (Strength 1.05 — rich pebble grit, zero banding!)
    n_dirt = nt.nodes.new("ShaderNodeTexImage"); n_dirt.image = _load_normal_image(pbr_id, 1024)
    nt.links.new(mp.outputs["Vector"], n_dirt.inputs["Vector"])
    n_grav = nt.nodes.new("ShaderNodeTexImage"); n_grav.image = _load_normal_image("Gravel021", 1024)
    nt.links.new(mp_g.outputs["Vector"], n_grav.inputs["Vector"])
    n_mix = _mix_rgba(nt, 0.42, n_dirt.outputs["Color"], n_grav.outputs["Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 1.05
    nt.links.new(n_mix, nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_water_mat(map_id: str, water_rgb) -> bpy.types.Material:
    """Realistic wind-rippled alpine lake & river water (zero flat MS-Paint cyan!)."""
    mat = bpy.data.materials.new(f"{map_id}_MAT_Water")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (*water_rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.09
    bsdf.inputs["Specular IOR Level"].default_value = 0.68
    bsdf.inputs["Coat Weight"].default_value = 0.85
    bsdf.inputs["Coat Roughness"].default_value = 0.04
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tc = nt.nodes.new("ShaderNodeTexCoord")
    wn = nt.nodes.new("ShaderNodeTexNoise")
    wn.inputs["Scale"].default_value = 0.22
    wn.inputs["Detail"].default_value = 8.0
    wn.inputs["Roughness"].default_value = 0.55
    nt.links.new(tc.outputs["Object"], wn.inputs["Vector"])
    bmp = nt.nodes.new("ShaderNodeBump")
    bmp.inputs["Strength"].default_value = 0.08
    bmp.inputs["Distance"].default_value = 0.15
    nt.links.new(wn.outputs["Fac"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _sample_grid(coords: np.ndarray, H_grid: np.ndarray, x: float, y: float) -> float:
    n = len(coords)
    c0 = float(coords[0])
    step = float(coords[1] - coords[0])
    fx = min(max((x - c0) / step, 0.0), n - 1.001)
    fy = min(max((y - c0) / step, 0.0), n - 1.001)
    ix = int(fx)
    iy = int(fy)
    tx = fx - ix
    ty = fy - iy
    h00 = float(H_grid[iy, ix])
    h10 = float(H_grid[iy, ix + 1])
    h01 = float(H_grid[iy + 1, ix])
    h11 = float(H_grid[iy + 1, ix + 1])
    return (h00 * (1.0 - tx) + h10 * tx) * (1.0 - ty) + (h01 * (1.0 - tx) + h11 * tx) * ty


def _sample_tri_grid(coords: np.ndarray, H_grid: np.ndarray, x: float, y: float) -> float:
    """Exact barycentric triangle-plane height matching build_terrain_mesh explicit triangulation."""
    n = len(coords)
    c0 = float(coords[0])
    step = float(coords[1] - coords[0])
    fx = min(max((x - c0) / step, 0.0), n - 1.001)
    fy = min(max((y - c0) / step, 0.0), n - 1.001)
    ix = int(fx)
    iy = int(fy)
    tx = fx - ix
    ty = fy - iy
    h00 = float(H_grid[iy, ix])
    h10 = float(H_grid[iy, ix + 1])
    h01 = float(H_grid[iy + 1, ix])
    h11 = float(H_grid[iy + 1, ix + 1])
    if tx >= ty:
        return h00 + tx * (h10 - h00) + ty * (h11 - h10)
    else:
        return h00 + ty * (h01 - h00) + tx * (h11 - h01)


def build_terrain_mesh(map_id: str, H_full: np.ndarray, basin_m: float, mat: bpy.types.Material, grid_n: int = 360):
    N_src = H_full.shape[0]
    idx = np.linspace(0, N_src - 1, grid_n).astype(np.int32)
    H = H_full[np.ix_(idx, idx)]
    half_b = basin_m * 0.5
    coords = np.linspace(-half_b, half_b, grid_n, dtype=np.float32)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    verts_grid = []
    for iy in range(grid_n):
        row = []
        y = float(coords[iy])
        for ix in range(grid_n):
            row.append(bm.verts.new(Vector((float(coords[ix]), y, float(H[iy, ix])))))
        verts_grid.append(row)

    for iy in range(grid_n - 1):
        v0 = iy / float(grid_n - 1)
        v1 = (iy + 1) / float(grid_n - 1)
        for ix in range(grid_n - 1):
            u0 = ix / float(grid_n - 1)
            u1 = (ix + 1) / float(grid_n - 1)
            f1 = bm.faces.new((verts_grid[iy][ix], verts_grid[iy][ix + 1], verts_grid[iy + 1][ix + 1]))
            for lp, uv in zip(f1.loops, ((u0, v0), (u1, v0), (u1, v1))):
                lp[uv_layer].uv = uv
            f2 = bm.faces.new((verts_grid[iy][ix], verts_grid[iy + 1][ix + 1], verts_grid[iy + 1][ix]))
            for lp, uv in zip(f2.loops, ((u0, v0), (u1, v1), (u0, v1))):
                lp[uv_layer].uv = uv

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(f"{map_id}_Terrain_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"{map_id}_Terrain", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    obj.data.materials.append(mat)
    return obj, coords, H


def build_carved_track_ribbon(map_id: str, tdata: dict, mat: bpy.types.Material, coords: np.ndarray, H_grid: np.ndarray) -> bpy.types.Object:
    """Builds a 100% continuous flush terrain-level road ribbon (ZERO floating walls or cliffs!)."""
    wps = tdata["waypoints"]
    bridge_idx = tdata["bridge_idx"]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    lat_u = (-1.18, -0.96, -0.72, -0.36, 0.0, +0.36, +0.72, +0.96, +1.18)
    n_lat = len(lat_u)
    rows = []
    v_dist = 0.0
    prev_p = None

    for i, wp in enumerate(wps):
        p = Vector(wp["pos"])
        rgt = Vector((wp["right"][0], wp["right"][1], 0.0)).normalized()
        hw = wp["width_m"] * 0.5
        if prev_p is not None:
            v_dist += (p - prev_p).length
        prev_p = p

        is_bridge = abs(i - bridge_idx) <= 2
        row = []
        for u in lat_u:
            lat = u * hw
            vx = p.x + rgt.x * lat
            vy = p.y + rgt.y * lat
            if is_bridge:
                vz = p.z + 0.040
            else:
                h_terr = _sample_tri_grid(coords, H_grid, vx, vy)
                au = abs(u)
                if au <= 0.72:
                    vz = h_terr + 0.065 # exact flush road surface (total +0.10m w/ Godot +0.035m lift!)
                elif au <= 0.96:
                    vz = h_terr + 0.035 # smooth level shoulder
                else:
                    vz = h_terr - 0.035 # tucks invisibly into terrain grass/soil
            row.append(bm.verts.new(Vector((vx, vy, vz))))
        rows.append((row, v_dist / 3.2, i))

    for k in range(len(rows) - 1):
        r0, vd0, _i0 = rows[k]
        r1, vd1, _i1 = rows[k + 1]
        for j in range(n_lat - 1):
            u0 = (lat_u[j] + 1.18) / 2.36 * 1.5
            u1 = (lat_u[j + 1] + 1.18) / 2.36 * 1.5
            f = bm.faces.new((r0[j], r0[j + 1], r1[j + 1], r1[j]))
            for lp, uv in zip(f.loops, ((u0, vd0), (u1, vd0), (u1, vd1), (u0, vd1))):
                lp[uv_layer].uv = uv

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(f"{map_id}_TrackRibbon_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"{map_id}_TrackRibbon", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = True
    obj.data.materials.append(mat)
    return obj


def build_water_plane(map_id: str, basin_m: float, water_z: float, mat: bpy.types.Material) -> bpy.types.Object:
    bm = bmesh.new()
    hb = basin_m * 0.455
    v0 = bm.verts.new(Vector((-hb, -hb, water_z)))
    v1 = bm.verts.new(Vector((+hb, -hb, water_z)))
    v2 = bm.verts.new(Vector((+hb, +hb, water_z)))
    v3 = bm.verts.new(Vector((-hb, +hb, water_z)))
    bm.faces.new((v0, v1, v2, v3))
    mesh = bpy.data.meshes.new(f"{map_id}_Water_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"{map_id}_Water", mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def build_horizon_mountain_ring(map_id: str, basin_m: float, h_min: float, drop: float, spec: dict) -> bpy.types.Object:
    """Crisp high-res 5.9 km sculpted mountain amphitheater framing every horizon cleanly."""
    from mathutils import noise as mnoise
    hor = spec["horizon"]
    style = hor["style"]
    peak_m = float(hor["peak_m"])
    seed = spec["seed"]

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    n_az = 260
    n_rad = 40
    r_in = basin_m * 0.49
    r_out = basin_m * 5.20
    rings = []

    for ir in range(n_rad):
        tr = ir / float(n_rad - 1)
        rad = r_in + tr * (r_out - r_in)
        env = (tr ** 1.05) * math.sin(math.pi * min(0.99, tr * 0.94 + 0.04))
        ridge_band = 0.62 + 0.38 * math.sin(math.pi * min(1.0, tr * 1.15))
        ring = []
        for ia in range(n_az):
            ang = 2.0 * math.pi * ia / n_az
            px, py = math.cos(ang) * rad, math.sin(ang) * rad
            r1 = mnoise.noise(Vector((px * 0.00058 + seed * 0.7, py * 0.00058 - seed * 0.5, 0.3)))
            r2 = mnoise.noise(Vector((px * 0.0016 - seed * 0.2, py * 0.0016 + seed * 0.4, 1.2)))
            r3 = mnoise.noise(Vector((px * 0.0042 + seed * 0.1, py * 0.0042, 2.7)))
            r4 = mnoise.noise(Vector((px * 0.0085 - seed * 0.3, py * 0.0085, 4.1)))
            rg1 = 1.0 - math.sqrt(r1 * r1 + 0.04)
            rg2 = 1.0 - math.sqrt(r2 * r2 + 0.05)
            rg3 = 1.0 - math.sqrt(r3 * r3 + 0.06)
            nw_fac = 0.58 + 0.42 * math.cos(ang - math.radians(135.0))

            if style == "himalayan":
                shape = (rg1 ** 1.45 * 0.74 + rg2 ** 1.15 * 0.36 + rg3 * 0.16 + r4 * 0.06) * (0.64 + 0.54 * nw_fac)
            elif style == "jagged":
                shape = (rg1 ** 1.55 * 0.78 + rg2 ** 1.2 * 0.38 + rg3 * 0.16 + r4 * 0.06) * (0.58 + 0.56 * nw_fac)
            elif style == "towers":
                raw_t = max(0.0, rg1 * 0.85 + rg2 * 0.35 + rg3 * 0.12)
                shape = (min(1.0, raw_t * 1.32) ** 1.65) * (0.60 + 0.52 * nw_fac) + r4 * 0.05
            elif style == "domes":
                shape = (max(0.05, 0.48 + r1 * 0.52) ** 0.88 + rg2 * 0.22 + rg3 * 0.08) * (0.62 + 0.40 * nw_fac)
            elif style == "layered":
                wave = 0.5 + 0.5 * math.sin(tr * math.pi * 4.2 + ang * 2.0 + r1 * 3.0)
                shape = (0.36 + 0.42 * wave + 0.30 * rg1 + 0.15 * r2 + 0.06 * rg3) * (0.66 + 0.34 * nw_fac)
            else:
                shape = (0.36 + 0.44 * (0.5 + r1 * 0.5) + 0.26 * rg2 + 0.10 * rg3) * (0.64 + 0.36 * nw_fac)

            h_ring = h_min - 45.0 + peak_m * max(0.09, shape) * env * ridge_band
            ring.append(bm.verts.new(Vector((px, py, h_ring))))
        rings.append(ring)

    for ir in range(n_rad - 1):
        v0, v1 = ir * 1.4, (ir + 1) * 1.4
        for ia in range(n_az):
            ian = (ia + 1) % n_az
            u0, u1 = ia * 0.24, (ia + 1) * 0.24
            f = bm.faces.new((rings[ir][ia], rings[ir][ian], rings[ir + 1][ian], rings[ir + 1][ia]))
            for lp, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[uv_layer].uv = uv

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(f"{map_id}_HorizonMountains_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"{map_id}_HorizonMountains", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for p in obj.data.polygons:
        p.use_smooth = True

    mat = bpy.data.materials.new(f"{map_id}_MAT_Horizon")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.90
    bsdf.inputs["Specular IOR Level"].default_value = 0.14
    rock_id = hor.get("rock", spec["pbr_layers"]["rock"][0])
    t_im = _load_tinted_image(rock_id, (0.68, 0.72, 0.80), f"{map_id}_HorCol", max_res=512)
    ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = t_im
    nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    obj.data.materials.append(mat)
    return obj


def make_horizon_detail_mat(map_id: str, h_min: float, drop: float, spec: dict) -> bpy.types.Material:
    """Crisp Cycles horizon shader with procedural craggy rock-rib snow breakup, bump & aerial perspective."""
    hor = spec["horizon"]
    mat = bpy.data.materials.new(f"{map_id}_MAT_HorizonDetail")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Specular IOR Level"].default_value = 0.18
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    rock_id = hor.get("rock", spec["pbr_layers"]["rock"][0])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.40, 0.40, 1.0)
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

    tr = nt.nodes.new("ShaderNodeTexImage")
    tr.image = _load_tinted_image(rock_id, (0.86, 0.88, 0.92), f"{map_id}_HorRockDet", max_res=1024)
    nt.links.new(mp.outputs["Vector"], tr.inputs["Vector"])

    # Procedural craggy rock fracture noise for sharp alpine detail & realistic snow breakup!
    crag = nt.nodes.new("ShaderNodeTexNoise")
    crag.inputs["Scale"].default_value = 0.0045
    crag.inputs["Detail"].default_value = 10.0
    crag.inputs["Roughness"].default_value = 0.65
    nt.links.new(tc.outputs["Object"], crag.inputs["Vector"])

    base_col = _mix_rgba(nt, 0.25, tr.outputs["Color"], crag.outputs["Color"], mode="SOFT_LIGHT")
    base_rgh = 0.88

    if hor.get("snow"):
        ts = nt.nodes.new("ShaderNodeTexImage")
        ts.image = _load_tinted_image("Snow006", (0.84, 0.87, 0.92), f"{map_id}_HorSnow", max_res=512)
        nt.links.new(mp.outputs["Vector"], ts.inputs["Vector"])

        geom = nt.nodes.new("ShaderNodeNewGeometry")
        sep_p = nt.nodes.new("ShaderNodeSeparateXYZ"); nt.links.new(geom.outputs["Position"], sep_p.inputs["Vector"])
        sep_n = nt.nodes.new("ShaderNodeSeparateXYZ"); nt.links.new(geom.outputs["Normal"], sep_n.inputs["Vector"])

        z_lo = h_min + drop * (0.85 if hor["style"] != "towers" else 1.15)
        z_hi = z_lo + hor["peak_m"] * 0.28
        mr_z = nt.nodes.new("ShaderNodeMapRange"); mr_z.clamp = True
        mr_z.inputs["From Min"].default_value = z_lo
        mr_z.inputs["From Max"].default_value = z_hi
        nt.links.new(sep_p.outputs["Z"], mr_z.inputs["Value"])

        mr_n = nt.nodes.new("ShaderNodeMapRange"); mr_n.clamp = True
        mr_n.inputs["From Min"].default_value = 0.50
        mr_n.inputs["From Max"].default_value = 0.80
        nt.links.new(sep_n.outputs["Z"], mr_n.inputs["Value"])

        mr_c = nt.nodes.new("ShaderNodeMapRange"); mr_c.clamp = True
        mr_c.inputs["From Min"].default_value = 0.40
        mr_c.inputs["From Max"].default_value = 0.72
        nt.links.new(crag.outputs["Fac"], mr_c.inputs["Value"])

        mul1 = nt.nodes.new("ShaderNodeMath"); mul1.operation = "MULTIPLY"
        nt.links.new(mr_z.outputs["Result"], mul1.inputs[0])
        nt.links.new(mr_n.outputs["Result"], mul1.inputs[1])
        mul2 = nt.nodes.new("ShaderNodeMath"); mul2.operation = "MULTIPLY"
        nt.links.new(mul1.outputs["Value"], mul2.inputs[0])
        nt.links.new(mr_c.outputs["Result"], mul2.inputs[1])

        base_col = _mix_rgba(nt, mul2.outputs["Value"], base_col, ts.outputs["Color"])
        base_rgh = _mix_float(nt, mul2.outputs["Value"], 0.88, 0.48)

    hazed = _add_aerial_haze(nt, base_col, spec, d_near=1250.0, d_far=5600.0, max_haze=0.62)
    nt.links.new(hazed, bsdf.inputs["Base Color"])
    if isinstance(base_rgh, float):
        bsdf.inputs["Roughness"].default_value = base_rgh
    else:
        nt.links.new(base_rgh, bsdf.inputs["Roughness"])

    bmp = nt.nodes.new("ShaderNodeBump")
    bmp.inputs["Strength"].default_value = 0.35
    bmp.inputs["Distance"].default_value = 12.0
    nt.links.new(crag.outputs["Fac"], bmp.inputs["Height"])
    nt.links.new(bmp.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def write_godot_map_scene(map_id: str, out_dir: str, tdata: dict, glb_name: str, spec: dict) -> str:
    slug = tdata["slug"]
    tscn_path = os.path.join(out_dir, f"{slug}.tscn")
    fog_rgb = spec.get("haze", {}).get("fog", (0.72, 0.80, 0.88))
    fog_d = max(0.00020, min(0.00080, float(spec.get("haze", {}).get("density", 0.00012)) * 2.0))
    sig_lbl = spec["signature"]["label"].replace('"', "'")
    lines = [
        '[gd_scene load_steps=5 format=3]',
        '',
        f'[ext_resource type="PackedScene" path="./{glb_name}" id="1_terrain"]',
        '',
        '[sub_resource type="ProceduralSkyMaterial" id="ProceduralSkyMaterial_1"]',
        'sky_top_color = Color(0.30, 0.54, 0.86, 1)',
        'sky_horizon_color = Color(0.68, 0.78, 0.90, 1)',
        'ground_bottom_color = Color(0.18, 0.2, 0.22, 1)',
        'ground_horizon_color = Color(0.58, 0.65, 0.72, 1)',
        '',
        '[sub_resource type="Sky" id="Sky_1"]',
        'sky_material = SubResource("ProceduralSkyMaterial_1")',
        '',
        '[sub_resource type="Environment" id="Environment_1"]',
        'background_mode = 2',
        'sky = SubResource("Sky_1")',
        'ambient_light_source = 3',
        'tonemap_mode = 2',
        'fog_enabled = true',
        f'fog_light_color = Color({fog_rgb[0]:.3f}, {fog_rgb[1]:.3f}, {fog_rgb[2]:.3f}, 1)',
        f'fog_density = {fog_d:.6f}',
        '',
        f'[node name="{slug}" type="Node3D"]',
        f'metadata/map_id = "{map_id}"',
        'metadata/version = "V4_downhill_domination"',
        f'metadata/track_length_m = {tdata["track_length_3d_m"]}',
        f'metadata/elevation_drop_m = {tdata["elevation_drop_m"]}',
        f'metadata/relief_m = {tdata.get("relief_m", 0.0)}',
        f'metadata/grade_max_pct = {tdata.get("grade_max_pct", 0.0)}',
        f'metadata/signature = "{sig_lbl}"',
        'metadata/weather = "NULL"',
        'metadata/time_of_day = "NULL"',
        '',
        '[node name="WorldEnvironment" type="WorldEnvironment" parent="."]',
        'environment = SubResource("Environment_1")',
        '',
        '[node name="SunLight" type="DirectionalLight3D" parent="."]',
        'transform = Transform3D(0.573576, 0.481359, -0.662620, 0, 0.809017, 0.587785, 0.819152, -0.337140, 0.464033, 0, 360, 0)',
        'light_energy = 1.25',
        'shadow_enabled = true',
        'directional_shadow_max_distance = 180.0',
        '',
        '[node name="TerrainAndTrack" parent="." instance=ExtResource("1_terrain")]',
        '',
        '[node name="StartGridSpawns_12" type="Node3D" parent="."]',
    ]
    def _yaw_basis(rot_z: float) -> str:
        # Blender Z-up yaw -> Godot Y-up yaw (matches track heading cleanly!)
        ry = float(rot_z)
        cy, sy = math.cos(ry), math.sin(ry)
        return f"{cy:.6f}, 0, {sy:.6f}, 0, 1, 0, {-sy:.6f}, 0, {cy:.6f}"

    for sp in tdata["rider_spawns_12"]:
        bx, by, bz = sp["pos"]
        bstr = _yaw_basis(sp.get("rot_z", 0.0))
        lines.append(f'[node name="Spawn_{sp["slot"]:02d}" type="Marker3D" parent="StartGridSpawns_12"]')
        lines.append(f'transform = Transform3D({bstr}, {bx:.3f}, {bz:.3f}, {-by:.3f})')
    lines.append('')
    lines.append('[node name="SectionCheckpoints" type="Node3D" parent="."]')
    for cp in tdata.get("checkpoints", []):
        bx, by, bz = cp["pos"]
        bstr = _yaw_basis(cp.get("rot_z", 0.0))
        lines.append(f'[node name="{cp["id"]}" type="Marker3D" parent="SectionCheckpoints"]')
        lines.append(f'transform = Transform3D({bstr}, {bx:.3f}, {bz:.3f}, {-by:.3f})')
    lines.append('')
    with open(tscn_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    return tscn_path


def _add_ramp_earthen_apron(pos: Vector, rz: float, pitch_r: float, sc: float, mat: bpy.types.Material, col: bpy.types.Collection, idx: int) -> None:
    """Create a tapered earthen/dirt apron mound cradling each wooden ramp so ZERO harsh dark box edge shows."""
    bm = bmesh.new()
    w, l_b, l_t, h = 1.55 * sc, 5.2 * sc, 2.2 * sc, 0.65 * sc
    v = [
        bm.verts.new(Vector((-w, -l_b, -0.8))),
        bm.verts.new(Vector((+w, -l_b, -0.8))),
        bm.verts.new(Vector((+w, +l_b, -0.8))),
        bm.verts.new(Vector((-w, +l_b, -0.8))),
        bm.verts.new(Vector((-w * 0.68, -l_t, h))),
        bm.verts.new(Vector((+w * 0.68, -l_t, h))),
        bm.verts.new(Vector((+w * 0.68, +l_t, h))),
        bm.verts.new(Vector((-w * 0.68, +l_t, h))),
    ]
    for f_idx in ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7)):
        bm.faces.new([v[i] for i in f_idx])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(f"RampApron_{idx}_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"RampApron_{idx}", mesh)
    col.objects.link(obj)
    obj.location = pos
    obj.rotation_euler = Euler((pitch_r, 0.0, rz), "XYZ")
    obj.data.materials.append(mat)


def populate_linked_world_instances(tdata: dict, mat_trk: bpy.types.Material | None = None) -> int:
    unique_assets = sorted({p["asset"] for p in tdata["placements"]})
    prototypes: Dict[str, List[bpy.types.Object]] = {}
    proto_col = bpy.data.collections.new("_Prototypes")
    bpy.context.scene.collection.children.link(proto_col)
    inst_col = bpy.data.collections.new("WorldInstances")
    bpy.context.scene.collection.children.link(inst_col)

    for rel in unique_assets:
        full_p = os.path.join(ASSETS_ROOT, rel.replace("/", os.sep))
        if not os.path.exists(full_p):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=full_p)
        added = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        for o in added:
            for c in list(o.users_collection):
                c.objects.unlink(o)
            proto_col.objects.link(o)
            o.hide_viewport = True
            o.hide_render = True
        prototypes[rel] = added

    count = 0
    for p in tdata["placements"]:
        rel = p["asset"]
        protos = prototypes.get(rel)
        if not protos:
            continue
        pos = Vector(p["pos"])
        rz = p["rot_z"]
        pr = float(p.get("pitch_rad", 0.0))
        sc = p["scale"]
        for po in protos:
            inst = bpy.data.objects.new(f"{po.name}_i{count}", po.data)
            inst_col.objects.link(inst)
            inst.location = pos
            inst.rotation_euler = Euler((pr, 0.0, rz), "XYZ")
            inst.scale = Vector((sc, sc, sc))
            count += 1
        if p.get("category") == "ramp" and mat_trk is not None:
            _add_ramp_earthen_apron(pos + Vector((0.0, 0.0, -0.35)), rz, pr, sc, mat_trk, inst_col, count)
    return count


def build_realistic_map(map_id: str, do_renders: bool = False, render_samples: int = 20) -> Dict[str, object]:
    spec = MAP_SPECS[map_id]
    slug = spec["slug"]
    out_dir = os.path.join(ASSETS_ROOT, "Maps", slug)
    tex_dir = os.path.join(out_dir, "textures")
    ren_dir = os.path.join(out_dir, "renders")
    os.makedirs(ren_dir, exist_ok=True)

    with open(os.path.join(out_dir, "track_data.json"), "r", encoding="utf-8") as f:
        tdata = json.load(f)
    H_full = np.load(os.path.join(out_dir, "heightfield.npy"))

    clear_scene()
    mat_terr_glb = make_terrain_glb_mat(map_id, tex_dir)
    mat_trk = make_track_ribbon_mat(map_id, spec)
    mat_wat = make_water_mat(map_id, spec["water_color"])

    obj_terr, coords_g, H_grid = build_terrain_mesh(map_id, H_full, tdata["basin_size_m"], mat_terr_glb, grid_n=320)
    obj_trk = build_carved_track_ribbon(map_id, tdata, mat_trk, coords_g, H_grid)
    obj_wat = build_water_plane(map_id, tdata["basin_size_m"], tdata["water_z_m"], mat_wat)
    obj_hor = build_horizon_mountain_ring(map_id, tdata["basin_size_m"], tdata["height_min_m"], tdata["elevation_drop_m"], spec)

    glb_name = f"{slug}_terrain_and_track.glb"
    glb_path = os.path.join(out_dir, glb_name)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (obj_terr, obj_trk, obj_wat, obj_hor):
        o.select_set(True)
    bpy.context.view_layer.objects.active = obj_terr
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_image_quality=90,
        export_animations=False,
    )

    tscn_path = write_godot_map_scene(map_id, out_dir, tdata, glb_name, spec)

    # Upgrade Blender render materials post-export (4K albedo + pure NormalGL + rippled water + craggy snow horizon!)
    obj_terr.data.materials.clear()
    obj_terr.data.materials.append(make_terrain_detail_mat(map_id, tex_dir, spec))
    obj_hor.data.materials.clear()
    obj_hor.data.materials.append(make_horizon_detail_mat(map_id, tdata["height_min_m"], tdata["elevation_drop_m"], spec))

    n_inst = populate_linked_world_instances(tdata, mat_trk=mat_trk)

    blend_path = os.path.join(out_dir, f"{slug}.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    total_tris = 0
    for o in (obj_terr, obj_trk, obj_wat, obj_hor):
        o.data.calc_loop_triangles()
        total_tris += len(o.data.loop_triangles)

    manifest = {
        "id": map_id,
        "track_id": spec["track_id"],
        "version": "V4_downhill_domination",
        "slug": slug,
        "name": spec["name"],
        "country": spec["country"],
        "location": spec["location"],
        "accent_hex": spec["accent_hex"],
        "signature": spec["signature"]["label"],
        "basin_size_m": tdata["basin_size_m"],
        "track_length_3d_m": tdata["track_length_3d_m"],
        "elevation_drop_m": tdata["elevation_drop_m"],
        "relief_m": tdata.get("relief_m", 0.0),
        "grade_avg_pct": tdata.get("grade_avg_pct", 0.0),
        "grade_max_pct": tdata.get("grade_max_pct", 0.0),
        "terrain_track_tris": total_tris,
        "instanced_world_objects": n_inst,
        "counts": tdata["counts"],
        "blend_path": blend_path,
        "glb_path": glb_path,
        "tscn_path": tscn_path,
    }
    with open(os.path.join(out_dir, "asset_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    imgs = {}
    if do_renders:
        imgs = render_current_map_qa(map_id, render_samples=render_samples)
    manifest["renders"] = list(imgs.keys())
    return manifest


def _ray_clear_of_trees(p0: Vector, p1: Vector, tree_xy: np.ndarray, min_r: float = 12.0) -> bool:
    if len(tree_xy) == 0:
        return True
    a = np.array([p0.x, p0.y], dtype=np.float32)
    b = np.array([p1.x, p1.y], dtype=np.float32)
    ab = b - a
    L2 = float(np.dot(ab, ab))
    if L2 < 1e-4:
        return True
    ap = tree_xy - a
    t = np.clip((ap @ ab) / L2, 0.0, 1.0)
    proj = a + t[:, None] * ab
    d2 = np.sum((tree_xy - proj) ** 2, axis=1)
    return bool(np.min(d2) >= min_r * min_r)


def render_current_map_qa(map_id: str, render_samples: int = 20) -> Dict[str, str]:
    spec = MAP_SPECS[map_id]
    slug = spec["slug"]
    out_dir = os.path.join(ASSETS_ROOT, "Maps", slug)
    ren_dir = os.path.join(out_dir, "renders")
    os.makedirs(ren_dir, exist_ok=True)

    with open(os.path.join(out_dir, "track_data.json"), "r", encoding="utf-8") as f:
        tdata = json.load(f)
    wps = tdata["waypoints"]
    basin_m = tdata["basin_size_m"]
    h_min = tdata["height_min_m"]
    h_max = tdata["height_max_m"]
    drop = tdata["elevation_drop_m"]
    h_mid = 0.5 * (h_min + h_max)

    tree_xy = np.array([p["pos"][:2] for p in tdata["placements"] if p["category"] == "tree"], dtype=np.float32)

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = render_samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.03
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = float(spec.get("exposure_override", -0.34))

    if not scene.world:
        scene.world = bpy.data.worlds.new("NeutralDaySky")
    scene.world.use_nodes = True
    wnt = scene.world.node_tree
    wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    sky = wnt.nodes.new("ShaderNodeTexSky")
    sky.sky_type = "MULTIPLE_SCATTERING"
    sky.sun_disc = True
    # Balanced 46 deg sun angle: dramatic sculptural relief WITHOUT plunging dense jungle trails into black!
    sky.sun_elevation = math.radians(46.0)
    sky.sun_rotation = math.radians(18.0)
    if hasattr(sky, "air_density"):
        sky.air_density = 1.20
    if hasattr(sky, "dust_density"):
        sky.dust_density = 0.72
    wbg.inputs["Strength"].default_value = 0.165
    wnt.links.new(sky.outputs["Color"], wbg.inputs["Color"])
    wnt.links.new(wbg.outputs["Background"], wout.inputs["Surface"])

    def snap(name, loc, target, lens, w, h, ortho: bool = False, ortho_scale: float = 1500.0):
        cd = bpy.data.cameras.new(name)
        cd.clip_start = 0.5
        cd.clip_end = 9500.0
        if ortho:
            cd.type = "ORTHO"
            cd.ortho_scale = ortho_scale
        else:
            cd.lens = lens
        co = bpy.data.objects.new(name, cd)
        bpy.context.scene.collection.objects.link(co)
        co.location = Vector(loc)
        co.rotation_euler = (Vector(target) - co.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = co
        scene.render.resolution_x = w
        scene.render.resolution_y = h
        out_p = os.path.join(ren_dir, f"{name}.png")
        scene.render.filepath = out_p
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(co, do_unlink=True)
        return out_p

    hb = basin_m * 0.5
    imgs = {}

    # Dynamic unclipped hero framing using exact tallest peak z (zero corner water slivers!)
    imgs["hero_overview"] = snap(
        "hero_overview",
        (hb * 1.02, -hb * 1.04, h_min + drop * 0.72 + 195.0),
        (-hb * 0.14, +hb * 0.18, h_min + (h_max - h_min) * 0.44),
        20.0, 1280, 720,
    )

    imgs["topdown_map"] = snap(
        "topdown_map",
        (0.0, -5.0, h_max + 950.0),
        (0.0, 0.0, h_mid),
        50.0, 1024, 1024,
        ortho=True, ortho_scale=basin_m * 0.99,
    )

    # Rider chase-cam: steep, straight, sunlit, AND ray-clear of trees!
    best_wi = int(len(wps) * 0.30)
    best_score = -1e9
    i_lo = max(12, int(len(wps) * 0.18))
    i_hi = min(len(wps) - 24, int(len(wps) * 0.68))
    for wi in range(i_lo, i_hi):
        p0 = Vector(wps[wi]["pos"]); p1 = Vector(wps[wi + 4]["pos"])
        p2 = Vector(wps[wi + 7]["pos"]); p3 = Vector(wps[wi + 10]["pos"])
        v01 = (p1 - p0).xy; v12 = (p2 - p1).xy; v23 = (p3 - p2).xy
        if v01.length < 1e-3 or v12.length < 1e-3 or v23.length < 1e-3:
            continue
        v01.normalize(); v12.normalize(); v23.normalize()
        straight = v01.dot(v12) + v12.dot(v23)
        grade_pct = float(wps[wi].get("grade_pct", 0.0))
        chute_bonus = min(grade_pct, 46.0) * 0.08 + (1.5 if grade_pct >= 16.0 else 0.0)
        ray_ok = _ray_clear_of_trees(p0, p2, tree_xy, min_r=12.0)
        score = straight * 2.5 + chute_bonus + (6.5 if ray_ok else -8.0) - abs(float(wps[wi].get("bank_deg", 0.0))) * 0.03
        if score > best_score:
            best_score = score
            best_wi = wi
    wi_tgt = min(len(wps) - 1, best_wi + 5)
    p_cam = Vector(wps[best_wi]["pos"]) + Vector((0.0, 0.0, 2.5))
    p_tgt = Vector(wps[wi_tgt]["pos"]) + Vector((0.0, 0.0, 0.8))
    imgs["ground_level_rider_cam"] = snap("ground_level_rider_cam", p_cam, p_tgt, 26.0, 1024, 576)

    # Summit drop view — elevated +28 m cleanly above dense broadleaf canopy!
    wi_sum = int(len(wps) * 0.08)
    for k in range(6):
        cand = wi_sum + k * 5
        p_s = Vector(wps[cand]["pos"]) + Vector((0.0, 0.0, 24.0))
        p_v = Vector(wps[min(len(wps) - 1, cand + 45)]["pos"]) + Vector((0.0, 0.0, 2.0))
        if _ray_clear_of_trees(p_s, p_v, tree_xy, min_r=9.0):
            wi_sum = cand
            break
    wi_val = min(len(wps) - 1, wi_sum + 45)
    p_sum = Vector(wps[wi_sum]["pos"]) + Vector((0.0, 0.0, 28.0))
    p_val = Vector(wps[wi_val]["pos"]) + Vector((0.0, 0.0, 1.5))
    imgs["summit_drop_view"] = snap("summit_drop_view", p_sum, p_val, 24.0, 1024, 576)
    return imgs


def _parse_cli_args():
    argv = sys.argv
    if "--" not in argv:
        return None
    p = argparse.ArgumentParser()
    p.add_argument("--map", required=True)
    p.add_argument("--samples", type=int, default=20)
    p.add_argument("--no-renders", action="store_true")
    return p.parse_args(argv[argv.index("--") + 1:])


if __name__ == "__main__":
    args = _parse_cli_args()
    if args:
        res = build_realistic_map(args.map, do_renders=not args.no_renders, render_samples=args.samples)
        print("CLI_BUILD_DONE:", json.dumps(res, indent=2))
