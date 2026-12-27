"""Reusable 3D Track Infrastructure, Bridges (8 Props) & Regional Landmark Architecture (6 Buildings) Builder.

Builds realistic, structurally detailed, game-ready (.glb + .blend) downhill race structures and regional
architecture across all 6 countries of Downhill Racing 2027 using CC0 AmbientCG 2K PBR textures.
"""

from __future__ import annotations

import json
import math
import os
from typing import Dict, List, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
HDRI_PATH = r"C:\Antigravity\WindowsGames\_AssetLibrary\hdri_cc0\studio_small_09_1k.hdr"
SHARED_TEX = r"C:\Antigravity\Downhill Racing 2027\Assets\Environment\_SharedTextures"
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


def make_pbr_mat(name: str, pbr_id: str | None = None, base_col=(0.5, 0.5, 0.5), tint=(1.0, 1.0, 1.0), uv_scale: float = 1.0, rough_val: float = 0.72, metal_val: float = 0.0, nrm_str: float = 0.80, custom_png: str | None = None, alpha_clip: bool = False) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough_val
    bsdf.inputs["Metallic"].default_value = metal_val
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if custom_png:
        ti = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(os.path.join(SHARED_TEX, custom_png), check_existing=True)
        try:
            img.pack()
        except Exception:
            pass
        ti.image = img
        nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha_clip:
            nt.links.new(ti.outputs["Alpha"], bsdf.inputs["Alpha"])
            if hasattr(mat, "blend_method"):
                mat.blend_method = "CLIP"
            if hasattr(mat, "alpha_threshold"):
                mat.alpha_threshold = 0.35
            mat.use_backface_culling = False
        return mat

    if pbr_id:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
        folder = os.path.join(PBR_ROOT, pbr_id)
        c_img = bpy.data.images.load(os.path.join(folder, f"{pbr_id}_2K-PNG_Color.png"), check_existing=True)
        if max(c_img.size) > 512:
            c_img.scale(512, 512)
        try:
            c_img.pack()
        except Exception:
            pass
        if tint != (1.0, 1.0, 1.0):
            import numpy as np
            w, h = c_img.size[0], c_img.size[1]
            px = np.array(c_img.pixels[:], dtype=np.float32).reshape((h, w, 4))
            px[:, :, 0] = np.clip(px[:, :, 0] * tint[0], 0.0, 1.0)
            px[:, :, 1] = np.clip(px[:, :, 1] * tint[1], 0.0, 1.0)
            px[:, :, 2] = np.clip(px[:, :, 2] * tint[2], 0.0, 1.0)
            t_img = bpy.data.images.new(f"{name}_Col", width=w, height=h, alpha=False)
            t_img.pixels.foreach_set(px.ravel())
            t_img.pack()
            c_img = t_img
        t_c = nt.nodes.new("ShaderNodeTexImage")
        t_c.image = c_img
        nt.links.new(mp.outputs["Vector"], t_c.inputs["Vector"])
        nt.links.new(t_c.outputs["Color"], bsdf.inputs["Base Color"])

        nrm_p = os.path.join(folder, f"{pbr_id}_2K-PNG_NormalGL.png")
        if os.path.exists(nrm_p):
            n_img = bpy.data.images.load(nrm_p, check_existing=True)
            if max(n_img.size) > 512:
                n_img.scale(512, 512)
            n_img.colorspace_settings.name = "Non-Color"
            try:
                n_img.pack()
            except Exception:
                pass
            t_n = nt.nodes.new("ShaderNodeTexImage")
            t_n.image = n_img
            nt.links.new(mp.outputs["Vector"], t_n.inputs["Vector"])
            nrm = nt.nodes.new("ShaderNodeNormalMap")
            nrm.inputs["Strength"].default_value = nrm_str
            nt.links.new(t_n.outputs["Color"], nrm.inputs["Color"])
            nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])
    else:
        bsdf.inputs["Base Color"].default_value = (*base_col, 1.0)
    return mat


def add_box(bm: bmesh.types.BMesh, center: Vector, size_xyz: Tuple[float, float, float], rot_euler=(0.0, 0.0, 0.0), bevel: float = 0.0) -> None:
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    m = Matrix.Translation(center) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*size_xyz, 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)


def add_cyl(bm: bmesh.types.BMesh, p0: Vector, p1: Vector, r0: float, r1: float | None = None, segs: int = 12) -> None:
    if r1 is None:
        r1 = r0
    d = p1 - p0
    L = d.length
    if L < 1e-5:
        return
    z_ax = d / L
    ref = Vector((1, 0, 0)) if abs(z_ax.x) < 0.85 else Vector((0, 1, 0))
    x_ax = (ref - z_ax * ref.dot(z_ax)).normalized()
    y_ax = z_ax.cross(x_ax).normalized()
    r_a, r_b = [], []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        r_a.append(bm.verts.new(p0 + (x_ax * ca + y_ax * sa) * r0))
        r_b.append(bm.verts.new(p1 + (x_ax * ca + y_ax * sa) * r1))
    for i in range(segs):
        in_ = (i + 1) % segs
        bm.faces.new((r_a[i], r_a[in_], r_b[in_], r_b[i]))
    bm.faces.new(list(reversed(r_a)))
    bm.faces.new(r_b)


