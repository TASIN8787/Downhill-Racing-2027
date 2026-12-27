"""Reusable 3D Realistic Vegetation (16 Species) & Geological Rock (4 Families) Asset Library Builder.

Creates game-ready, GPU-MultiMesh-friendly (.glb + .blend) realistic flora and rocks for all 6 biomes
of Downhill Racing 2027 using genuine branching bark trunks, curved alpha-clipped botanical foliage
cards, multi-octave fractured geological rock sculpting, and CC0 AmbientCG 2K PBR textures.
"""

from __future__ import annotations

import json
import math
import os
import random
from typing import Dict, List, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise

PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
HDRI_PATH = r"C:\Antigravity\WindowsGames\_AssetLibrary\hdri_cc0\studio_small_09_1k.hdr"
SHARED_TEX = r"C:\Antigravity\Downhill Racing 2027\Assets\Environment\_SharedTextures"
ENV_ROOT = r"C:\Antigravity\Downhill Racing 2027\Assets\Environment"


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


def make_pbr_mat(name: str, pbr_id: str, tint=(1.0, 1.0, 1.0), uv_scale: float = 1.0, rough_mult: float = 1.0, nrm_str: float = 0.85) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Specular IOR Level"].default_value = 0.25
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

    folder = os.path.join(PBR_ROOT, pbr_id)
    col_p = os.path.join(folder, f"{pbr_id}_2K-PNG_Color.png")
    nrm_p = os.path.join(folder, f"{pbr_id}_2K-PNG_NormalGL.png")
    rgh_p = os.path.join(folder, f"{pbr_id}_2K-PNG_Roughness.png")

    tc_img = nt.nodes.new("ShaderNodeTexImage")
    c_img = bpy.data.images.load(col_p, check_existing=True)
    if max(c_img.size) > 512:
        c_img.scale(512, 512)
    try:
        c_img.pack()
    except Exception:
        pass
    tc_img.image = c_img
    nt.links.new(mp.outputs["Vector"], tc_img.inputs["Vector"])
    if tint != (1.0, 1.0, 1.0):
        # Bake clean tint into a compact copy image so glTF 2.0 exports exact tint with ZERO unsupported MixRGB nodes!
        import numpy as np
        w, h = c_img.size[0], c_img.size[1]
        px = np.array(c_img.pixels[:], dtype=np.float32).reshape((h, w, 4))
        px[:, :, 0] = np.clip(px[:, :, 0] * tint[0], 0.0, 1.0)
        px[:, :, 1] = np.clip(px[:, :, 1] * tint[1], 0.0, 1.0)
        px[:, :, 2] = np.clip(px[:, :, 2] * tint[2], 0.0, 1.0)
        tinted = bpy.data.images.new(f"{name}_Col", width=w, height=h, alpha=False)
        tinted.pixels.foreach_set(px.ravel())
        tinted.pack()
        tc_img.image = tinted
    nt.links.new(tc_img.outputs["Color"], bsdf.inputs["Base Color"])

    if os.path.exists(nrm_p):
        tn = nt.nodes.new("ShaderNodeTexImage")
        n_img = bpy.data.images.load(nrm_p, check_existing=True)
        if max(n_img.size) > 512:
            n_img.scale(512, 512)
        n_img.colorspace_settings.name = "Non-Color"
        try:
            n_img.pack()
        except Exception:
            pass
        tn.image = n_img
        nt.links.new(mp.outputs["Vector"], tn.inputs["Vector"])
        nrm = nt.nodes.new("ShaderNodeNormalMap")
        nrm.inputs["Strength"].default_value = nrm_str
        nt.links.new(tn.outputs["Color"], nrm.inputs["Color"])
        nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

    if os.path.exists(rgh_p) and abs(rough_mult - 1.0) < 0.05:
        tr = nt.nodes.new("ShaderNodeTexImage")
        r_img = bpy.data.images.load(rgh_p, check_existing=True)
        if max(r_img.size) > 512:
            r_img.scale(512, 512)
        r_img.colorspace_settings.name = "Non-Color"
        try:
            r_img.pack()
        except Exception:
            pass
        tr.image = r_img
        nt.links.new(mp.outputs["Vector"], tr.inputs["Vector"])
        nt.links.new(tr.outputs["Color"], bsdf.inputs["Roughness"])
    else:
        bsdf.inputs["Roughness"].default_value = max(0.35, min(0.95, 0.82 * rough_mult))
    return mat


def make_foliage_card_mat(name: str, png_name: str, rough_val: float = 0.62) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough_val
    bsdf.inputs["Specular IOR Level"].default_value = 0.22
    if "Subsurface Weight" in bsdf.inputs:
        bsdf.inputs["Subsurface Weight"].default_value = 0.15
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    ti = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(os.path.join(SHARED_TEX, png_name), check_existing=True)
    try:
        img.pack()
    except Exception:
        pass
    ti.image = img
    nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(ti.outputs["Alpha"], bsdf.inputs["Alpha"])
    if hasattr(mat, "blend_method"):
        mat.blend_method = "CLIP"
    if hasattr(mat, "alpha_threshold"):
        mat.alpha_threshold = 0.42
    mat.use_backface_culling = False
    return mat


# ==============================================================================
# Organic Branching Trunk & Curved Foliage Card Primitives
# ==============================================================================
def add_tapered_branch(bm: bmesh.types.BMesh, pts: List[Vector], r0: float, r1: float, segs: int = 8, flare_base: float = 1.0) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    rings = []
    n = len(pts)
    u_vec = Vector((1.0, 0.0, 0.0))
    for i, pt in enumerate(pts):
        t = i / float(max(1, n - 1))
        tan = (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        if abs(tan.dot(u_vec)) > 0.9:
            u_vec = Vector((0.0, 1.0, 0.0))
        u_cur = (u_vec - tan * tan.dot(u_vec)).normalized()
        v_cur = tan.cross(u_cur).normalized()
        u_vec = u_cur
        rad = r0 * (1.0 - t) + r1 * t
        if i == 0 and flare_base > 1.0:
            rad *= flare_base
        ring = []
        for j in range(segs):
            ang = 2.0 * math.pi * j / segs
            bump = 1.0 + (0.14 * math.sin(ang * 4.0) if (i == 0 and flare_base > 1.1) else 0.0)
            ring.append(bm.verts.new(pt + (u_cur * math.cos(ang) + v_cur * math.sin(ang)) * (rad * bump)))
        rings.append((ring, t))

    for i in range(n - 1):
        r_a, ta = rings[i]
        r_b, tb = rings[i + 1]
        for j in range(segs):
            jn = (j + 1) % segs
            f = bm.faces.new((r_a[j], r_a[jn], r_b[jn], r_b[j]))
            u0, u1 = j / float(segs), (j + 1) / float(segs)
            uvs = [(u0, ta * 3.0), (u1, ta * 3.0), (u1, tb * 3.0), (u0, tb * 3.0)]
            for lp, uv in zip(f.loops, uvs):
                lp[uv_layer].uv = uv


def add_curved_foliage_card(
    bm: bmesh.types.BMesh,
    origin: Vector,
    dir_fwd: Vector,
    up_vec: Vector,
    length: float,
    width: float,
    arch_drop: float = 0.25,
    cup_bend: float = 0.14,
    segs_l: int = 3,
) -> None:
    """Add a 3D arched, cupped alpha botanical branch/frond card (NOT flat billboards — rich 3D volume!)."""
    uv_layer = bm.loops.layers.uv.verify()
    fwd = dir_fwd.normalized()
    right = fwd.cross(up_vec)
    if right.length < 1e-4:
        right = fwd.cross(Vector((1.0, 0.0, 0.0)))
    right.normalize()
    up = right.cross(fwd).normalized()

    grid = []
    for i in range(segs_l + 1):
        v = i / float(segs_l)
        drop = -arch_drop * (v * v) * length
        row = []
        for j, u in enumerate((0.0, 0.5, 1.0)):
            lat = (u - 0.5) * width
            cup = -cup_bend * abs(u - 0.5) * width
            pos = origin + fwd * (v * length) + right * lat + up * (drop + cup)
            row.append((bm.verts.new(pos), u, v))
        grid.append(row)

    for i in range(segs_l):
        for j in range(2):
            v00, u00, w00 = grid[i][j]
            v10, u10, w10 = grid[i][j + 1]
            v11, u11, w11 = grid[i + 1][j + 1]
            v01, u01, w01 = grid[i + 1][j]
            f = bm.faces.new((v00, v10, v11, v01))
            for lp, uv in zip(f.loops, ((u00, w00), (u10, w10), (u11, w11), (u01, w01))):
                lp[uv_layer].uv = uv


def add_foliage_cluster_3d(bm: bmesh.types.BMesh, center: Vector, radius: float, rng: random.Random, n_cards: int = 9) -> None:
    """Spawn an organic intersecting 3D burst of curved botanical leaf cards around a bough tip."""
    for k in range(n_cards):
        az = (2.0 * math.pi * k / n_cards) + rng.uniform(-0.38, 0.38)
        el = rng.uniform(-0.42, 0.78)
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))).normalized()
        up_jitter = Vector((rng.uniform(-0.48, 0.48), rng.uniform(-0.48, 0.48), rng.uniform(0.55, 1.0))).normalized()
        orig = center - d * (radius * 0.28)
        L = radius * rng.uniform(0.95, 1.38)
        W = L * rng.uniform(0.84, 1.12)
        add_curved_foliage_card(bm, orig, d, up_jitter, L, W, arch_drop=rng.uniform(0.14, 0.32), cup_bend=rng.uniform(0.12, 0.22), segs_l=2)