def add_uv_quad(bm: bmesh.types.BMesh, p00: Vector, p10: Vector, p11: Vector, p01: Vector, double_sided: bool = True) -> None:
    uv_layer = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    v00, v10, v11, v01 = bm.verts.new(p00), bm.verts.new(p10), bm.verts.new(p11), bm.verts.new(p01)
    f = bm.faces.new((v00, v10, v11, v01))
    for lp, uv in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        lp[uv_layer].uv = uv
    if double_sided:
        n = f.normal * 0.025
        b00, b10, b11, b01 = bm.verts.new(p10 - n), bm.verts.new(p00 - n), bm.verts.new(p01 - n), bm.verts.new(p11 - n)
        f2 = bm.faces.new((b00, b10, b11, b01))
        for lp, uv in zip(f2.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            lp[uv_layer].uv = uv


def add_gable_ends(bm: bmesh.types.BMesh, cx: float, cy: float, wall_top_z: float, span_x: float, span_y: float, ridge_h: float) -> None:
    """Seal front & rear triangular gable walls cleanly beneath pitched roof eaves!"""
    hx, hy = span_x * 0.5, span_y * 0.5
    v_fl = bm.verts.new(Vector((cx - hx, cy - hy, wall_top_z - 0.05)))
    v_fr = bm.verts.new(Vector((cx + hx, cy - hy, wall_top_z - 0.05)))
    v_ft = bm.verts.new(Vector((cx, cy - hy, wall_top_z + ridge_h + 0.04)))
    v_bl = bm.verts.new(Vector((cx - hx, cy + hy, wall_top_z - 0.05)))
    v_br = bm.verts.new(Vector((cx + hx, cy + hy, wall_top_z - 0.05)))
    v_bt = bm.verts.new(Vector((cx, cy + hy, wall_top_z + ridge_h + 0.04)))
    bm.faces.new((v_fl, v_fr, v_ft))
    bm.faces.new((v_br, v_bl, v_bt))
    bm.faces.new((v_fl, v_ft, v_bt, v_bl))
    bm.faces.new((v_fr, v_br, v_bt, v_ft))
    bm.faces.new((v_fl, v_bl, v_br, v_fr))


def add_pitched_roof(bm: bmesh.types.BMesh, cx: float, cy: float, wall_top_z: float, span_x: float, span_y: float, ridge_h: float, overhang: float = 0.65, thick: float = 0.22) -> None:
    """Create a realistic pitched gable roof with overhanging eaves (ridge running along Y!)."""
    hx = span_x * 0.5 + overhang
    hy = span_y * 0.5 + overhang
    slope_len = math.hypot(hx, ridge_h)
    ang = math.atan2(ridge_h, hx)
    for sgn in (-1.0, 1.0):
        mid_x = cx + sgn * hx * 0.5
        mid_z = wall_top_z + ridge_h * 0.5
        add_box(bm, Vector((mid_x, cy, mid_z)), (slope_len + 0.14, hy * 2.0, thick), rot_euler=(0.0, sgn * ang, 0.0), bevel=0.02)
    # Ridge cap beam
    add_box(bm, Vector((cx, cy, wall_top_z + ridge_h + 0.08)), (0.28, hy * 2.04, 0.22), bevel=0.02)


# ==============================================================================
# 8 Track Infrastructure, Bridge & Obstacle Props
# ==============================================================================
def build_start_gate_12rider():
    """Exact 12m wide x 12m deep elevated 12-rider downhill launch platform + 4-lane dividers + countdown gantry!"""
    bm_wood = bmesh.new()
    bm_steel = bmesh.new()
    bm_ban = bmesh.new()

    # Main 12m x 10m planked launch deck (elevated 1.2m on heavy trestle posts + 5m funneling exit ramp to Z=0!)
    deck_z = 1.10
    for yi in range(28):
        y = 5.0 - yi * 0.36
        add_box(bm_wood, Vector((0, y, deck_z)), (12.0, 0.32, 0.12), bevel=0.01)
    # Sloped launch ramp (from Y=-5.0, Z=1.10 down to Y=-10.0, Z=0.0, narrowing from 12m to 6m!)
    ramp_len = 5.2
    ramp_ang = math.atan2(deck_z, 5.0)
    for ri in range(14):
        t = ri / 13.0
        w = 12.0 * (1.0 - t) + 6.0 * t
        y = -5.0 - t * 5.0
        z = deck_z * (1.0 - t)
        add_box(bm_wood, Vector((0, y, z)), (w, 0.36, 0.12), rot_euler=(-ramp_ang, 0, 0), bevel=0.01)
    # Support trestle beams & sturdy timber legs
    for sx in (-5.6, -2.8, 0.0, 2.8, 5.6):
        add_box(bm_wood, Vector((sx, 0.0, deck_z - 0.22)), (0.28, 10.2, 0.32))
        for sy in (-4.8, 0.0, 4.8):
            add_box(bm_wood, Vector((sx, sy, (deck_z - 0.2) * 0.5 - 0.4)), (0.26, 0.26, deck_z + 0.6))
    # Side safety railings along deck
    for sgn in (-1.0, 1.0):
        x = sgn * 5.85
        for sy in (-4.8, -1.6, 1.6, 4.8):
            add_box(bm_wood, Vector((x, sy, deck_z + 0.60)), (0.16, 0.16, 1.20))
        add_box(bm_wood, Vector((x, 0.0, deck_z + 1.15)), (0.16, 10.0, 0.12))
        add_box(bm_wood, Vector((x, 0.0, deck_z + 0.60)), (0.12, 10.0, 0.10))

    # 4-Lane Steel Rider Starting Chute Dividers & Pneumatic Drop-Gate Bar!
    for lx in (-3.0, 0.0, 3.0):
        add_box(bm_steel, Vector((lx, 0.8, deck_z + 0.42)), (0.10, 7.6, 0.68), bevel=0.015)
    add_cyl(bm_steel, Vector((-5.7, -4.4, deck_z + 0.32)), Vector((5.7, -4.4, deck_z + 0.32)), 0.06, 0.06)

    # Overhead Steel/Timber Timing Gantry Truss at Y = -4.6 (front of start platform!)
    for sgn in (-1.0, 1.0):
        gx = sgn * 5.95
        add_box(bm_steel, Vector((gx, -4.6, deck_z + 2.5)), (0.34, 0.34, 5.0), bevel=0.02)
        add_cyl(bm_steel, Vector((gx, -4.6, deck_z + 4.4)), Vector((gx - sgn * 1.4, -4.6, deck_z + 5.0)), 0.08, 0.08)
    add_box(bm_steel, Vector((0, -4.6, deck_z + 4.85)), (12.4, 0.44, 0.32), bevel=0.02)
    add_box(bm_steel, Vector((0, -4.6, deck_z + 3.55)), (12.2, 0.28, 0.22), bevel=0.02)
    # Crisp "SUMMIT START" Overhead Race Banner!
    add_uv_quad(bm_ban, Vector((-5.6, -4.85, deck_z + 3.68)), Vector((5.6, -4.85, deck_z + 3.68)), Vector((5.6, -4.85, deck_z + 4.78)), Vector((-5.6, -4.85, deck_z + 4.78)), double_sided=True)

    return [
        (bm_wood, make_pbr_mat("Start_Timber", "Wood051", tint=(0.76, 0.68, 0.58), uv_scale=2.0)),
        (bm_steel, make_pbr_mat("Start_Steel", base_col=(0.16, 0.18, 0.21), rough_val=0.38, metal_val=0.82)),
        (bm_ban, make_pbr_mat("Start_Banner", custom_png="banner_start_gate.png", rough_val=0.45)),
    ]


def build_finish_arch_arena():
    """8.5m wide pro downhill race Finish Timing Gantry & Inflatable Arch + Sensor Pillars!"""
    bm_arch = bmesh.new()
    bm_steel = bmesh.new()
    bm_ban = bmesh.new()

    # Twin sculpted race arch legs + curved inflatable/truss header (8.4m clear riding width!)
    for sgn in (-1.0, 1.0):
        ax = sgn * 4.5
        add_box(bm_arch, Vector((ax, 0, 2.35)), (0.95, 1.15, 4.7), bevel=0.18)
        # Concrete ballast plinth + timing photocell post
        add_box(bm_steel, Vector((ax, 0, 0.22)), (1.35, 1.55, 0.44), bevel=0.04)
        add_cyl(bm_steel, Vector((sgn * 3.85, 0, 0.0)), Vector((sgn * 3.85, 0, 1.25)), 0.06, 0.05)
    add_box(bm_arch, Vector((0, 0, 4.75)), (10.1, 1.05, 1.45), bevel=0.16)
    add_uv_quad(bm_ban, Vector((-4.2, -0.56, 4.10)), Vector((4.2, -0.56, 4.10)), Vector((4.2, -0.56, 5.40)), Vector((-4.2, -0.56, 5.40)), double_sided=True)
    # Flanking arena side banner boards
    for sgn in (-1.0, 1.0):
        for ky in (-3.2, 3.2):
            add_box(bm_steel, Vector((sgn * 5.2, ky, 0.55)), (0.14, 3.4, 1.05), bevel=0.02)

    return [
        (bm_arch, make_pbr_mat("Finish_ArchMat", base_col=(0.06, 0.14, 0.28), rough_val=0.38)),
        (bm_steel, make_pbr_mat("Finish_Hardware", base_col=(0.18, 0.20, 0.24), rough_val=0.35, metal_val=0.80)),
        (bm_ban, make_pbr_mat("Finish_Banner", custom_png="banner_finish_arch.png", rough_val=0.45)),
    ]


def build_timber_mtb_bridge():
    """16m long x 4.8m wide heavy engineered weathered-timber downhill MTB stream bridge (ARG/BRA/IND/ITA)!"""
    bm_wood = bmesh.new()
    bm_stone = bmesh.new()
    bm_steel = bmesh.new()

    L, W = 16.0, 4.8
    # Heavy laminated timber stringers underneath deck
    for sx in (-2.0, -0.68, 0.68, 2.0):
        add_box(bm_wood, Vector((sx, 0, -0.26)), (0.28, L + 0.6, 0.44), bevel=0.02)
    # 44 Individual weathered timber deck planks with crisp 2cm drainage gaps!
    n_planks = 44
    for i in range(n_planks):
        y = -L * 0.5 + (i + 0.5) * (L / n_planks)
        add_box(bm_wood, Vector((0, y, 0.0)), (W, (L / n_planks) - 0.025, 0.10), bevel=0.012)
    # Wheel curb timbers + structural X-truss timber railings on both sides!
    for sgn in (-1.0, 1.0):
        rx = sgn * (W * 0.5 - 0.14)
        add_box(bm_wood, Vector((rx, 0, 0.14)), (0.22, L, 0.16), bevel=0.015)
        add_box(bm_wood, Vector((rx, 0, 1.25)), (0.18, L + 0.2, 0.16), bevel=0.015)
        add_box(bm_wood, Vector((rx, 0, 0.68)), (0.12, L, 0.10), bevel=0.01)
        for pi in range(9):
            py = -L * 0.5 + pi * (L / 8.0)
            add_box(bm_wood, Vector((rx, py, 0.58)), (0.18, 0.18, 1.38), bevel=0.012)
            if pi < 8:
                py_next = -L * 0.5 + (pi + 1) * (L / 8.0)
                add_cyl(bm_wood, Vector((rx, py, 0.16)), Vector((rx, py_next, 1.22)), 0.055, 0.055, segs=8)
                add_cyl(bm_steel, Vector((rx + sgn * 0.09, py, 0.12)), Vector((rx + sgn * 0.09, py, 0.22)), 0.03, 0.03, segs=8)
    # Stone bridge abutments at both ends + mid-span diagonal timber struts
    for ey in (-L * 0.5 - 0.4, L * 0.5 + 0.4):
        add_box(bm_stone, Vector((0, ey, -1.6)), (W + 0.8, 1.6, 3.0), bevel=0.06)
        for sx in (-1.9, 1.9):
            add_cyl(bm_wood, Vector((sx, ey * 0.92, -2.2)), Vector((sx, ey * 0.42, -0.35)), 0.14, 0.14, segs=8)

    return [
        (bm_wood, make_pbr_mat("Bridge_Timber", "Wood051", tint=(0.74, 0.64, 0.52), uv_scale=2.2)),
        (bm_stone, make_pbr_mat("Bridge_Abutment", "Rock028", tint=(0.88, 0.86, 0.82), uv_scale=2.0)),
        (bm_steel, make_pbr_mat("Bridge_Bolts", base_col=(0.14, 0.16, 0.18), rough_val=0.40, metal_val=0.85)),
    ]


def build_bamboo_suspension_bridge():
    """16m long x 4.4m wide Bandarban bamboo & tension-cable suspension MTB trail bridge (BGD)!"""
    bm_bam = bmesh.new()
    bm_rope = bmesh.new()
    bm_wood = bmesh.new()

    L, W = 16.0, 4.4
    # Split bamboo corduroy deck planks with slight natural arch
    for i in range(48):
        t = i / 47.0
        y = -L * 0.5 + t * L
        z = -0.18 * math.sin(math.pi * t)
        add_cyl(bm_bam, Vector((-W * 0.5, y, z)), Vector((W * 0.5, y, z)), 0.065, 0.065, segs=8)
    for sx in (-1.8, 0.0, 1.8):
        add_box(bm_wood, Vector((sx, 0, -0.22)), (0.20, L, 0.24))

    # Twin A-Frame Bamboo/Timber Suspension Towers at both ends + catenary cables + vertical ropes!
    for sy in (-L * 0.5 + 0.5, L * 0.5 - 0.5):
        for sgn in (-1.0, 1.0):
            x = sgn * (W * 0.5 + 0.18)
            add_cyl(bm_wood, Vector((x, sy - 0.55, -1.2)), Vector((x, sy, 3.6)), 0.14, 0.10, segs=10)
            add_cyl(bm_wood, Vector((x, sy + 0.55, -1.2)), Vector((x, sy, 3.6)), 0.14, 0.10, segs=10)
        add_cyl(bm_wood, Vector((-W * 0.55, sy, 3.45)), Vector((W * 0.55, sy, 3.45)), 0.11, 0.11, segs=10)

    for sgn in (-1.0, 1.0):
        rx = sgn * (W * 0.5 + 0.10)
        n_c = 16
        prev = None
        for k in range(n_c + 1):
            t = k / float(n_c)
            y = -L * 0.5 + 0.5 + t * (L - 1.0)
            sag = 3.5 - 2.15 * math.sin(math.pi * t)
            cur = Vector((rx, y, sag))
            if prev is not None:
                add_cyl(bm_rope, prev, cur, 0.032, 0.032, segs=6)
            # Vertical hanger rope to deck
            deck_z = -0.18 * math.sin(math.pi * t)
            add_cyl(bm_rope, cur, Vector((rx, y, deck_z)), 0.018, 0.018, segs=6)
            prev = cur
        # Side bamboo handrail
        add_cyl(bm_bam, Vector((rx, -L * 0.5, 1.05)), Vector((rx, L * 0.5, 1.05)), 0.048, 0.048, segs=8)

    return [
        (bm_bam, make_pbr_mat("BamBridge_Bamboo", "Wood051", tint=(0.86, 0.78, 0.48), uv_scale=2.5)),
        (bm_wood, make_pbr_mat("BamBridge_Timber", "Bark007", tint=(0.68, 0.58, 0.44), uv_scale=2.0)),
        (bm_rope, make_pbr_mat("BamBridge_Rope", base_col=(0.45, 0.38, 0.26), rough_val=0.90)),
    ]


def build_stone_packhorse_bridge():
    """14m long x 4.6m wide arched Cumbrian dry-stone packhorse bridge (ENG)!"""
    bm_stone = bmesh.new()
    bm_deck = bmesh.new()

    L, W = 14.0, 4.6
    # Arched stone bridge body (20 segments following graceful parabolic arch over beck!)
    n_s = 20
    for i in range(n_s):
        t0, t1 = i / float(n_s), (i + 1) / float(n_s)
        tm = 0.5 * (t0 + t1)
        y = -L * 0.5 + tm * L
        # Deck humps gently (+0.75m at center); arch underside rises +2.6m at center!
        deck_z = 0.72 * math.sin(math.pi * tm)
        arch_z = -2.6 + 2.55 * math.sin(math.pi * tm) if 0.14 < tm < 0.86 else -2.6
        h_body = max(0.45, deck_z - arch_z)
        add_box(bm_stone, Vector((0, y, arch_z + h_body * 0.5)), (W, (L / n_s) + 0.06, h_body), bevel=0.03)
        # Compacted gravel/slate riding surface on top
        add_box(bm_deck, Vector((0, y, deck_z + 0.05)), (W - 0.72, (L / n_s) + 0.04, 0.12))
        # Iconic low dry-stone parapet walls with coping stones on both sides!
        for sgn in (-1.0, 1.0):
            add_box(bm_stone, Vector((sgn * (W * 0.5 - 0.22), y, deck_z + 0.52)), (0.44, (L / n_s) + 0.05, 1.05), bevel=0.03)

    return [
        (bm_stone, make_pbr_mat("PackBridge_Stone", "Rock028", tint=(0.76, 0.78, 0.80), uv_scale=2.5)),
        (bm_deck, make_pbr_mat("PackBridge_Gravel", "Gravel021", tint=(0.72, 0.74, 0.76), uv_scale=2.5)),
    ]


def build_safety_fence_barrier():
    """6m modular downhill trail safety catch-net barrier with timber posts & transparent orange catch netting!"""
    bm_wood = bmesh.new()
    bm_net = bmesh.new()
    for px in (-2.9, -0.96, 0.96, 2.9):
        add_cyl(bm_wood, Vector((px, 0, -0.25)), Vector((px, 0, 1.48)), 0.065, 0.058, segs=8)
    add_box(bm_wood, Vector((0, 0, 0.12)), (6.0, 0.12, 0.22), bevel=0.015)
    add_uv_quad(bm_net, Vector((-2.9, 0.06, 0.20)), Vector((2.9, 0.06, 0.20)), Vector((2.9, 0.06, 1.42)), Vector((-2.9, 0.06, 1.42)), double_sided=True)
    return [
        (bm_wood, make_pbr_mat("Fence_Timber", "Wood051", tint=(0.72, 0.62, 0.50), uv_scale=1.5)),
        (bm_net, make_pbr_mat("Fence_Net", custom_png="safety_net_rgba.png", rough_val=0.65, alpha_clip=True)),
    ]


def build_wooden_drop_ramp():
    """7m long x 4.0m wide heavy timber downhill jump kicker / drop platform with grounded trestle legs."""
    bm_wood = bmesh.new()
    W, L = 4.0, 7.0
    ang = math.atan2(1.45, L)
    for i in range(20):
        t = i / 19.0
        y = 3.5 - t * L
        z = 0.08 + t * 1.45
        add_box(bm_wood, Vector((0, y, z)), (W, 0.32, 0.10), rot_euler=(-ang, 0, 0), bevel=0.01)
    for sx in (-1.75, 0.0, 1.75):
        add_box(bm_wood, Vector((sx, 0.0, 0.68)), (0.22, L, 0.24), rot_euler=(-ang, 0, 0))
        # Grounded vertical support legs strictly BENEATH ramp underside!
        add_box(bm_wood, Vector((sx, -3.1, 0.56)), (0.24, 0.24, 1.42))
        add_box(bm_wood, Vector((sx, -0.8, 0.34)), (0.22, 0.22, 0.96))
    return [(bm_wood, make_pbr_mat("Ramp_Timber", "Wood051", tint=(0.75, 0.64, 0.50), uv_scale=2.0))]


def build_dry_stone_wall():
    """8m long x 1.25m tall authentic Cumbrian dry-stone wall segment with angled coping stones (ENG)."""
    bm = bmesh.new()
    # Slightly battered trapezoid profile built from courses + pitched coping ridge
    add_box(bm, Vector((0, 0, 0.48)), (8.0, 0.68, 1.05), bevel=0.05)
    for i in range(28):
        x = -3.85 + i * (7.7 / 27.0)
        add_box(bm, Vector((x, 0, 1.12)), (0.24, 0.56, 0.28), rot_euler=(0.0, math.radians(12.0), 0.0), bevel=0.03)
    return [(bm, make_pbr_mat("DryStone_Mat", "Rock028", tint=(0.76, 0.78, 0.80), uv_scale=2.5))]


# ==============================================================================
# 6 Regional Landmark Architecture Assets
# ==============================================================================
def build_chairlift_pylon():
    """14m tall alpine MTB bike-park chairlift steel pylon tower w/ cross-arm sheaves & hanging 4-seat chair (ARG/ITA)."""
    bm_st = bmesh.new()
    bm_dk = bmesh.new()
    bm_conc = bmesh.new()

    add_box(bm_conc, Vector((0, 0, 0.45)), (2.4, 2.4, 1.4), bevel=0.06)
    add_cyl(bm_st, Vector((0, 0, 0.8)), Vector((0, 0, 13.8)), 0.46, 0.28, segs=12)
    # Cross-arm T-beam & maintenance catwalk
    add_box(bm_st, Vector((0, 0, 13.4)), (6.6, 0.55, 0.48), bevel=0.03)
    add_box(bm_st, Vector((0, 0, 12.8)), (6.2, 0.85, 0.12))
    # Twin sheave wheel banks (8 rollers per side!) + hanging 4-seat MTB lift chair on left cable!
    for sgn in (-1.0, 1.0):
        ax = sgn * 3.1
        add_box(bm_dk, Vector((ax, 0, 13.2)), (0.22, 2.6, 0.26))
        for ky in (-1.05, -0.35, 0.35, 1.05):
            add_cyl(bm_dk, Vector((ax - 0.12, ky, 13.0)), Vector((ax + 0.12, ky, 13.0)), 0.22, 0.22, segs=12)
    # Hanging 4-seat chair suspended beneath +X sheave
    cx = 3.1
    add_cyl(bm_st, Vector((cx, 0, 12.9)), Vector((cx, 0, 9.6)), 0.055, 0.055, segs=8)
    add_box(bm_dk, Vector((cx, 0, 9.45)), (2.1, 0.52, 0.12), bevel=0.02)
    add_box(bm_dk, Vector((cx, 0.24, 9.95)), (2.1, 0.10, 0.92), bevel=0.02)

    return [
        (bm_st, make_pbr_mat("Lift_Steel", base_col=(0.48, 0.52, 0.56), rough_val=0.36, metal_val=0.82)),
        (bm_dk, make_pbr_mat("Lift_Dark", base_col=(0.10, 0.12, 0.15), rough_val=0.45, metal_val=0.60)),
        (bm_conc, make_pbr_mat("Lift_Concrete", "Rock030", tint=(0.82, 0.82, 0.80), uv_scale=2.0)),
    ]


def build_alpine_refugio():
    """Traditional Stone-Base + Timber-Upper Patagonian/Dolomite Alpine Mountain Refugio (ARG & ITA)."""
    bm_stone = bmesh.new()
    bm_wood = bmesh.new()
    bm_roof = bmesh.new()
    bm_win = bmesh.new()

    # Ground floor stone base + upper timber chalet story + viewing deck
    add_box(bm_stone, Vector((0, 0, 1.4)), (9.6, 7.6, 3.4), bevel=0.05)
    add_box(bm_wood, Vector((0, 0, 4.15)), (9.4, 7.4, 2.3), bevel=0.03)
    # Timber balcony & front viewing deck
    add_box(bm_wood, Vector((0, -4.7, 0.45)), (9.8, 2.2, 0.24))
    for px in (-4.6, -1.5, 1.5, 4.6):
        add_box(bm_wood, Vector((px, -5.6, 0.8)), (0.20, 0.20, 2.4))
    add_box(bm_wood, Vector((0, -5.6, 1.5)), (9.6, 0.14, 0.14))
    add_gable_ends(bm_wood, 0.0, 0.0, 5.25, 9.4, 7.4, 2.9)
    add_pitched_roof(bm_roof, 0.0, 0.0, 5.25, 9.6, 7.8, 2.9, overhang=0.95)
    # Stone chimney + dark glazed alpine windows
    add_box(bm_stone, Vector((2.8, 1.8, 7.2)), (0.95, 0.95, 3.2), bevel=0.04)
    for wx in (-2.8, 0.0, 2.8):
        add_box(bm_win, Vector((wx, -3.76, 4.1)), (1.15, 0.16, 1.15))
        add_box(bm_win, Vector((wx, -3.86, 1.8)), (1.15, 0.16, 1.15))

    return [
        (bm_stone, make_pbr_mat("Refugio_Stone", "Rock028", tint=(0.86, 0.84, 0.80), uv_scale=2.5)),
        (bm_wood, make_pbr_mat("Refugio_Timber", "Wood051", tint=(0.72, 0.56, 0.40), uv_scale=2.2)),
        (bm_roof, make_pbr_mat("Refugio_Roof", "RoofingTiles010", tint=(0.68, 0.66, 0.64), uv_scale=3.0)),
        (bm_win, make_pbr_mat("Refugio_Glass", base_col=(0.06, 0.09, 0.12), rough_val=0.08, metal_val=0.25)),
    ]


def build_hillside_stilt_house():
    """Traditional Bandarban Chittagong Hill Tracts Bamboo & Thatch Hillside Stilt House (BGD)."""
    bm_stilt = bmesh.new()
    bm_wall = bmesh.new()
    bm_thatch = bmesh.new()

    deck_z = 2.6
    # Deep hillside timber stilts extending 2.6m down (adapts naturally to steep Bandarban hillsides!)
    for sx in (-3.1, -1.0, 1.0, 3.1):
        for sy in (-2.5, 0.0, 2.5):
            add_cyl(bm_stilt, Vector((sx, sy, -1.2)), Vector((sx, sy, deck_z)), 0.13, 0.11, segs=8)
    # Platform floor + woven bamboo hut + open front veranda porch
    add_box(bm_stilt, Vector((0, 0, deck_z)), (6.8, 5.8, 0.22), bevel=0.02)
    add_box(bm_wall, Vector((0, 0.65, deck_z + 1.35)), (5.8, 4.0, 2.55), bevel=0.03)
    # Veranda posts & railing
    for sx in (-3.1, -1.0, 1.0, 3.1):
        add_cyl(bm_stilt, Vector((sx, -2.6, deck_z)), Vector((sx, -2.6, deck_z + 2.5)), 0.08, 0.08, segs=8)
    add_box(bm_stilt, Vector((0, -2.6, deck_z + 0.95)), (6.4, 0.12, 0.12))
    # Steep overhanging pitched golden-straw thatch roof + sealed bamboo gables
    add_gable_ends(bm_wall, 0.0, 0.65, deck_z + 2.55, 5.8, 4.0, 2.25)
    add_pitched_roof(bm_thatch, 0.0, -0.2, deck_z + 2.55, 6.4, 6.2, 2.25, overhang=0.90, thick=0.34)

    return [
        (bm_stilt, make_pbr_mat("Stilt_Timber", "Bark007", tint=(0.66, 0.56, 0.42), uv_scale=2.0)),
        (bm_wall, make_pbr_mat("Stilt_Bamboo", "Wood051", tint=(0.94, 0.84, 0.58), uv_scale=3.0)),
        (bm_thatch, make_pbr_mat("Stilt_Thatch", "Wood051", tint=(0.96, 0.78, 0.46), uv_scale=4.5, rough_val=0.94)),
    ]


def build_brazil_chalet_sitio():
    """Traditional Campos do Jordão Rural Mountain Chalet / Sítio (BRA)."""
    bm_wall = bmesh.new()
    bm_wood = bmesh.new()
    bm_roof = bmesh.new()
    bm_win = bmesh.new()

    add_box(bm_wall, Vector((0, 0, 1.85)), (9.8, 6.8, 4.2), bevel=0.04)
    # Covered front wooden veranda porch
    add_box(bm_wood, Vector((0, -4.4, 0.25)), (10.0, 2.4, 0.55))
    for px in (-4.6, -1.5, 1.5, 4.6):
        add_box(bm_wood, Vector((px, -5.4, 1.9)), (0.20, 0.20, 3.2))
    # Timber corner & trim beams
    for sx in (-4.9, 4.9):
        for sy in (-3.4, 3.4):
            add_box(bm_wood, Vector((sx, sy, 1.85)), (0.26, 0.26, 4.3))
    add_gable_ends(bm_wall, 0.0, 0.0, 3.85, 9.8, 6.8, 2.75)
    add_pitched_roof(bm_roof, 0.0, -0.7, 3.85, 10.2, 9.0, 2.75, overhang=0.85)
    for wx in (-3.0, 0.0, 3.0):
        add_box(bm_win, Vector((wx, -3.45, 2.15)), (1.15, 0.16, 1.25))

    return [
        (bm_wall, make_pbr_mat("Sitio_Stucco", "Rock030", tint=(1.08, 1.02, 0.92), uv_scale=2.0)),
        (bm_wood, make_pbr_mat("Sitio_Timber", "Wood051", tint=(0.68, 0.48, 0.34), uv_scale=2.0)),
        (bm_roof, make_pbr_mat("Sitio_Terracotta", "RoofingTiles010", tint=(1.18, 0.62, 0.42), uv_scale=3.2)),
        (bm_win, make_pbr_mat("Sitio_Glass", base_col=(0.06, 0.08, 0.11), rough_val=0.10, metal_val=0.22)),
    ]


def build_himachali_kath_kuni():
    """Traditional Kullu Valley Stone & Deodar-Timber Kath-Kuni House w/ Cantilevered Balcony & Slate Roof (IND)."""
    bm_stone = bmesh.new()
    bm_wood = bmesh.new()
    bm_roof = bmesh.new()
    bm_win = bmesh.new()

    # Signature alternating stone & horizontal deodar timber courses (3 bands!)
    add_box(bm_stone, Vector((0, 0, 1.9)), (8.2, 6.8, 4.2), bevel=0.04)
    for bz in (0.9, 2.0, 3.1, 3.9):
        add_box(bm_wood, Vector((0, 0, bz)), (8.45, 7.05, 0.26), bevel=0.02)
    # Signature projecting cantilevered carved timber upper gallery (overhanging all 4 sides!)
    add_box(bm_wood, Vector((0, 0, 5.25)), (9.6, 8.2, 2.55), bevel=0.04)
    add_gable_ends(bm_wood, 0.0, 0.0, 6.45, 9.6, 8.2, 2.85)
    add_pitched_roof(bm_roof, 0.0, 0.0, 6.45, 9.8, 8.4, 2.85, overhang=1.05)
    for wx in (-2.6, 0.0, 2.6):
        add_box(bm_win, Vector((wx, -4.14, 5.25)), (1.10, 0.16, 1.05))

    return [
        (bm_stone, make_pbr_mat("Kath_Stone", "Rock035", tint=(0.82, 0.82, 0.80), uv_scale=2.6)),
        (bm_wood, make_pbr_mat("Kath_Deodar", "Wood051", tint=(0.64, 0.48, 0.34), uv_scale=2.4)),
        (bm_roof, make_pbr_mat("Kath_SlateRoof", "RoofingTiles010", tint=(0.56, 0.60, 0.64), uv_scale=3.0)),
        (bm_win, make_pbr_mat("Kath_Glass", base_col=(0.05, 0.07, 0.10), rough_val=0.10, metal_val=0.20)),
    ]


def build_cumbrian_slate_cottage():
    """Traditional Lake District Grey-Slate Stone Cottage w/ Twin End Chimneys (ENG)."""
    bm_stone = bmesh.new()
    bm_roof = bmesh.new()
    bm_wood = bmesh.new()
    bm_win = bmesh.new()

    add_box(bm_stone, Vector((0, 0, 2.15)), (11.2, 6.4, 4.8), bevel=0.05)
    add_gable_ends(bm_stone, 0.0, 0.0, 4.45, 11.2, 6.4, 2.55)
    add_pitched_roof(bm_roof, 0.0, 0.0, 4.45, 11.4, 6.6, 2.55, overhang=0.45)
    # Twin Cumbrian gable-end stone chimneys!
    for sx in (-5.2, 5.2):
        add_box(bm_stone, Vector((sx, 0, 6.2)), (0.95, 1.15, 3.0), bevel=0.04)
    # Recessed cottage windows & heavy timber door
    add_box(bm_wood, Vector((0, -3.22, 1.1)), (1.15, 0.18, 2.15))
    for wx in (-3.4, -1.6, 1.6, 3.4):
        add_box(bm_win, Vector((wx, -3.24, 3.25)), (1.05, 0.16, 1.05))
        if abs(wx) > 2.0:
            add_box(bm_win, Vector((wx, -3.24, 1.35)), (1.05, 0.16, 1.05))

    return [
        (bm_stone, make_pbr_mat("Cumb_SlateWall", "Rock035", tint=(0.74, 0.77, 0.80), uv_scale=2.8)),
        (bm_roof, make_pbr_mat("Cumb_SlateRoof", "RoofingTiles010", tint=(0.48, 0.52, 0.56), uv_scale=3.2)),
        (bm_wood, make_pbr_mat("Cumb_Timber", "Wood051", tint=(0.45, 0.36, 0.28), uv_scale=1.5)),
        (bm_win, make_pbr_mat("Cumb_Glass", base_col=(0.06, 0.08, 0.10), rough_val=0.08, metal_val=0.25)),
    ]


def export_prop_or_arch(parts: List[Tuple[bmesh.types.BMesh, bpy.types.Material]], asset_name: str, rel_folder: str) -> Dict[str, object]:
    out_dir = os.path.join(ASSETS_ROOT, rel_folder)
    os.makedirs(out_dir, exist_ok=True)
    objs = []
    for idx, (bm, mat) in enumerate(parts):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        mesh = bpy.data.meshes.new(f"{asset_name}_P{idx}_Mesh")
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(f"{asset_name}_P{idx}", mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        if not obj.data.uv_layers:
            obj.data.uv_layers.new(name="UVMap")
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.01)
            bpy.ops.object.mode_set(mode="OBJECT")
        else:
            obj.data.uv_layers[0].name = "UVMap"
        objs.append(obj)

    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    hero = bpy.context.active_object
    hero.name = asset_name
    hero.data.calc_loop_triangles()
    tris = len(hero.data.loop_triangles)
    xs = [v.co.x for v in hero.data.vertices]
    ys = [v.co.y for v in hero.data.vertices]
    zs = [v.co.z for v in hero.data.vertices]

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
        export_image_format="JPEG",
        export_image_quality=88,
        export_animations=False,
    )
    return {
        "name": asset_name,
        "folder": rel_folder,
        "triangles": tris,
        "size_m": [round(max(xs) - min(xs), 2), round(max(ys) - min(ys), 2), round(max(zs) - min(zs), 2)],
        "glb_path": glb_p,
        "blend_path": blend_p,
    }