# ==============================================================================
# Species Builders (16 Flora + 4 Geological Rock Families)
# ==============================================================================
def build_broadleaf_tree(name: str, height: float, crown_r: float, trunk_r: float, bark_id: str, bark_tint, leaf_png: str, seed: int, gnarled: float = 0.22, n_limbs: int = 6):
    rng = random.Random(seed)
    bm_t = bmesh.new()
    bm_l = bmesh.new()

    # Main trunk rising to ~45% height with natural organic lean/curve
    trunk_h = height * 0.48
    t_pts = [
        Vector((0, 0, -0.15)),
        Vector((rng.uniform(-0.15, 0.15) * gnarled, rng.uniform(-0.15, 0.15) * gnarled, trunk_h * 0.35)),
        Vector((rng.uniform(-0.28, 0.28) * gnarled, rng.uniform(-0.28, 0.28) * gnarled, trunk_h * 0.72)),
        Vector((rng.uniform(-0.22, 0.22) * gnarled, rng.uniform(-0.22, 0.22) * gnarled, trunk_h)),
    ]
    add_tapered_branch(bm_t, t_pts, trunk_r, trunk_r * 0.56, segs=9, flare_base=1.45)

    # Primary & secondary spreading limbs + dense layered 3D botanical leaf-card clusters
    crown_top = t_pts[-1]
    for i in range(n_limbs):
        az = (2.0 * math.pi * i / n_limbs) + rng.uniform(-0.28, 0.28)
        start_z = trunk_h * rng.uniform(0.68, 1.0)
        p0 = t_pts[-2].lerp(crown_top, (start_z - trunk_h * 0.65) / max(0.2, trunk_h * 0.35))
        reach = crown_r * rng.uniform(0.75, 1.15)
        end_z = height * rng.uniform(0.66, 0.96)
        mid = p0 + Vector((math.cos(az) * reach * 0.52, math.sin(az) * reach * 0.52, (end_z - p0.z) * 0.58))
        tip = p0 + Vector((math.cos(az) * reach, math.sin(az) * reach, end_z - p0.z))
        add_tapered_branch(bm_t, [p0, mid, tip], trunk_r * 0.46, trunk_r * 0.14, segs=6)
        add_foliage_cluster_3d(bm_l, tip, crown_r * 0.62, rng, n_cards=9)
        add_foliage_cluster_3d(bm_l, mid.lerp(tip, 0.55) + Vector((0, 0, crown_r * 0.15)), crown_r * 0.52, rng, n_cards=7)

    # Central crown apex
    apex = crown_top + Vector((0, 0, height * 0.44))
    add_tapered_branch(bm_t, [crown_top, crown_top.lerp(apex, 0.5), apex], trunk_r * 0.45, trunk_r * 0.12, segs=6)
    add_foliage_cluster_3d(bm_l, apex, crown_r * 0.70, rng, n_cards=10)

    mat_b = make_pbr_mat(f"{name}_Bark", bark_id, tint=bark_tint, uv_scale=1.5, nrm_str=0.95)
    mat_l = make_foliage_card_mat(f"{name}_Leaves", leaf_png)
    return [(bm_t, mat_b), (bm_l, mat_l)]


def build_conifer_tree(name: str, height: float, base_r: float, trunk_r: float, leaf_png: str, seed: int, tiers: int = 11, droop: float = 0.25, high_crown: float = 0.18):
    rng = random.Random(seed)
    bm_t = bmesh.new()
    bm_l = bmesh.new()

    t_pts = [Vector((0, 0, -0.2)), Vector((0.08, -0.05, height * 0.35)), Vector((-0.05, 0.06, height * 0.72)), Vector((0, 0, height * 0.96))]
    add_tapered_branch(bm_t, t_pts, trunk_r, trunk_r * 0.12, segs=8, flare_base=1.35)

    for ti in range(tiers):
        frac = ti / float(max(1, tiers - 1))  # 0 = bottom tier, 1 = spire top
        z_jitter = rng.uniform(-0.025, 0.025) * height
        z = height * (high_crown + frac * (0.94 - high_crown)) + z_jitter
        tier_r = base_r * ((1.0 - frac * 0.72) ** 0.80) * rng.uniform(0.86, 1.18)
        n_boughs = max(4, int(round(7 - frac * 3)))
        rot_off = ti * 0.72 + rng.uniform(-0.22, 0.22)
        for bi in range(n_boughs):
            az = rot_off + 2.0 * math.pi * bi / n_boughs + rng.uniform(-0.24, 0.24)
            d_horiz = Vector((math.cos(az), math.sin(az), 0.0))
            tangent = Vector((-math.sin(az), math.cos(az), 0.0))
            elev_ang = rng.uniform(-0.24, 0.26)
            b_vec = (d_horiz * math.cos(elev_ang) + Vector((0, 0, math.sin(elev_ang)))).normalized()
            p0 = Vector((0, 0, z + rng.uniform(-0.18, 0.18)))
            p_tip = p0 + b_vec * tier_r + Vector((0, 0, -droop * tier_r * 0.26))
            if ti < tiers - 2 and bi % 2 == 0:
                add_tapered_branch(bm_t, [p0, p0.lerp(p_tip, 0.70)], trunk_r * (0.28 - 0.16 * frac), 0.025, segs=5)
            b_dir = (p_tip - p0).normalized()
            # Primary pitched needle bough card (NOT flat horizontal pancakes!)
            up_tilt = (Vector((0, 0, 1)) + tangent * rng.uniform(-0.55, 0.55)).normalized()
            add_curved_foliage_card(bm_l, p0 + d_horiz * (trunk_r * 0.28), b_dir, up_tilt, tier_r * 1.16, tier_r * 0.82, arch_drop=droop * rng.uniform(0.7, 1.25), cup_bend=0.22, segs_l=3)
            # Diagonal intersecting 3D volume card for rich evergreen silhouette from side/below
            diag_up = (Vector((0, 0, 0.55)) + tangent * (0.85 if (bi % 2 == 0) else -0.85)).normalized()
            diag_dir = (b_dir + Vector((0, 0, rng.uniform(-0.25, 0.30)))).normalized()
            add_curved_foliage_card(bm_l, p0 + d_horiz * (tier_r * 0.16), diag_dir, diag_up, tier_r * 0.96, tier_r * 0.62, arch_drop=droop * 0.65, cup_bend=0.18, segs_l=2)
            # Tip needle rosette cluster for ragged natural conifer outline
            if ti < tiers - 1:
                add_curved_foliage_card(bm_l, p0.lerp(p_tip, 0.58), (b_dir + tangent * 0.35).normalized(), Vector((0, 0, 1)), tier_r * 0.55, tier_r * 0.48, arch_drop=0.22, cup_bend=0.16, segs_l=2)

    # Top leader tuft (dense 3D spire crown)
    add_foliage_cluster_3d(bm_l, Vector((0, 0, height * 0.95)), base_r * 0.32, rng, n_cards=7)
    add_foliage_cluster_3d(bm_l, Vector((0, 0, height * 0.89)), base_r * 0.36, rng, n_cards=5)
    mat_b = make_pbr_mat(f"{name}_Bark", "Bark007", tint=(0.82, 0.72, 0.65), uv_scale=1.6)
    mat_l = make_foliage_card_mat(f"{name}_Needles", leaf_png)
    return [(bm_t, mat_b), (bm_l, mat_l)]


def build_araucaria_pine(name: str, seed: int = 303):
    """Iconic Brazilian Paraná Pine (Araucaria angustifolia) with tall clear trunk & upturned candelabra umbrella crown!"""
    rng = random.Random(seed)
    bm_t = bmesh.new()
    bm_l = bmesh.new()
    H = 16.0
    add_tapered_branch(bm_t, [Vector((0, 0, -0.2)), Vector((0.06, 0.04, 6.0)), Vector((-0.04, 0.02, 12.0)), Vector((0, 0, H))], 0.34, 0.10, segs=9, flare_base=1.32)

    # Two high candelabra whorls at 74% & 92% height curving OUT then UP like candle holders!
    for z_w, n_br, reach, tuft_r in ((H * 0.72, 6, 4.4, 1.55), (H * 0.87, 7, 4.9, 1.65), (H * 0.96, 5, 2.8, 1.45)):
        for i in range(n_br):
            az = (2.0 * math.pi * i / n_br) + z_w * 0.4 + rng.uniform(-0.15, 0.15)
            dh = Vector((math.cos(az), math.sin(az), 0.0))
            p0 = Vector((0, 0, z_w))
            p1 = p0 + dh * (reach * 0.48) + Vector((0, 0, -0.35))
            p2 = p0 + dh * (reach * 0.85) + Vector((0, 0, 0.25))
            p3 = p0 + dh * reach + Vector((0, 0, 1.05))
            add_tapered_branch(bm_t, [p0, p1, p2, p3], 0.11, 0.035, segs=6)
            # Signature thick tufted candelabra foliage rosette at the upturned branch tip!
            add_foliage_cluster_3d(bm_l, p3 + Vector((0, 0, 0.25)), tuft_r * 1.15, rng, n_cards=7)
            for k in range(5):
                ka = 2.0 * math.pi * k / 5.0
                kd = Vector((math.cos(ka), math.sin(ka), 0.18)).normalized()
                add_curved_foliage_card(bm_l, p3 - kd * 0.25, kd, Vector((0, 0, 1)), tuft_r * 1.15, tuft_r * 0.92, arch_drop=0.14, cup_bend=-0.16, segs_l=2)

    add_foliage_cluster_3d(bm_l, Vector((0, 0, H + 0.45)), 1.65, rng, n_cards=7)
    mat_b = make_pbr_mat(f"{name}_Bark", "Bark007", tint=(0.74, 0.64, 0.56), uv_scale=1.8)
    mat_l = make_foliage_card_mat(f"{name}_Needles", "leaf_araucaria.png")
    return [(bm_t, mat_b), (bm_l, mat_l)]


def build_bamboo_grove(name: str, seed: int = 202):
    """Bandarban Melocanna bamboo grove: 11 tall arching segmented green bamboo culms + feathery drooping leaf clusters!"""
    rng = random.Random(seed)
    bm_c = bmesh.new()
    bm_l = bmesh.new()

    for i in range(11):
        az = (2.0 * math.pi * i / 11.0) + rng.uniform(-0.25, 0.25)
        base_r = rng.uniform(0.15, 0.95)
        bx, by = math.cos(az) * base_r, math.sin(az) * base_r
        H = rng.uniform(7.5, 11.2)
        lean = rng.uniform(1.2, 2.6)
        pts = []
        for s in range(7):
            t = s / 6.0
            curve = (t ** 2.2) * lean
            pts.append(Vector((bx + math.cos(az) * curve, by + math.sin(az) * curve, -0.1 + t * H)))
        add_tapered_branch(bm_c, pts, rng.uniform(0.042, 0.058), 0.015, segs=7)
        # Feathery bamboo leaf sprays along upper 45% of each arching culm
        for sp_t in (0.62, 0.78, 0.94):
            idx = min(len(pts) - 1, int(sp_t * (len(pts) - 1)))
            p_node = pts[idx]
            for k in range(3):
                ka = az + rng.uniform(-1.4, 1.4)
                kd = Vector((math.cos(ka), math.sin(ka), rng.uniform(-0.2, 0.35))).normalized()
                add_curved_foliage_card(bm_l, p_node, kd, Vector((0, 0, 1)), rng.uniform(1.4, 2.1), rng.uniform(1.0, 1.5), arch_drop=0.45, cup_bend=0.14, segs_l=3)

    mat_c = make_pbr_mat(f"{name}_Culm", "Bark012", tint=(0.56, 0.72, 0.36), uv_scale=2.0, rough_mult=0.72)
    mat_l = make_foliage_card_mat(f"{name}_Leaves", "leaf_bamboo.png")
    return [(bm_c, mat_c), (bm_l, mat_l)]