def build_all_props_and_arch() -> List[Dict[str, object]]:
    catalog = [
        ("PROP_StartGate_12Rider", r"Props\TrackObjects", build_start_gate_12rider),
        ("PROP_FinishArch_Arena", r"Props\TrackObjects", build_finish_arch_arena),
        ("PROP_Bridge_TimberMTB", r"Props\Bridges", build_timber_mtb_bridge),
        ("PROP_Bridge_BambooSuspension", r"Props\Bridges", build_bamboo_suspension_bridge),
        ("PROP_Bridge_StonePackhorse", r"Props\Bridges", build_stone_packhorse_bridge),
        ("PROP_TrackBarrier_SafetyFence", r"Props\TrackObjects", build_safety_fence_barrier),
        ("PROP_Ramp_WoodenDropRoll", r"Props\Obstacles", build_wooden_drop_ramp),
        ("PROP_DryStoneWall", r"Props\TrackObjects", build_dry_stone_wall),
        ("ARCH_ChairliftPylon", r"Environment\Architecture", build_chairlift_pylon),
        ("ARCH_AlpineRefugio", r"Environment\Architecture", build_alpine_refugio),
        ("ARCH_HillsideStiltHouse", r"Environment\Architecture", build_hillside_stilt_house),
        ("ARCH_BrazilChaletSitio", r"Environment\Architecture", build_brazil_chalet_sitio),
        ("ARCH_HimachaliKathKuni", r"Environment\Architecture", build_himachali_kath_kuni),
        ("ARCH_CumbrianSlateCottage", r"Environment\Architecture", build_cumbrian_slate_cottage),
    ]
    results = []
    for name, folder, fn in catalog:
        clear_scene()
        parts = fn()
        results.append(export_prop_or_arch(parts, name, folder))

    manifest_p = os.path.join(ASSETS_ROOT, "Props", "props_arch_manifest.json")
    os.makedirs(os.path.dirname(manifest_p), exist_ok=True)
    with open(manifest_p, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    return results


def render_props_arch_showcase(render_samples: int = 20) -> str:
    manifest_p = os.path.join(ASSETS_ROOT, "Props", "props_arch_manifest.json")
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
        scene.world = bpy.data.worlds.new("PropsWorld")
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

    sd = bpy.data.lights.new("Sun", type="SUN")
    sd.energy = 3.2
    so = bpy.data.objects.new("Sun", sd)
    bpy.context.scene.collection.objects.link(so)
    so.rotation_euler = Euler((math.radians(52), math.radians(15), math.radians(-35)), "XYZ")

    bpy.ops.mesh.primitive_plane_add(size=240.0, location=(0, 0, 0))
    fl = bpy.context.active_object
    fmat = bpy.data.materials.new("PropFloor")
    fmat.use_nodes = True
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.14, 0.15, 0.16, 1.0)
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.90
    fl.data.materials.append(fmat)

    row1 = [it for it in items if it["name"].startswith("ARCH_")]
    row2 = [it for it in items if it["name"].startswith("PROP_")]
    for row_items, y_pos, spacing in ((row1, 18.0, 15.0), (row2, -2.0, 13.5)):
        x0 = -0.5 * (len(row_items) - 1) * spacing
        for i, it in enumerate(row_items):
            bpy.ops.import_scene.gltf(filepath=it["glb_path"])
            for o in bpy.context.selected_objects:
                o.location.x += x0 + i * spacing
                o.location.y += y_pos
                if "Bridge" in it["name"]:
                    o.location.z += 2.2
                    o.rotation_euler.z += math.radians(90)

    cd = bpy.data.cameras.new("PropsCam")
    cd.lens = 34.0
    co = bpy.data.objects.new("PropsCam", cd)
    bpy.context.scene.collection.objects.link(co)
    co.location = Vector((0.0, -68.0, 26.0))
    co.rotation_euler = (Vector((0.0, 8.0, 4.0)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 820
    out_img = os.path.join(ASSETS_ROOT, "Props", "PROPS_ARCH_CATALOG.png")
    scene.render.filepath = out_img
    bpy.ops.render.render(write_still=True)
    return out_img