def build_tree_fern(name: str, seed: int = 205):
    """Giant Cyathea / Dicksonia tree fern with rough fibrous trunk & 12 sweeping curved 3D pinnate fronds!"""
    rng = random.Random(seed)
    bm_t = bmesh.new()
    bm_l = bmesh.new()
    H = 2.65
    add_tapered_branch(bm_t, [Vector((0, 0, -0.1)), Vector((0.06, -0.04, H * 0.5)), Vector((0.02, 0.02, H))], 0.18, 0.12, segs=8, flare_base=1.3)
    top = Vector((0.02, 0.02, H))
    for i in range(12):
        az = (2.0 * math.pi * i / 12.0) + rng.uniform(-0.12, 0.12)
        el = 0.58 if (i % 2 == 0) else 0.28
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))).normalized()
        add_curved_foliage_card(bm_l, top, d, Vector((0, 0, 1)), rng.uniform(1.85, 2.35), rng.uniform(0.95, 1.25), arch_drop=0.58, cup_bend=0.15, segs_l=4)
    mat_b = make_pbr_mat(f"{name}_Trunk", "Bark007", tint=(0.55, 0.44, 0.34), uv_scale=2.2)
    mat_l = make_foliage_card_mat(f"{name}_Fronds", "leaf_tree_fern.png")
    return [(bm_t, mat_b), (bm_l, mat_l)]


def build_banana_plant(name: str, seed: int = 206):
    """Tropical Musa banana clump with green pseudostems & broad arched split leaves!"""
    rng = random.Random(seed)
    bm_t = bmesh.new()
    bm_l = bmesh.new()
    for ci, (ox, oy, h) in enumerate(((0.0, 0.0, 2.1), (0.35, 0.25, 1.55), (-0.30, 0.22, 1.35))):
        p0, p1 = Vector((ox, oy, -0.08)), Vector((ox * 1.25, oy * 1.25, h))
        add_tapered_branch(bm_t, [p0, p0.lerp(p1, 0.5), p1], 0.14, 0.08, segs=7)
        n_lf = 7 if ci == 0 else 5
        for k in range(n_lf):
            az = 2.0 * math.pi * k / n_lf + ci * 0.9 + rng.uniform(-0.2, 0.2)
            el = rng.uniform(0.30, 0.72)
            d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))).normalized()
            add_curved_foliage_card(bm_l, p1, d, Vector((0, 0, 1)), rng.uniform(1.55, 2.15), rng.uniform(0.68, 0.88), arch_drop=0.55, cup_bend=0.18, segs_l=4)
    mat_b = make_pbr_mat(f"{name}_Stem", "Bark012", tint=(0.52, 0.70, 0.36), uv_scale=1.5)
    mat_l = make_foliage_card_mat(f"{name}_Blades", "leaf_banana.png", rough_val=0.45)
    return [(bm_t, mat_b), (bm_l, mat_l)]


def build_shrub_or_grass(name: str, png_name: str, radius: float, height: float, n_cards: int, seed: int):
    rng = random.Random(seed)
    bm_l = bmesh.new()
    is_grass = "grass" in name.lower() or "tussock" in name.lower()

    if is_grass:
        # Dense 3D radiating arched grass blade clumps rooted -0.20 m into slope
        n_clumps = max(18, n_cards * 3)
        for i in range(n_clumps):
            az = (2.0 * math.pi * i / n_clumps) + rng.uniform(-0.22, 0.22)
            r_off = rng.uniform(0.0, radius * 0.42)
            orig = Vector((math.cos(az) * r_off, math.sin(az) * r_off, -0.20))
            el = rng.uniform(0.52, 1.25)
            d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))).normalized()
            up = Vector((-math.sin(az), math.cos(az), rng.uniform(0.15, 0.55))).normalized()
            add_curved_foliage_card(bm_l, orig, d, up, height * rng.uniform(0.82, 1.35), radius * rng.uniform(0.45, 0.72), arch_drop=rng.uniform(0.28, 0.52), cup_bend=0.16, segs_l=3)
        return [(bm_l, make_foliage_card_mat(f"{name}_Mat", png_name))]

    # Woody branching shrub stems rooted -0.25 m underground + dense 3D multi-ring foliage dome!
    bm_s = bmesh.new()
    n_stems = 6
    for si in range(n_stems):
        az = (2.0 * math.pi * si / n_stems) + rng.uniform(-0.30, 0.30)
        reach = radius * rng.uniform(0.42, 0.78)
        top_z = height * rng.uniform(0.52, 0.88)
        p0 = Vector((math.cos(az) * 0.08, math.sin(az) * 0.08, -0.25))
        p1 = Vector((math.cos(az) * reach * 0.45, math.sin(az) * reach * 0.45, top_z * 0.42))
        p2 = Vector((math.cos(az) * reach, math.sin(az) * reach, top_z))
        add_tapered_branch(bm_s, [p0, p1, p2], 0.048, 0.016, segs=5)
        # Crown burst on each woody twig
        for k in range(2):
            ka = az + rng.uniform(-0.85, 0.85)
            el = rng.uniform(0.10, 0.78)
            d = Vector((math.cos(ka) * math.cos(el), math.sin(ka) * math.cos(el), math.sin(el))).normalized()
            up_v = Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), 1.0)).normalized()
            add_curved_foliage_card(bm_l, p1.lerp(p2, 0.45) - d * 0.14, d, up_v, radius * rng.uniform(0.76, 1.06), radius * rng.uniform(0.68, 0.96), arch_drop=rng.uniform(0.16, 0.34), cup_bend=0.18, segs_l=2)

    # Multi-elevation outer & core dome cards (total ~20 intersecting 3D cards)
    for ring_el, cnt, r_sc in ((0.18, 5, 0.88), (0.62, 3, 0.76)):
        for j in range(cnt):
            az = (2.0 * math.pi * j / cnt) + ring_el * 1.9 + rng.uniform(-0.25, 0.25)
            el = ring_el + rng.uniform(-0.14, 0.18)
            d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))).normalized()
            up_v = (Vector((0, 0, 1)) + Vector((-math.sin(az), math.cos(az), 0.0)) * rng.uniform(-0.45, 0.45)).normalized()
            orig = Vector((math.cos(az) * radius * 0.12, math.sin(az) * radius * 0.12, height * 0.18 + ring_el * height * 0.22))
            add_curved_foliage_card(bm_l, orig, d, up_v, height * rng.uniform(0.65, 0.95) * r_sc, radius * rng.uniform(0.78, 1.08) * r_sc, arch_drop=rng.uniform(0.16, 0.30), cup_bend=0.18, segs_l=2)

    mat_s = make_pbr_mat(f"{name}_Stems", "Bark007", tint=(0.68, 0.56, 0.44), uv_scale=2.2)
    mat_l = make_foliage_card_mat(f"{name}_Mat", png_name)
    return [(bm_s, mat_s), (bm_l, mat_l)]


def build_geological_rock(name: str, pbr_id: str, tint, scale_xyz: Tuple[float, float, float], style: str, seed: int):
    """Sculpt realistic faceted/stratified multi-boulder rock formations using multi-octave 3D Voronoi & ridge noise!"""
    rng = random.Random(seed)
    bm = bmesh.new()
    # Cluster of 1 hero rock + 2 grounded companion rocks for natural mountain silhouette
    specs = [(Vector((0, 0, 0)), scale_xyz, 3), (Vector((scale_xyz[0] * 0.72, scale_xyz[1] * 0.35, -scale_xyz[2] * 0.18)), (scale_xyz[0] * 0.58, scale_xyz[1] * 0.62, scale_xyz[2] * 0.55), 2), (Vector((-scale_xyz[0] * 0.65, -scale_xyz[1] * 0.38, -scale_xyz[2] * 0.22)), (scale_xyz[0] * 0.48, scale_xyz[1] * 0.50, scale_xyz[2] * 0.45), 2)]

    for ci, (off, sc, sub) in enumerate(specs):
        ret = bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
        verts = ret["verts"]
        off_n = Vector((seed * 3.1 + ci * 7.3, seed * 1.7 - ci * 4.1, seed * 2.3))
        for v in verts:
            p = v.co.copy()
            # Base ellipsoid proportion
            p.x *= sc[0]
            p.y *= sc[1]
            p.z *= sc[2]
            # Multi-octave geological fracturing by rock type!
            n1 = noise.noise(p * 0.55 + off_n)
            n2 = noise.noise(p * 1.45 + off_n * 1.7)
            if style == "slate":
                # Sharp stepped horizontal/tilted slate cleavage ledges!
                step = math.floor((p.z + n1 * 0.35) * 3.2) / 3.2
                p.z = p.z * 0.55 + step * 0.45
                p += v.co.normalized() * (abs(n1) * 0.32 + n2 * 0.12)
            elif style == "limestone":
                # Sharp vertical Dolomite cleavage ridges & angular crevices
                ridge = 1.0 - abs(noise.noise(Vector((p.x * 0.9, p.y * 0.9, p.z * 0.25)) + off_n))
                p += v.co.normalized() * (ridge * 0.45 + n2 * 0.14)
            elif style == "sedimentary":
                # Smooth water-worn horizontal strata layers
                strata = math.sin(p.z * 7.5 + n1 * 2.2) * 0.10
                p += v.co.normalized() * (n1 * 0.26 + strata + n2 * 0.08)
            else:
                # Fractured Alpine Granite angular boulder planes
                ridge = 1.0 - abs(n1)
                p += v.co.normalized() * (ridge * 0.42 + n2 * 0.14)
            # Flatten underside gently so rock embeds naturally into mountain slopes
            if p.z < -sc[2] * 0.35:
                p.z = -sc[2] * 0.35 + (p.z + sc[2] * 0.35) * 0.25
            v.co = p + off + Vector((0, 0, sc[2] * 0.32))

    mat = make_pbr_mat(f"{name}_Mat", pbr_id, tint=tint, uv_scale=2.2, nrm_str=1.0)
    return [(bm, mat)]


def export_asset(parts: List[Tuple[bmesh.types.BMesh, bpy.types.Material]], asset_name: str, sub_folder: str) -> Dict[str, object]:
    out_dir = os.path.join(ENV_ROOT, sub_folder)
    os.makedirs(out_dir, exist_ok=True)

    objs = []
    for idx, (bm, mat) in enumerate(parts):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        mesh = bpy.data.meshes.new(f"{asset_name}_Part{idx}_Mesh")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(f"{asset_name}_Part{idx}", mesh)
        bpy.context.scene.collection.objects.link(obj)
        for p in obj.data.polygons:
            p.use_smooth = True
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        # Smart UV only if object didn't write explicit botanical/bark UVs (e.g. rocks)
        if not obj.data.uv_layers:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.01)
            bpy.ops.object.mode_set(mode="OBJECT")
        objs.append(obj)

    # Join into single clean multi-material mesh asset for GPU MultiMeshInstance3D!
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    hero = bpy.context.active_object
    hero.name = asset_name

    # Ground base cleanly at Z = 0.0 (preserve deeper root sink on shrubs/trees for steep slope embedding!)
    bpy.context.view_layer.update()
    zs = [v.co.z for v in hero.data.vertices]
    min_z, max_z = min(zs), max(zs)
    if min_z > 0.0 or min_z < -0.35:
        shift = -min_z - 0.12
        for v in hero.data.vertices:
            v.co.z += shift
    hero.data.calc_loop_triangles()
    tris = len(hero.data.loop_triangles)
    xs = [v.co.x for v in hero.data.vertices]
    ys = [v.co.y for v in hero.data.vertices]
    zs = [v.co.z for v in hero.data.vertices]

    has_alpha = any(
        (m is not None) and any(k in m.name.lower() for k in ("leaves", "needles", "fronds", "blades", "flora", "_mat"))
        and ("rock" not in m.name.lower())
        for m in hero.data.materials
    )
    img_fmt = "AUTO" if has_alpha else "JPEG"

    blend_p = os.path.join(out_dir, f"{asset_name}.blend")
    glb_p = os.path.join(out_dir, f"{asset_name}.glb")
    bpy.ops.wm.save_as_mainfile(filepath=blend_p)
    bpy.ops.export_scene.gltf(
        filepath=glb_p,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format=img_fmt,
        export_image_quality=88,
        export_animations=False,
    )
    return {
        "name": asset_name,
        "folder": sub_folder,
        "triangles": tris,
        "height_m": round(max(zs) - min(zs), 2),
        "width_m": round(max(max(xs) - min(xs), max(ys) - min(ys)), 2),
        "glb_path": glb_p,
        "blend_path": blend_p,
    }


def build_all_vegetation_and_rocks() -> List[Dict[str, object]]:
    """Build all 20 reusable Vegetation & Rock assets and export verified .glb + .blend files!"""
    catalog = [
        # 16 Flora species
        ("ENV_Tree_LengaBeech", "Vegetation", lambda: build_broadleaf_tree("ENV_Tree_LengaBeech", 8.5, 4.0, 0.34, "Bark007", (0.78, 0.74, 0.68), "leaf_beech_oak.png", 101, gnarled=0.45, n_limbs=6)),
        ("ENV_Tree_CoihueConifer", "Vegetation", lambda: build_conifer_tree("ENV_Tree_CoihueConifer", 14.5, 3.2, 0.32, "leaf_conifer_dark.png", 102, tiers=11, droop=0.22)),
        ("ENV_Tree_TropicalBroadleaf", "Vegetation", lambda: build_broadleaf_tree("ENV_Tree_TropicalBroadleaf", 13.0, 5.6, 0.46, "Bark012", (0.72, 0.66, 0.58), "leaf_tropical_canopy.png", 201, gnarled=0.28, n_limbs=7)),
        ("ENV_Tree_BambooGrove", "Vegetation", lambda: build_bamboo_grove("ENV_Tree_BambooGrove", 202)),
        ("ENV_Tree_TreeFern", "Vegetation", lambda: build_tree_fern("ENV_Tree_TreeFern", 205)),
        ("ENV_Tree_BananaPlant", "Vegetation", lambda: build_banana_plant("ENV_Tree_BananaPlant", 206)),
        ("ENV_Tree_AraucariaPine", "Vegetation", lambda: build_araucaria_pine("ENV_Tree_AraucariaPine", 303)),
        ("ENV_Tree_DeodarCedar", "Vegetation", lambda: build_conifer_tree("ENV_Tree_DeodarCedar", 18.0, 4.4, 0.44, "leaf_conifer_dark.png", 401, tiers=13, droop=0.34, high_crown=0.14)),
        ("ENV_Tree_BluePine", "Vegetation", lambda: build_conifer_tree("ENV_Tree_BluePine", 15.0, 3.1, 0.30, "leaf_blue_pine.png", 402, tiers=9, droop=0.18, high_crown=0.38)),
        ("ENV_Tree_AlpineLarch", "Vegetation", lambda: build_conifer_tree("ENV_Tree_AlpineLarch", 13.5, 3.0, 0.28, "leaf_alpine_larch.png", 501, tiers=11, droop=0.20, high_crown=0.20)),
        ("ENV_Tree_NorwaySpruce", "Vegetation", lambda: build_conifer_tree("ENV_Tree_NorwaySpruce", 15.5, 3.0, 0.30, "leaf_conifer_dark.png", 502, tiers=12, droop=0.30, high_crown=0.14)),
        ("ENV_Tree_SessileOak", "Vegetation", lambda: build_broadleaf_tree("ENV_Tree_SessileOak", 11.2, 5.2, 0.48, "Bark007", (0.75, 0.70, 0.64), "leaf_beech_oak.png", 601, gnarled=0.52, n_limbs=7)),
        ("ENV_Tree_SilverBirch", "Vegetation", lambda: build_broadleaf_tree("ENV_Tree_SilverBirch", 10.5, 3.2, 0.20, "Bark012", (1.35, 1.32, 1.28), "leaf_silver_birch.png", 602, gnarled=0.18, n_limbs=6)),
        ("ENV_Flora_Rhododendron", "Vegetation", lambda: build_shrub_or_grass("ENV_Flora_Rhododendron", "shrub_rhododendron.png", 1.35, 1.45, 7, 405)),
        ("ENV_Flora_HeatherBracken", "Vegetation", lambda: build_shrub_or_grass("ENV_Flora_HeatherBracken", "shrub_heather_bracken.png", 1.45, 0.95, 7, 605)),
        ("ENV_Flora_TussockGrass", "Vegetation", lambda: build_shrub_or_grass("ENV_Flora_TussockGrass", "grass_alpine_tussock.png", 1.10, 0.85, 6, 105)),
        # 4 Geological rock families
        ("ENV_Rock_GraniteBoulder", "Rocks", lambda: build_geological_rock("ENV_Rock_GraniteBoulder", "Rock020", (0.92, 0.90, 0.88), (2.2, 1.8, 1.45), "granite", 701)),
        ("ENV_Rock_SedimentaryOutcrop", "Rocks", lambda: build_geological_rock("ENV_Rock_SedimentaryOutcrop", "Rock028", (0.94, 0.92, 0.82), (2.4, 1.9, 1.25), "sedimentary", 702)),
        ("ENV_Rock_DolomiteLimestone", "Rocks", lambda: build_geological_rock("ENV_Rock_DolomiteLimestone", "Rock030", (1.15, 1.15, 1.12), (2.5, 1.8, 1.95), "limestone", 703)),
        ("ENV_Rock_LakeSlateSlab", "Rocks", lambda: build_geological_rock("ENV_Rock_LakeSlateSlab", "Rock035", (0.80, 0.84, 0.88), (2.6, 2.0, 1.15), "slate", 704)),
    ]

    results = []
    for name, folder, fn in catalog:
        clear_scene()
        parts = fn()
        info = export_asset(parts, name, folder)
        results.append(info)

    manifest_p = os.path.join(ENV_ROOT, "vegetation_rocks_manifest.json")
    with open(manifest_p, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    return results


def render_vegetation_rocks_showcase(render_samples: int = 20) -> str:
    """Load all 20 exported Vegetation & Rock .glb assets into a clean sunlit studio lineup & render showcase!"""
    manifest_p = os.path.join(ENV_ROOT, "vegetation_rocks_manifest.json")
    with open(manifest_p, "r", encoding="utf-8") as f:
        items = json.load(f)

    clear_scene()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = render_samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"

    if not scene.world:
        scene.world = bpy.data.worlds.new("CatalogWorld")
    scene.world.use_nodes = True
    wnt = scene.world.node_tree
    wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wenv = wnt.nodes.new("ShaderNodeTexEnvironment")
    wenv.image = bpy.data.images.load(HDRI_PATH, check_existing=True)
    wbg.inputs["Strength"].default_value = 0.95
    wnt.links.new(wenv.outputs["Color"], wbg.inputs["Color"])
    wnt.links.new(wbg.outputs["Background"], wout.inputs["Surface"])

    # Sun light
    sd = bpy.data.lights.new("Sun", type="SUN")
    sd.energy = 3.2
    so = bpy.data.objects.new("Sun", sd)
    bpy.context.scene.collection.objects.link(so)
    so.rotation_euler = Euler((math.radians(52), math.radians(15), math.radians(-35)), "XYZ")

    # Neutral matte studio floor
    bpy.ops.mesh.primitive_plane_add(size=180.0, location=(0, 0, 0))
    fl = bpy.context.active_object
    fmat = bpy.data.materials.new("CatFloor")
    fmat.use_nodes = True
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.14, 0.16, 0.14, 1.0)
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.92
    fl.data.materials.append(fmat)

    # Arrange 20 assets in 2 clean display rows (Back row: tall trees, Front row: shorter flora & 4 rock families!)
    back_row = [it for it in items if it["height_m"] >= 8.0]
    front_row = [it for it in items if it["height_m"] < 8.0]

    for row_i, (row_items, y_pos, spacing) in enumerate(((back_row, 14.0, 10.5), (front_row, 0.0, 6.2))):
        x0 = -0.5 * (len(row_items) - 1) * spacing
        for i, it in enumerate(row_items):
            bpy.ops.import_scene.gltf(filepath=it["glb_path"])
            imported = bpy.context.selected_objects
            for o in imported:
                o.location.x += x0 + i * spacing
                o.location.y += y_pos

    cd = bpy.data.cameras.new("CatalogCam")
    cd.lens = 38.0
    co = bpy.data.objects.new("CatalogCam", cd)
    bpy.context.scene.collection.objects.link(co)
    co.location = Vector((0.0, -48.0, 18.0))
    co.rotation_euler = (Vector((0.0, 8.0, 5.2)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 820
    out_img = os.path.join(ENV_ROOT, "VEGETATION_ROCKS_CATALOG.png")
    scene.render.filepath = out_img
    bpy.ops.render.render(write_still=True)
    return out_img
