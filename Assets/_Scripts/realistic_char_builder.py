"""Production Realistic Character Builder for Downhill Racing 2027 (Blender 5.3.1 -> Godot 4.8).

Builds any of the 6 racers from `realistic_char_specs.py`:
  1. Genuine sculpted MPFB2 human anatomy (male/female, exact height, ethnicity CC0 skin,
     high-poly anatomical eyes, eyelashes, eyebrows, 53-bone game_engine humanoid skeleton)
  2. Real CC0 artist-modeled hair/braid, long-sleeve jersey (Cloth-simulated), cargo DH pants,
     fitted leather gloves, laced athletic sneakers, and thickened full-face helmet + DH visor + MX goggles
  3. Surface-conforming beveled carbon-fiber shoulder/elbow/knee/shin armor + skin-tight elastic straps
  4. Real 2K Cycles PBR Albedo+AO texture baking -> 100% glTF-2.0-native Principled BSDF materials
     (with real AmbientCG scanned Roughness/Normal maps, helmet Clearcoat, smoked BLEND goggle lens)
  5. Preserves high-detail source `.blend`, creates optimized game-ready LOD0 (`~48k-58k` tris),
     tests DH Attack Crouch rig deformation, exports `.glb`, and renders 5 studio Cycles views!
"""

from __future__ import annotations

import json
import math
import os
import sys
from typing import Dict, List

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

from bl_ext.blender_org.mpfb.services.assetservice import AssetService
from bl_ext.blender_org.mpfb.services.humanservice import HumanService
from bl_ext.blender_org.mpfb.services.targetservice import TargetService

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

from realistic_char_specs import REALISTIC_CHAR_SPECS

PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
EXTRA_PBR_MANIFEST = os.path.join(PBR_ROOT, "_extra_packs_manifest.json")
HDRI_PATH = r"C:\Antigravity\WindowsGames\_AssetLibrary\hdri_cc0\studio_small_09_1k.hdr"


def resolve_pbr_pack(role: str, fallback_name: str):
    """Resolve logical PBR role from _extra_packs_manifest.json with safe fallback."""
    if os.path.exists(EXTRA_PBR_MANIFEST):
        try:
            with open(EXTRA_PBR_MANIFEST, "r", encoding="utf-8") as f:
                data = json.load(f)
            info = data.get(role)
            if isinstance(info, dict):
                folder = info.get("folder", "")
                prefix = info.get("prefix", "")
                if folder and prefix and os.path.exists(os.path.join(folder, f"{prefix}_2K-PNG_NormalGL.png")):
                    return folder, prefix
        except Exception:
            pass
    return os.path.join(PBR_ROOT, fallback_name), fallback_name


# ==============================================================================
# Scene & Mesh Helpers
# ==============================================================================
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
    for a in list(bpy.data.armatures):
        bpy.data.armatures.remove(a, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)


def set_smooth(obj: bpy.types.Object) -> None:
    for p in obj.data.polygons:
        p.use_smooth = True


def safe_apply_subsurf(obj: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers):
        if m.type == "SUBSURF":
            m.show_viewport = True
            m.levels = max(m.levels, getattr(m, "render_levels", 1), 1)
            try:
                bpy.ops.object.modifier_apply(modifier=m.name)
            except Exception:
                obj.modifiers.remove(m)


def bake_shape_keys(obj: bpy.types.Object) -> None:
    """Bake active MPFB2 macro shape keys directly into mesh vertex coordinates."""
    if not obj or obj.type != "MESH" or not obj.data.shape_keys:
        return
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)


def smart_uv_object(obj: bpy.types.Object, margin: float = 0.012) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")


def bind_rigid_to_bone(obj: bpy.types.Object, rig: bpy.types.Object, bone_name: str) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    obj.vertex_groups.clear()
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    arm_mods = [m for m in obj.modifiers if m.type == "ARMATURE"]
    mod = arm_mods[0] if arm_mods else obj.modifiers.new("Armature", type="ARMATURE")
    mod.object = rig


def limit_and_normalize_weights(obj: bpy.types.Object, rig: bpy.types.Object) -> None:
    valid_bones = {b.name for b in rig.data.bones}
    for vg in list(obj.vertex_groups):
        if vg.name not in valid_bones:
            obj.vertex_groups.remove(vg)
    if len(obj.vertex_groups) == 0:
        return
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def transfer_weights_from_donor(obj: bpy.types.Object, donor: bpy.types.Object, rig: bpy.types.Object) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    obj.vertex_groups.clear()
    dt = obj.modifiers.new("TransferWeights", type="DATA_TRANSFER")
    dt.object = donor
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.datalayout_transfer(modifier="TransferWeights")
    bpy.ops.object.modifier_apply(modifier="TransferWeights")
    limit_and_normalize_weights(obj, rig)
    arm_mods = [m for m in obj.modifiers if m.type == "ARMATURE"]
    mod = arm_mods[0] if arm_mods else obj.modifiers.new("Armature", type="ARMATURE")
    mod.object = rig


def decimate_preserving_rig(obj: bpy.types.Object, target_tris: int) -> None:
    obj.data.calc_loop_triangles()
    cur_tris = len(obj.data.loop_triangles)
    if cur_tris <= target_tris:
        return
    ratio = max(0.08, min(0.95, target_tris / float(cur_tris)))
    arm_mods = [m for m in obj.modifiers if m.type == "ARMATURE"]
    for m in arm_mods:
        m.show_viewport = False
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    dec = obj.modifiers.new("DecimateLOD0", type="DECIMATE")
    dec.ratio = ratio
    dec.use_collapse_triangulate = False
    bpy.ops.object.modifier_apply(modifier="DecimateLOD0")
    for m in arm_mods:
        m.show_viewport = True
    set_smooth(obj)


# ==============================================================================
# Surface-Conforming Armor & Strap Extraction (Silky-Smooth Molded Boundaries!)
# ==============================================================================
def extract_surface_patch(
    source_obj: bpy.types.Object,
    name: str,
    face_predicate,
    offset_out: float,
    thickness: float,
    smooth_iters: int = 3,
    keel_axis: str | None = None,
    keel_amt: float = 0.0,
) -> bpy.types.Object:
    bm = bmesh.new()
    bm.from_mesh(source_obj.data)
    bm.faces.ensure_lookup_table()
    del_faces = [f for f in bm.faces if not face_predicate(f.calc_center_median(), f.normal)]
    bmesh.ops.delete(bm, geom=del_faces, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()

    if smooth_iters > 0 and len(bm.verts) > 0:
        b_verts = [v for v in bm.verts if v.is_boundary]
        if b_verts:
            for _ in range(8):
                bmesh.ops.smooth_vert(bm, verts=b_verts, factor=0.65, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for _ in range(smooth_iters):
            bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.normal_update()

    if len(bm.verts) > 0:
        xs = [v.co.x for v in bm.verts]
        cx = 0.5 * (min(xs) + max(xs))
        half_w = max(0.02, 0.5 * (max(xs) - min(xs)))
        for v in bm.verts:
            extra = 0.0
            if keel_axis == "X" and keel_amt > 0.0:
                u = (v.co.x - cx) / half_w
                extra = keel_amt * math.exp(-((u * 2.2) ** 2))
            v.co += v.normal * (offset_out + extra)

    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.matrix_world = source_obj.matrix_world.copy()

    if len(obj.data.polygons) > 0:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        sol = obj.modifiers.new("Solidify", type="SOLIDIFY")
        sol.thickness = thickness
        sol.offset = 1.0
        sol.use_rim = True
        bpy.ops.object.modifier_apply(modifier="Solidify")
        bev = obj.modifiers.new("Bevel", type="BEVEL")
        bev.width = min(0.0022, thickness * 0.28)
        bev.segments = 2
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(42.0)
        bpy.ops.object.modifier_apply(modifier="Bevel")
        set_smooth(obj)
    return obj


def join_objects(objs: list[bpy.types.Object], new_name: str, mat: bpy.types.Material) -> bpy.types.Object:
    valid = [o for o in objs if o is not None and len(o.data.polygons) > 0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in valid:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid[0]
    if len(valid) > 1:
        bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = new_name
    set_smooth(res)
    smart_uv_object(res)
    res.data.materials.clear()
    res.data.materials.append(mat)
    return res


# ==============================================================================
# Shader Builders (Per-Character Racing Livery + Fast Cycles Baking to Godot-Native PBR!)
# ==============================================================================
def _m_op(nt, op, a, b=None):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    if isinstance(a, (int, float)):
        n.inputs[0].default_value = a
    else:
        nt.links.new(a, n.inputs[0])
    if b is not None:
        if isinstance(b, (int, float)):
            n.inputs[1].default_value = b
        else:
            nt.links.new(b, n.inputs[1])
    return n.outputs["Value"]


def _mix_fast_ao(nt, color_socket, bsdf, ao_dist: float = 0.08, ao_strength: float = 0.55):
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.samples = 4
    ao.inputs["Distance"].default_value = ao_dist
    nt.links.new(color_socket, ao.inputs["Color"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = (0.26, 0.26, 0.28, 1.0)
    ramp.color_ramp.elements[1].position = 1.0
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(ao.outputs["AO"], ramp.inputs["Fac"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = ao_strength
    nt.links.new(color_socket, mix.inputs[6])
    nt.links.new(ramp.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


def _in_range(nt, val, lo, hi):
    return _m_op(nt, "MULTIPLY", _m_op(nt, "GREATER_THAN", val, lo), _m_op(nt, "LESS_THAN", val, hi))


def make_source_jersey_shader(spec: dict, z_scale: float) -> bpy.types.Material:
    """3D Object-space livery shader for Cycles 2K baking onto Jersey UV."""
    C = spec["colors"]
    liv = spec["livery"]
    mat = bpy.data.materials.new(f"{spec['id']}_Jersey_Src")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    # Normalize coordinates back to ~1.70m reference height so all 6 liveries align identically regardless of rider height!
    x = _m_op(nt, "DIVIDE", sep.outputs["X"], z_scale)
    y = _m_op(nt, "DIVIDE", sep.outputs["Y"], z_scale)
    z = _m_op(nt, "DIVIDE", sep.outputs["Z"], z_scale)
    abs_x = _m_op(nt, "ABSOLUTE", x)
    in_torso = _m_op(nt, "LESS_THAN", abs_x, 0.178)

    base_col = (*C["jersey_base"], 1.0)
    acc1 = (*C["jersey_accent"], 1.0)
    acc2 = (*C.get("jersey_accent2", C["jersey_accent"]), 1.0)
    dark = (*C["jersey_dark"], 1.0)

    def blend_c(src_a, col_b, fac):
        m = nt.nodes.new("ShaderNodeMix")
        m.data_type = "RGBA"
        if isinstance(src_a, tuple):
            m.inputs[6].default_value = src_a
        else:
            nt.links.new(src_a, m.inputs[6])
        m.inputs[7].default_value = col_b
        nt.links.new(fac, m.inputs["Factor"])
        return m.outputs[2]

    if liv == "pessi_arg":
        sash_v = _m_op(nt, "SUBTRACT", z, _m_op(nt, "MULTIPLY", x, 0.58))
        is_sash = _m_op(nt, "MULTIPLY", _in_range(nt, sash_v, 1.03, 1.155), in_torso)
        is_front = _m_op(nt, "LESS_THAN", y, 0.0)
        nx = _in_range(nt, x, 0.015, 0.135)
        notches = _m_op(nt, "MULTIPLY", _m_op(nt, "MULTIPLY", is_front, nx), _m_op(nt, "MAXIMUM", _in_range(nt, z, 1.105, 1.116), _m_op(nt, "MAXIMUM", _in_range(nt, z, 1.126, 1.137), _in_range(nt, z, 1.147, 1.158))))
        sash_cut = _m_op(nt, "MULTIPLY", is_sash, _m_op(nt, "SUBTRACT", 1.0, notches))
        flank = _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.138, 0.175), _m_op(nt, "LESS_THAN", z, 1.24))
        cuff_b = _in_range(nt, abs_x, 0.345, 0.395)
        is_sky = _m_op(nt, "MAXIMUM", sash_cut, _m_op(nt, "MAXIMUM", flank, cuff_b))
        yoke = _m_op(nt, "GREATER_THAN", z, _m_op(nt, "SUBTRACT", 1.372, _m_op(nt, "MULTIPLY", abs_x, 0.36)))
        up_slv = _in_range(nt, abs_x, 0.174, 0.305)
        c_blk = _m_op(nt, "GREATER_THAN", abs_x, 0.402)
        col = blend_c(blend_c(base_col, acc1, is_sky), dark, _m_op(nt, "MAXIMUM", yoke, _m_op(nt, "MAXIMUM", up_slv, c_blk)))

    elif liv == "shahi_bgd":
        # Deep Green torso + bold Crimson Red V-chevron + Matte Black sleeves with crimson/green forearm stripes
        v_chev = _m_op(nt, "SUBTRACT", z, _m_op(nt, "MULTIPLY", abs_x, 0.65))
        is_chev = _m_op(nt, "MULTIPLY", _in_range(nt, v_chev, 1.12, 1.195), in_torso)
        slv_red = _in_range(nt, abs_x, 0.285, 0.330)
        slv_blk = _m_op(nt, "MAXIMUM", _in_range(nt, abs_x, 0.172, 0.285), _m_op(nt, "GREATER_THAN", abs_x, 0.395))
        flank_blk = _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.145, 0.178), _m_op(nt, "LESS_THAN", z, 1.22))
        col = blend_c(blend_c(base_col, dark, _m_op(nt, "MAXIMUM", slv_blk, flank_blk)), acc1, _m_op(nt, "MAXIMUM", is_chev, slv_red))

    elif liv == "tassi_bra":
        # Electric Blue torso + Solar Yellow shoulders/collar & forearm bands + Matte Black upper sleeves & flanks
        sh_yel = _m_op(nt, "MULTIPLY", _m_op(nt, "GREATER_THAN", z, _m_op(nt, "SUBTRACT", 1.34, _m_op(nt, "MULTIPLY", abs_x, 0.30))), _m_op(nt, "LESS_THAN", abs_x, 0.27))
        slv_yel = _m_op(nt, "MAXIMUM", _in_range(nt, abs_x, 0.23, 0.29), _in_range(nt, abs_x, 0.34, 0.385))
        slv_blk = _m_op(nt, "MAXIMUM", _in_range(nt, abs_x, 0.175, 0.23), _in_range(nt, abs_x, 0.29, 0.34))
        flank_blk = _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.142, 0.178), _m_op(nt, "LESS_THAN", z, 1.25))
        col = blend_c(blend_c(base_col, dark, _m_op(nt, "MAXIMUM", slv_blk, flank_blk)), acc1, _m_op(nt, "MAXIMUM", sh_yel, slv_yel))

    elif liv == "samira_ind":
        # Off-White base + Energetic Orange upper yoke + Forest Green flanks & under-yoke accent line
        is_orange = _m_op(nt, "MAXIMUM", _m_op(nt, "MULTIPLY", _m_op(nt, "GREATER_THAN", z, 1.245), _m_op(nt, "LESS_THAN", abs_x, 0.235)), _in_range(nt, abs_x, 0.365, 0.415))
        is_green = _m_op(nt, "MAXIMUM", _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.132, 0.178), _m_op(nt, "LESS_THAN", z, 1.25)), _m_op(nt, "MAXIMUM", _m_op(nt, "MULTIPLY", _in_range(nt, z, 1.232, 1.246), in_torso), _in_range(nt, abs_x, 0.335, 0.365)))
        col = blend_c(blend_c(base_col, acc2, is_green), acc1, is_orange)

    elif liv == "anito_ita":
        # Stealth Matte Black + sleek Off-White shoulder-to-rib side pillars + Racing Green bicep band & waist wedge
        is_wht = _m_op(nt, "MAXIMUM", _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.130, 0.178), _m_op(nt, "LESS_THAN", z, 1.35)), _in_range(nt, abs_x, 0.235, 0.258))
        is_grn = _m_op(nt, "MAXIMUM", _in_range(nt, abs_x, 0.258, 0.305), _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.135, 0.175), _in_range(nt, z, 0.99, 1.07)))
        col = blend_c(blend_c(base_col, acc1, is_wht), acc2, is_grn)

    else:  # rijlo_eng
        # Pure White center + bold Racing Red wide side flanks & sleeves
        is_red = _m_op(nt, "MAXIMUM", _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.128, 0.178), _m_op(nt, "LESS_THAN", z, 1.38)), _m_op(nt, "MAXIMUM", _in_range(nt, abs_x, 0.178, 0.27), _in_range(nt, abs_x, 0.33, 0.395)))
        col = blend_c(base_col, acc1, is_red)

    # Subtle stitched seam micro-piping (flanks, collar rim, hem cuff) + neutral lower-hem depth
    seam_flank = _in_range(nt, abs_x, 0.130, 0.136)
    seam_collar = _m_op(nt, "MULTIPLY", _in_range(nt, z, 1.395, 1.406), _m_op(nt, "LESS_THAN", abs_x, 0.115))
    seam_hem = _in_range(nt, z, 0.945, 0.955)
    seam_mask = _m_op(nt, "MULTIPLY", _m_op(nt, "MAXIMUM", seam_flank, _m_op(nt, "MAXIMUM", seam_collar, seam_hem)), 0.32)
    m_seam = nt.nodes.new("ShaderNodeMix")
    m_seam.data_type = "RGBA"
    m_seam.blend_type = "MULTIPLY"
    nt.links.new(seam_mask, m_seam.inputs["Factor"])
    nt.links.new(col, m_seam.inputs[6])
    m_seam.inputs[7].default_value = (0.35, 0.35, 0.38, 1.0)

    _mix_fast_ao(nt, m_seam.outputs[2], bsdf, ao_dist=0.10, ao_strength=0.62)
    return mat


def make_source_trousers_shader(spec: dict, z_scale: float) -> bpy.types.Material:
    C = spec["colors"]
    liv = spec["livery"]
    mat = bpy.data.materials.new(f"{spec['id']}_Trousers_Src")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    x = _m_op(nt, "DIVIDE", sep.outputs["X"], z_scale)
    y = _m_op(nt, "DIVIDE", sep.outputs["Y"], z_scale)
    z = _m_op(nt, "DIVIDE", sep.outputs["Z"], z_scale)
    abs_x = _m_op(nt, "ABSOLUTE", x)

    diag_y = _m_op(nt, "ADD", y, _m_op(nt, "MULTIPLY", _m_op(nt, "SUBTRACT", z, 0.72), 0.28))
    outer1 = _m_op(nt, "MULTIPLY", _m_op(nt, "GREATER_THAN", abs_x, 0.155), _m_op(nt, "MULTIPLY", _in_range(nt, z, 0.54, 0.87), _in_range(nt, diag_y, -0.068, 0.028)))
    outer2 = _m_op(nt, "MULTIPLY", _m_op(nt, "GREATER_THAN", abs_x, 0.166), _m_op(nt, "MULTIPLY", _in_range(nt, z, 0.57, 0.83), _in_range(nt, diag_y, -0.044, -0.004)))
    inner_thigh = _m_op(nt, "MULTIPLY", _m_op(nt, "LESS_THAN", abs_x, 0.115), _in_range(nt, z, 0.55, 0.88))
    waist_band = _m_op(nt, "GREATER_THAN", z, 0.88)

    m1 = nt.nodes.new("ShaderNodeMix")
    m1.data_type = "RGBA"
    m1.inputs[6].default_value = (*C["trouser_base"], 1.0)
    m1.inputs[7].default_value = (*C["trouser_accent1"], 1.0)
    fac1 = _m_op(nt, "MAXIMUM", outer1, _m_op(nt, "MAXIMUM", inner_thigh, waist_band)) if liv == "rijlo_eng" else outer1
    nt.links.new(fac1, m1.inputs["Factor"])

    m2 = nt.nodes.new("ShaderNodeMix")
    m2.data_type = "RGBA"
    m2.inputs[7].default_value = (*C["trouser_accent2"], 1.0)
    fac2 = _m_op(nt, "MAXIMUM", outer2, inner_thigh) if liv == "samira_ind" else outer2
    nt.links.new(fac2, m2.inputs["Factor"])
    nt.links.new(m1.outputs[2], m2.inputs[6])

    # Subtle stitched seam & knee-panel border lines + neutral slight cuff darkening (WEATHER=NULL)
    seam_side = _m_op(nt, "MULTIPLY", _in_range(nt, abs_x, 0.152, 0.158), _in_range(nt, z, 0.16, 0.90))
    seam_knee = _m_op(nt, "MAXIMUM", _in_range(nt, z, 0.545, 0.553), _in_range(nt, z, 0.435, 0.443))
    cuff_shade = _m_op(nt, "MULTIPLY", _m_op(nt, "LESS_THAN", z, 0.28), _m_op(nt, "SUBTRACT", 1.0, _m_op(nt, "DIVIDE", z, 0.28)))
    wear_fac = _m_op(nt, "MINIMUM", 0.36, _m_op(nt, "MAXIMUM", _m_op(nt, "MULTIPLY", _m_op(nt, "MAXIMUM", seam_side, seam_knee), 0.30), _m_op(nt, "MULTIPLY", cuff_shade, 0.28)))
    m_wear = nt.nodes.new("ShaderNodeMix")
    m_wear.data_type = "RGBA"
    m_wear.blend_type = "MULTIPLY"
    nt.links.new(wear_fac, m_wear.inputs["Factor"])
    nt.links.new(m2.outputs[2], m_wear.inputs[6])
    m_wear.inputs[7].default_value = (0.45, 0.43, 0.40, 1.0)

    _mix_fast_ao(nt, m_wear.outputs[2], bsdf, ao_dist=0.10, ao_strength=0.66)
    return mat


def make_source_helmet_shader(spec: dict, helm_z0: float) -> bpy.types.Material:
    C = spec["colors"]
    liv = spec["livery"]
    mat = bpy.data.materials.new(f"{spec['id']}_Helmet_Src")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    x, y = sep.outputs["X"], sep.outputs["Y"]
    # Relative to helmet center z0 (~1.575m on 1.70m rider, scales automatically for 1.80m male!)
    zr = _m_op(nt, "SUBTRACT", sep.outputs["Z"], helm_z0)
    abs_x = _m_op(nt, "ABSOLUTE", x)

    b1 = _in_range(nt, _m_op(nt, "ADD", zr, _m_op(nt, "MULTIPLY", y, 0.35)), 0.040, 0.083)
    b2 = _in_range(nt, _m_op(nt, "SUBTRACT", zr, _m_op(nt, "MULTIPLY", y, 0.30)), -0.070, -0.030)
    is_s1 = _m_op(nt, "MAXIMUM", b1, b2)

    # Secondary accent: circular Sun of May on Pessi rear crown, OR crisp pinstripe on other 5 riders!
    if liv == "pessi_arg":
        dz_s = _m_op(nt, "SUBTRACT", zr, 0.047)
        r2 = _m_op(nt, "ADD", _m_op(nt, "MULTIPLY", x, x), _m_op(nt, "MULTIPLY", dz_s, dz_s))
        is_s2 = _m_op(nt, "MULTIPLY", _m_op(nt, "GREATER_THAN", y, 0.025), _m_op(nt, "LESS_THAN", r2, 0.00046))
    else:
        is_s2 = _in_range(nt, _m_op(nt, "SUBTRACT", zr, _m_op(nt, "MULTIPLY", y, 0.30)), -0.030, -0.018)

    is_mouth = _m_op(nt, "MULTIPLY", _m_op(nt, "LESS_THAN", y, -0.170), _m_op(nt, "MULTIPLY", _m_op(nt, "LESS_THAN", abs_x, 0.028), _m_op(nt, "LESS_THAN", zr, -0.058)))
    is_rim = _m_op(nt, "LESS_THAN", zr, -0.106)
    is_dark = _m_op(nt, "MAXIMUM", is_mouth, is_rim)

    m1 = nt.nodes.new("ShaderNodeMix")
    m1.data_type = "RGBA"
    m1.inputs[6].default_value = (*C["helmet_base"], 1.0)
    m1.inputs[7].default_value = (*C["helmet_stripe1"], 1.0)
    nt.links.new(is_s1, m1.inputs["Factor"])

    m2 = nt.nodes.new("ShaderNodeMix")
    m2.data_type = "RGBA"
    m2.inputs[7].default_value = (*C["helmet_stripe2"], 1.0)
    nt.links.new(is_s2, m2.inputs["Factor"])
    nt.links.new(m1.outputs[2], m2.inputs[6])

    m3 = nt.nodes.new("ShaderNodeMix")
    m3.data_type = "RGBA"
    m3.inputs[7].default_value = (0.015, 0.017, 0.020, 1.0)
    nt.links.new(is_dark, m3.inputs["Factor"])
    nt.links.new(m2.outputs[2], m3.inputs[6])

    _mix_fast_ao(nt, m3.outputs[2], bsdf, ao_dist=0.05, ao_strength=0.45)
    return mat


def bake_object_albedo_png(obj: bpy.types.Object, out_png: str, res: int = 2048) -> bpy.types.Image:
    """Fast Cycles DIFFUSE COLOR bake (captures exact 3D livery + Cycles AO -> 100% Godot-native PNG!)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 10
    scene.cycles.use_denoising = False

    img = bpy.data.images.new(os.path.basename(out_png), width=res, height=res, alpha=False)
    img.filepath_raw = out_png
    img.file_format = "PNG"

    # Place unselected target Image Texture node into every material on obj
    target_nodes = []
    for mat in obj.data.materials:
        if not mat or not mat.node_tree:
            continue
        nt = mat.node_tree
        for n in nt.nodes:
            n.select = False
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        tn.select = True
        nt.nodes.active = tn
        target_nodes.append((nt, tn))

    # Disable Armature temporarily during rest-pose bake
    arm_mods = [m for m in obj.modifiers if m.type == "ARMATURE"]
    for m in arm_mods:
        m.show_viewport = False

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    scene.render.bake.use_pass_color = True
    scene.render.bake.margin = 8
    bpy.ops.object.bake(type="DIFFUSE")

    for m in arm_mods:
        m.show_viewport = True

    img.save()
    img.pack()
    for nt, tn in target_nodes:
        nt.nodes.remove(tn)
    return img


def make_gltf_pbr_mat(
    name: str,
    albedo_img: bpy.types.Image | None = None,
    base_col=(0.5, 0.5, 0.5),
    pbr_folder: str | None = None,
    pbr_prefix: str | None = None,
    uv_scale: float = 24.0,
    rough_val: float = 0.78,
    nrm_str: float = 0.55,
    metal_val: float = 0.0,
    coat_val: float = 0.0,
    coat_rough: float = 0.08,
    alpha_val: float = 1.0,
    spec_val: float = 0.25,
    use_rough_map: bool = False,
    rough_min: float = 0.0,
    rough_max: float = 1.0,
    use_metal_map: bool = False,
) -> bpy.types.Material:
    """100% glTF-2.0 / Godot-4.8-native Principled BSDF material (zero unsupported shader nodes, NEVER .scale() images!)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough_val
    bsdf.inputs["Metallic"].default_value = metal_val
    bsdf.inputs["Specular IOR Level"].default_value = spec_val
    bsdf.inputs["Coat Weight"].default_value = coat_val
    bsdf.inputs["Coat Roughness"].default_value = coat_rough
    bsdf.inputs["Alpha"].default_value = alpha_val
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if albedo_img is not None:
        t_a = nt.nodes.new("ShaderNodeTexImage")
        t_a.image = albedo_img
        nt.links.new(t_a.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*base_col, 1.0)

    if pbr_folder and pbr_prefix:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

        n_path = os.path.join(pbr_folder, f"{pbr_prefix}_2K-PNG_NormalGL.png")
        if os.path.exists(n_path):
            t_n = nt.nodes.new("ShaderNodeTexImage")
            n_img = bpy.data.images.load(n_path, check_existing=True)
            n_img.colorspace_settings.name = "Non-Color"
            try:
                n_img.pack()
            except Exception:
                pass
            t_n.image = n_img
            nt.links.new(mp.outputs["Vector"], t_n.inputs["Vector"])
            nrm = nt.nodes.new("ShaderNodeNormalMap")
            nrm.inputs["Strength"].default_value = nrm_str
            nt.links.new(t_n.outputs["Color"], nrm.inputs["Color"])
            nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

        if use_rough_map:
            r_path = os.path.join(pbr_folder, f"{pbr_prefix}_2K-PNG_Roughness.png")
            if os.path.exists(r_path):
                t_r = nt.nodes.new("ShaderNodeTexImage")
                r_img = bpy.data.images.load(r_path, check_existing=True)
                r_img.colorspace_settings.name = "Non-Color"
                try:
                    r_img.pack()
                except Exception:
                    pass
                t_r.image = r_img
                nt.links.new(mp.outputs["Vector"], t_r.inputs["Vector"])
                mr = nt.nodes.new("ShaderNodeMapRange")
                mr.inputs["From Min"].default_value = 0.0
                mr.inputs["From Max"].default_value = 1.0
                mr.inputs["To Min"].default_value = rough_min
                mr.inputs["To Max"].default_value = rough_max
                nt.links.new(t_r.outputs["Color"], mr.inputs["Value"])
                nt.links.new(mr.outputs["Result"], bsdf.inputs["Roughness"])

        if use_metal_map:
            m_path = os.path.join(pbr_folder, f"{pbr_prefix}_2K-PNG_Metalness.png")
            if os.path.exists(m_path):
                t_m = nt.nodes.new("ShaderNodeTexImage")
                m_img = bpy.data.images.load(m_path, check_existing=True)
                m_img.colorspace_settings.name = "Non-Color"
                try:
                    m_img.pack()
                except Exception:
                    pass
                t_m.image = m_img
                nt.links.new(mp.outputs["Vector"], t_m.inputs["Vector"])
                nt.links.new(t_m.outputs["Color"], bsdf.inputs["Metallic"])

    if alpha_val < 0.99 and hasattr(mat, "blend_method"):
        mat.blend_method = "BLEND"
    return mat


def convert_mpfb_mat_to_gltf_native(obj: bpy.types.Object, tint_rgb=(1.0, 1.0, 1.0), rough_val: float = 0.52, coat_val: float = 0.0, tex_dir: str = "", out_tag: str = "", alpha_cut: bool = False, desaturate: bool = False) -> None:
    """Extract the real photographic image from MPFB's shader, tint pixel-accurately into PNG, and wire to clean glTF Principled BSDF!"""
    import numpy as np
    src_img = None
    alpha_img = None
    for mat in obj.data.materials:
        if not mat or not mat.node_tree:
            continue
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image is not None:
                nm = n.image.name.lower()
                if "bump" in nm or "norm" in nm or "rough" in nm or "spec" in nm:
                    continue
                if "alpha" in nm or "opac" in nm:
                    alpha_img = n.image
                elif src_img is None:
                    src_img = n.image
    if src_img is None:
        return

    # Keep sharp game-ready 1024 max resolution on converted MPFB textures (cuts GLB size ~8x with zero visual loss!)
    w, h = src_img.size[0], src_img.size[1]
    px = np.array(src_img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    if desaturate:
        lum = 0.299 * px[:, :, 0] + 0.587 * px[:, :, 1] + 0.114 * px[:, :, 2]
        lum_lifted = np.where(lum > 0.06, np.clip(0.45 + 0.55 * (lum ** 0.65), 0.0, 1.0), lum * 1.5)
        px[:, :, 0] = lum_lifted
        px[:, :, 1] = lum_lifted
        px[:, :, 2] = lum_lifted
    px[:, :, 0] = np.clip(px[:, :, 0] * tint_rgb[0], 0.0, 1.0)
    px[:, :, 1] = np.clip(px[:, :, 1] * tint_rgb[1], 0.0, 1.0)
    px[:, :, 2] = np.clip(px[:, :, 2] * tint_rgb[2], 0.0, 1.0)

    out_png = os.path.join(tex_dir, f"{out_tag}_albedo.png")
    new_img = bpy.data.images.new(f"{out_tag}_albedo.png", width=w, height=h, alpha=True)
    new_img.pixels.foreach_set(px.ravel())
    if max(w, h) > 1024:
        sc = 1024.0 / float(max(w, h))
        new_img.scale(max(64, int(round(w * sc))), max(64, int(round(h * sc))))
    new_img.filepath_raw = out_png
    new_img.file_format = "PNG"
    new_img.save()
    new_img.pack()

    mat = bpy.data.materials.new(f"{out_tag}_MAT")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough_val
    bsdf.inputs["Coat Weight"].default_value = coat_val
    bsdf.inputs["Coat Roughness"].default_value = 0.03
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    ti = nt.nodes.new("ShaderNodeTexImage")
    ti.image = new_img
    nt.links.new(ti.outputs["Color"], bsdf.inputs["Base Color"])
    if alpha_cut:
        nt.links.new(ti.outputs["Alpha"], bsdf.inputs["Alpha"])
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"

    # Optional subtle skin pore micro-roughness/normal breakup (NEVER .scale() NormalGL!)
    if out_tag.endswith("_skin"):
        sk_dir = os.path.join(PBR_ROOT, "Leather037")
        n_fp = os.path.join(sk_dir, "Leather037_2K-PNG_NormalGL.png")
        r_fp = os.path.join(sk_dir, "Leather037_2K-PNG_Roughness.png")
        if os.path.exists(n_fp) and os.path.exists(r_fp):
            tc = nt.nodes.new("ShaderNodeTexCoord")
            mp = nt.nodes.new("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = (48.0, 48.0, 48.0)
            nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
            tn = nt.nodes.new("ShaderNodeTexImage")
            ni = bpy.data.images.load(n_fp, check_existing=True)
            ni.colorspace_settings.name = "Non-Color"
            try:
                ni.pack()
            except Exception:
                pass
            tn.image = ni
            nt.links.new(mp.outputs["Vector"], tn.inputs["Vector"])
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = 0.08
            nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

            tr = nt.nodes.new("ShaderNodeTexImage")
            ri = bpy.data.images.load(r_fp, check_existing=True)
            ri.colorspace_settings.name = "Non-Color"
            try:
                ri.pack()
            except Exception:
                pass
            tr.image = ri
            nt.links.new(mp.outputs["Vector"], tr.inputs["Vector"])
            mr = nt.nodes.new("ShaderNodeMapRange")
            mr.inputs["From Min"].default_value = 0.0
            mr.inputs["From Max"].default_value = 1.0
            mr.inputs["To Min"].default_value = 0.42
            mr.inputs["To Max"].default_value = 0.58
            nt.links.new(tr.outputs["Color"], mr.inputs["Value"])
            nt.links.new(mr.outputs["Result"], bsdf.inputs["Roughness"])

    obj.data.materials.clear()
    obj.data.materials.append(mat)


# ==============================================================================
# DH Attack Crouch Test Pose for MPFB2 `game_engine` 53-Bone Rig!
# ==============================================================================
def reset_mpfb_pose(rig: bpy.types.Object) -> None:
    for pb in rig.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
        pb.scale = Vector((1.0, 1.0, 1.0))
    bpy.context.view_layer.update()


def apply_mpfb_dh_crouch(rig: bpy.types.Object) -> None:
    reset_mpfb_pose(rig)
    def rot(bname, rx, ry, rz):
        pb = rig.pose.bones.get(bname)
        if pb:
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")

    pelvis = rig.pose.bones.get("pelvis")
    if pelvis:
        pelvis.location = Vector((0.0, 0.0, -0.14))
    rot("pelvis", 18, 0, 0)
    rot("spine_01", 12, 0, 0)
    rot("spine_02", 10, 0, 0)
    rot("spine_03", 8, 0, 0)
    rot("neck_01", -16, 0, 0)
    rot("head", -20, 0, 0)
    rot("thigh_l", -48, 0, 4)
    rot("calf_l", 56, 0, 0)
    rot("foot_l", -14, 0, 0)
    rot("thigh_r", -42, 0, -4)
    rot("calf_r", 48, 0, 0)
    rot("foot_r", -12, 0, 0)
    # Correct MPFB2 game_engine local bone axes so arms reach FORWARD toward wide DH handlebars!
    rot("upperarm_l", 0, 48, 36)
    rot("lowerarm_l", 0, 22, 28)
    rot("upperarm_r", 0, -48, -36)
    rot("lowerarm_r", 0, -22, -28)
    bpy.context.view_layer.update()


# ==============================================================================
# Full End-to-End Realistic Character Build -> Bake -> Optimize -> Export -> Render!
# ==============================================================================
def build_realistic_character(
    char_id: str,
    assets_root: str = r"C:\Antigravity\Downhill Racing 2027\Assets",
    render_samples: int = 28,
    do_renders: bool = True,
) -> Dict:
    spec = REALISTIC_CHAR_SPECS[char_id]
    slug = spec["slug"]
    C = spec["colors"]
    out_dir = os.path.join(assets_root, "Characters", slug)
    tex_dir = os.path.join(out_dir, "textures")
    ren_dir = os.path.join(out_dir, "renders")
    os.makedirs(tex_dir, exist_ok=True)
    os.makedirs(ren_dir, exist_ok=True)

    clear_scene()
    skins = AssetService.get_asset_list("skins", "mhmat")
    eyes = AssetService.get_asset_list("eyes", "mhclo")
    brows = AssetService.get_asset_list("eyebrows", "mhclo")
    lashes = AssetService.get_asset_list("eyelashes", "mhclo")
    hairs = AssetService.get_asset_list("hair", "mhclo")
    clothes = AssetService.get_asset_list("clothes", "mhclo")

    # 1. REAL MPFB2 SCULPTED HUMAN + 53-BONE GAME ENGINE RIG
    macro = TargetService.get_default_macro_info_dict()
    for k, v in spec["mpfb_macro"].items():
        macro[k] = v
    human = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True, feet_on_ground=True, scale=0.1, macro_detail_dict=macro)
    human.name = f"{char_id}_Human"
    rig = HumanService.add_builtin_rig(human, "game_engine", import_weights=True)
    rig.name = f"{char_id}_Rig"

    # Measure actual human height & scale ratio vs 1.69m reference so liveries & trim thresholds scale automatically!
    bpy.context.view_layer.update()
    h_bb = [human.matrix_world @ Vector(c) for c in human.bound_box]
    bare_h = max(p.z for p in h_bb) - min(p.z for p in h_bb)
    z_scale = bare_h / 1.6893

    skin_key = spec["cc0_skin"] if spec["cc0_skin"] in skins else "Young caucasian male"
    HumanService.set_character_skin(skins[skin_key]["full_path"], human, skin_type="MAKESKIN")
    eye_obj = HumanService.add_mhclo_asset(eyes["High-poly"]["full_path"], human, asset_type="Eyes", subdiv_levels=1, material_type="MAKESKIN", set_up_rigging=True)
    brow_key = spec["cc0_eyebrow"] if spec["cc0_eyebrow"] in brows else "Eyebrow003"
    brow_obj = HumanService.add_mhclo_asset(brows[brow_key]["full_path"], human, asset_type="Eyebrows", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True)
    lash_obj = HumanService.add_mhclo_asset(lashes["Eyelashes01"]["full_path"], human, asset_type="Eyelashes", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True)

    # Full-body weight/fit donor BEFORE trimming hidden torso skin
    weight_donor = human.copy()
    weight_donor.data = human.data.copy()
    weight_donor.name = "_TmpWeightDonor"
    bpy.context.scene.collection.objects.link(weight_donor)
    weight_donor.hide_render = True

    # 2. REAL CC0 HAIR / BRAID (Trim scalp inside helmet dome cleanly!)
    hair_key = spec["cc0_hair"] if spec["cc0_hair"] in hairs else "Short02"
    hair_obj = HumanService.add_mhclo_asset(hairs[hair_key]["full_path"], human, asset_type="Hair", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True)
    hair_obj.name = f"{char_id}_Hair"
    head_z_bone = (rig.matrix_world @ rig.data.bones["head"].head_local).z
    bm = bmesh.new()
    bm.from_mesh(hair_obj.data)
    if spec["has_braid"]:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.co.z > head_z_bone - 0.018 or v.co.y < 0.015)], context="VERTS")
    else:
        # Male short hair: keep only lower rear nape wisps below helmet rear rim (zero crown poke-through!)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.co.z > head_z_bone - 0.015 or v.co.y < 0.025)], context="VERTS")
    bm.to_mesh(hair_obj.data)
    bm.free()

    # 3. REAL CC0 CARGO DH PANTS (high-res wrinkles + ankle cuff clearance)
    pants = HumanService.add_mhclo_asset(clothes["Cortu cargo pants"]["full_path"], human, asset_type="Clothes", subdiv_levels=3, material_type="MAKESKIN", set_up_rigging=True)
    pants.name = f"{char_id}_Trousers"
    safe_apply_subsurf(pants)
    p_an_l = rig.matrix_world @ rig.data.bones["calf_l"].tail_local
    p_kn_l = rig.matrix_world @ rig.data.bones["thigh_l"].tail_local
    bm = bmesh.new()
    bm.from_mesh(pants.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < p_an_l.z + 0.024], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        z = v.co.z
        if z < 0.25 * z_scale:
            f = (0.25 * z_scale - z) / (0.155 * z_scale)
            cx = p_an_l.x if v.co.x > 0 else -p_an_l.x
            cy = p_an_l.y
            v.co.x = cx + (v.co.x - cx) * (1.0 - 0.16 * min(1.0, f))
            v.co.y = cy + (v.co.y - cy) * (1.0 - 0.16 * min(1.0, f))
        zr = z / z_scale
        kf = math.exp(-(((zr - 0.56) / 0.065) ** 2)) + math.exp(-(((zr - 0.37) / 0.055) ** 2))
        af = math.exp(-(((zr - 0.15) / 0.050) ** 2))
        tf = math.exp(-(((zr - 0.78) / 0.10) ** 2))
        ang = math.atan2(v.co.y, v.co.x - (p_kn_l.x if v.co.x > 0 else -p_kn_l.x))
        fold = (math.sin(zr * 54.0 + ang * 2.2) * 0.0040 * kf + math.sin(zr * 82.0 - ang * 1.4) * 0.0032 * af + math.sin(zr * 32.0 + ang * 2.8) * 0.0034 * tf)
        v.co += v.normal * fold
    bm.to_mesh(pants.data)
    bm.free()

    pants_outer_snap = pants.copy()
    pants_outer_snap.data = pants.data.copy()
    pants_outer_snap.name = "_TmpPantsSnap"
    bpy.context.scene.collection.objects.link(pants_outer_snap)
    pants_outer_snap.hide_render = True

    bpy.context.view_layer.objects.active = pants
    sol_p = pants.modifiers.new("Solidify", type="SOLIDIFY")
    sol_p.thickness = 0.0024
    sol_p.offset = 1.0
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(pants)

    # 4. REAL CC0 LONG-SLEEVE JERSEY (Tailored + Smooth Cloth Physics Drape OVER Trousers!)
    jersey = HumanService.add_mhclo_asset(clothes["Toigo fisherman sweater"]["full_path"], human, asset_type="Clothes", subdiv_levels=1, material_type="MAKESKIN", set_up_rigging=True)
    jersey.name = f"{char_id}_Jersey"
    safe_apply_subsurf(jersey)

    bm = bmesh.new()
    bm.from_mesh(jersey.data)
    bm.normal_update()
    for v in bm.verts:
        zr = v.co.z / z_scale
        axr = abs(v.co.x) / z_scale
        if axr < 0.22 and zr < 1.38:
            v.co += v.normal * (0.015 if zr < 1.04 else 0.010)
        else:
            v.co += v.normal * 0.005
    bm.to_mesh(jersey.data)
    bm.free()

    sw = jersey.modifiers.new("ClearPants", type="SHRINKWRAP")
    sw.target = pants
    sw.wrap_method = "NEAREST_SURFACEPOINT"
    sw.wrap_mode = "OUTSIDE_SURFACE"
    sw.offset = 0.009
    vg_low = jersey.vertex_groups.new(name="LowHem")
    for v in jersey.data.vertices:
        if (v.co.z / z_scale) < 1.05 and (abs(v.co.x) / z_scale) < 0.24:
            vg_low.add([v.index], 1.0, "REPLACE")
    sw.vertex_group = "LowHem"
    bpy.context.view_layer.objects.active = jersey
    bpy.ops.object.modifier_apply(modifier="ClearPants")
    vg_t = jersey.vertex_groups.get("LowHem")
    if vg_t:
        jersey.vertex_groups.remove(vg_t)

    # Smooth 12-frame Blender Cloth Physics drape over human body
    j_arm = [m for m in jersey.modifiers if m.type == "ARMATURE"]
    for m in j_arm:
        m.show_viewport = False
    c_h = human.modifiers.new("TmpColH", type="COLLISION")
    human.collision.thickness_outer = 0.005

    vg_pin = jersey.vertex_groups.new(name="JClothPin")
    for v in jersey.data.vertices:
        zr, axr = v.co.z / z_scale, abs(v.co.x) / z_scale
        if zr > 1.345 and axr < 0.24:
            vg_pin.add([v.index], 1.0, "REPLACE")
        elif zr < 0.945 and axr < 0.24:
            vg_pin.add([v.index], 0.95, "REPLACE")
        elif axr > 0.39:
            vg_pin.add([v.index], 0.90, "REPLACE")
    cm = jersey.modifiers.new("Cloth", type="CLOTH")
    cm.settings.quality = 5
    cm.settings.mass = 0.25
    cm.settings.tension_stiffness = 24.0
    cm.settings.compression_stiffness = 20.0
    cm.settings.bending_stiffness = 1.4
    cm.settings.vertex_group_mass = "JClothPin"
    cm.collision_settings.use_collision = True
    cm.collision_settings.distance_min = 0.004
    cm.collision_settings.use_self_collision = False

    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 15
    for f in range(1, 13):
        scene.frame_set(f)
    bpy.context.view_layer.objects.active = jersey
    bpy.ops.object.modifier_apply(modifier="Cloth")
    vg_t2 = jersey.vertex_groups.get("JClothPin")
    if vg_t2:
        jersey.vertex_groups.remove(vg_t2)
    human.modifiers.remove(c_h)
    scene.frame_set(1)
    for m in j_arm:
        m.show_viewport = True

    sm = jersey.modifiers.new("Smooth", type="SMOOTH")
    sm.factor = 0.40
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier="Smooth")

    sw2 = jersey.modifiers.new("ClearPants2", type="SHRINKWRAP")
    sw2.target = pants
    sw2.wrap_method = "NEAREST_SURFACEPOINT"
    sw2.wrap_mode = "OUTSIDE_SURFACE"
    sw2.offset = 0.006
    vg_low2 = jersey.vertex_groups.new(name="LowHem2")
    for v in jersey.data.vertices:
        if (v.co.z / z_scale) < 1.04 and (abs(v.co.x) / z_scale) < 0.24:
            vg_low2.add([v.index], 1.0, "REPLACE")
    sw2.vertex_group = "LowHem2"
    bpy.ops.object.modifier_apply(modifier="ClearPants2")
    vg_t3 = jersey.vertex_groups.get("LowHem2")
    if vg_t3:
        jersey.vertex_groups.remove(vg_t3)

    jersey_outer_snap = jersey.copy()
    jersey_outer_snap.data = jersey.data.copy()
    jersey_outer_snap.name = "_TmpJerseySnap"
    bpy.context.scene.collection.objects.link(jersey_outer_snap)
    jersey_outer_snap.hide_render = True

    sol_j = jersey.modifiers.new("Solidify", type="SOLIDIFY")
    sol_j.thickness = 0.0022
    sol_j.offset = 1.0
    bpy.ops.object.modifier_apply(modifier="Solidify")
    set_smooth(jersey)

    # 5. BAKE SHAPE KEYS + TRIM HIDDEN COVERED SKIN + DELETE ALL NON-'body' HELPERS (eye/lash/teeth/hair helper cards!)
    bake_shape_keys(human)
    neck_cut_z = (rig.matrix_world @ rig.data.bones["neck_01"].head_local).z - 0.10 * z_scale
    body_vg = human.vertex_groups.get("body")
    body_idx = body_vg.index if body_vg else -1
    body_v_indices = set()
    if body_idx >= 0:
        for v_h in human.data.vertices:
            if any(g.group == body_idx and g.weight > 0.5 for g in v_h.groups):
                body_v_indices.add(v_h.index)
    for m in list(human.modifiers):
        if m.type == "MASK":
            human.modifiers.remove(m)
    bm = bmesh.new()
    bm.from_mesh(human.data)
    bm.verts.ensure_lookup_table()
    del_v = [v for v in bm.verts if ((body_idx >= 0 and v.index not in body_v_indices) or v.co.z < neck_cut_z or abs(v.co.x) > 0.15 * z_scale)]
    bmesh.ops.delete(bm, geom=del_v, context="VERTS")
    bm.to_mesh(human.data)
    bm.free()

    # 6. REAL CC0 GLOVES (subdiv 0 = crisp 4.5k tris!) & LACED ATHLETIC SNEAKERS (Shoes06)
    gloves = HumanService.add_mhclo_asset(clothes["Toigo gloves short"]["full_path"], weight_donor, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True)
    gloves.name = f"{char_id}_Gloves"
    set_smooth(gloves)

    shoes = HumanService.add_mhclo_asset(clothes["Shoes06"]["full_path"], weight_donor, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True)
    shoes.name = f"{char_id}_Shoes"
    bm = bmesh.new()
    bm.from_mesh(shoes.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > (p_an_l.z + 0.034)], context="VERTS")
    bm.to_mesh(shoes.data)
    bm.free()
    set_smooth(shoes)

    for g_obj in (gloves, shoes):
        g_obj.parent = rig
        g_obj.matrix_parent_inverse = rig.matrix_world.inverted()
        for m in g_obj.modifiers:
            if m.type == "ARMATURE":
                m.object = rig

    # 7. REAL CC0 FULL-FACE HELMET (Shield removed + 10mm Solidify + Flush DH Moto Visor!)
    helmet = HumanService.add_mhclo_asset(clothes["Culturalibre motorcycle helmet"]["full_path"], weight_donor, asset_type="Clothes", subdiv_levels=0, material_type="MAKESKIN", set_up_rigging=True)
    helmet.name = f"{char_id}_Helmet"
    bm = bmesh.new()
    bm.from_mesh(helmet.data)
    bm.verts.ensure_lookup_table()
    visited, islands = set(), []
    for v in bm.verts:
        if v.index in visited:
            continue
        stack, comp = [v], []
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                o = e.other_vert(cur)
                if o.index not in visited:
                    visited.add(o.index)
                    stack.append(o)
        islands.append(comp)
    islands.sort(key=len)
    if len(islands) >= 2:
        bmesh.ops.delete(bm, geom=islands[0], context="VERTS")
    bm.to_mesh(helmet.data)
    bm.free()

    # Exact helmet bounds for automatic male/female visor & goggle placement!
    h_verts_w = [helmet.matrix_world @ v.co for v in helmet.data.vertices]
    h_min_x, h_max_x = min(p.x for p in h_verts_w), max(p.x for p in h_verts_w)
    h_min_y, h_max_y = min(p.y for p in h_verts_w), max(p.y for p in h_verts_w)
    h_min_z, h_max_z = min(p.z for p in h_verts_w), max(p.z for p in h_verts_w)
    h_hw = 0.5 * (h_max_x - h_min_x)
    h_cy = 0.5 * (h_min_y + h_max_y)
    eye_bb = [eye_obj.matrix_world @ Vector(c) for c in eye_obj.bound_box]
    eye_z = 0.5 * (min(p.z for p in eye_bb) + max(p.z for p in eye_bb))
    eye_y = min(p.y for p in eye_bb)

    bpy.ops.object.select_all(action="DESELECT")
    helmet.select_set(True)
    bpy.context.view_layer.objects.active = helmet
    sol_h = helmet.modifiers.new("Solidify", type="SOLIDIFY")
    sol_h.thickness = 0.010
    sol_h.offset = -1.0
    sol_h.use_rim = True
    bpy.ops.object.modifier_apply(modifier="Solidify")

    # Flush sculpted Moto Peak Visor adapted cleanly to exact helmet crown dimensions
    bm = bmesh.new()
    bm.from_mesh(helmet.data)
    n_vu, n_vv = 18, 12
    v_top, v_bot = [], []
    for iv in range(n_vv + 1):
        tv = iv / n_vv
        rt, rb = [], []
        for iu in range(n_vu + 1):
            su = (iu / n_vu - 0.5) * 2.0
            au = abs(su)
            half_w = (h_hw * 0.92) * (1.0 - 0.28 * tv)
            x = su * half_w
            y_rear = h_cy - 0.008 + 0.036 * (au ** 1.65)
            y_front = h_min_y - 0.024 + 0.040 * (au ** 1.8)
            y = y_rear * (1.0 - tv) + y_front * tv
            arch_z = -0.038 * (au ** 1.85) * (1.0 - 0.50 * tv)
            rake_z = (h_max_z - 0.024) - 0.008 * tv - 0.012 * (tv ** 2.2)
            spine = 0.0045 * math.exp(-((su / 0.24) ** 2)) * (0.3 + 0.7 * tv)
            z = rake_z + arch_z + spine
            thick = 0.0048 - 0.0022 * tv
            rt.append(bm.verts.new(Vector((x, y, z))))
            rb.append(bm.verts.new(Vector((x, y + 0.001, z - thick))))
        v_top.append(rt)
        v_bot.append(rb)
    for iv in range(n_vv):
        for iu in range(n_vu):
            bm.faces.new((v_top[iv][iu], v_top[iv][iu + 1], v_top[iv + 1][iu + 1], v_top[iv + 1][iu]))
            bm.faces.new((v_bot[iv][iu + 1], v_bot[iv][iu], v_bot[iv + 1][iu], v_bot[iv + 1][iu + 1]))
    for iu in range(n_vu):
        for ri, rev in ((0, False), (n_vv, True)):
            a0, a1, b0, b1 = v_top[ri][iu], v_top[ri][iu + 1], v_bot[ri][iu], v_bot[ri][iu + 1]
            bm.faces.new((a0, b0, b1, a1) if not rev else (a1, b1, b0, a0))
    for iv in range(n_vv):
        for ci, rev in ((0, True), (n_vu, False)):
            a0, a1, b0, b1 = v_top[iv][ci], v_top[iv + 1][ci], v_bot[iv][ci], v_bot[iv + 1][ci]
            bm.faces.new((a0, b0, b1, a1) if not rev else (a1, b1, b0, a0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(helmet.data)
    bm.free()
    set_smooth(helmet)
    bind_rigid_to_bone(helmet, rig, "head")

    # 8. REAL 3D MX GOGGLES + CONFORMAL SMOKED LENS + HORIZONTAL STRAP
    bm_g = bmesh.new()
    bm_l = bmesh.new()
    n_g = 40
    lens_cx = h_hw * 0.71
    lens_cz = 0.029 * z_scale
    g_z0 = eye_z + 0.002
    g_y0 = eye_y - 0.036

    def goggle_pt(ang: float, sc: float):
        ca, sa = math.cos(ang), math.sin(ang)
        gx = math.copysign(abs(ca) ** 0.80, ca) * lens_cx * sc
        gz = math.copysign(abs(sa) ** 0.82, sa) * lens_cz * sc
        if sa < 0:
            gz += math.exp(-((ca / 0.30) ** 2)) * (-sa) * 0.012
        gy = g_y0 + (gx * gx) / (0.160 * (h_hw / 0.102))
        return gx, gy, g_z0 + gz

    gof, gob, gif, gib = [], [], [], []
    for ig in range(n_g):
        ang = 2.0 * math.pi * ig / n_g
        xo, yo, zo = goggle_pt(ang, 1.15)
        xi, yi, zi = goggle_pt(ang, 0.96)
        gof.append(bm_g.verts.new(Vector((xo, yo - 0.0025, zo))))
        gob.append(bm_g.verts.new(Vector((xo * 1.02, yo + 0.024, zo))))
        gif.append(bm_g.verts.new(Vector((xi, yi - 0.0015, zi))))
        gib.append(bm_g.verts.new(Vector((xi, yi + 0.020, zi))))
    for ig in range(n_g):
        ign = (ig + 1) % n_g
        for q in (
            (gof[ig], gof[ign], gif[ign], gif[ig]),
            (gob[ig], gob[ign], gof[ign], gof[ig]),
            (gif[ig], gif[ign], gib[ign], gib[ig]),
            (gib[ig], gib[ign], gob[ign], gob[ig]),
        ):
            try:
                bm_g.faces.new(q)
            except ValueError:
                pass

    # Level wrap-around strap hugging actual helmet shell perimeter
    n_st = 42
    st_rings = []
    rx_s = h_hw + 0.003
    ry_back = abs(h_max_y - h_cy) + 0.003
    ry_front = abs(h_min_y - h_cy) * 0.88
    for k in range(n_st + 1):
        ts = k / n_st
        phi = math.radians(46.0 + ts * 268.0)
        ry_s = ry_back if math.cos(phi) < 0 else ry_front
        px = math.sin(phi) * rx_s
        py = h_cy - math.cos(phi) * ry_s
        out_d = Vector((math.sin(phi), -math.cos(phi), 0.0)).normalized()
        up_d = Vector((0.0, 0.0, 1.0))
        p_m = Vector((px, py, g_z0 + 0.004))
        st_rings.append([
            bm_g.verts.new(p_m - up_d * 0.017),
            bm_g.verts.new(p_m - up_d * 0.017 + out_d * 0.0045),
            bm_g.verts.new(p_m + up_d * 0.017 + out_d * 0.0045),
            bm_g.verts.new(p_m + up_d * 0.017),
        ])
    for k in range(n_st):
        for si in range(4):
            sn = (si + 1) % 4
            bm_g.faces.new((st_rings[k][si], st_rings[k][sn], st_rings[k + 1][sn], st_rings[k + 1][si]))

    # Conformal polar-ring lens (ZERO protruding corners!)
    n_rad = 6
    l_center = bm_l.verts.new(Vector((0.0, g_y0 + 0.003, g_z0 + 0.003)))
    l_rings = []
    for ir in range(1, n_rad + 1):
        tr = ir / n_rad
        ring = []
        for ig in range(n_g):
            ang = 2.0 * math.pi * ig / n_g
            xi, yi, zi = goggle_pt(ang, 1.01 * tr)
            ly = g_y0 + 0.003 + (xi * xi) / (0.160 * (h_hw / 0.102))
            ring.append(bm_l.verts.new(Vector((xi, ly, zi))))
        l_rings.append(ring)
    for ig in range(n_g):
        ign = (ig + 1) % n_g
        bm_l.faces.new((l_center, l_rings[0][ig], l_rings[0][ign]))
    for ir in range(n_rad - 1):
        for ig in range(n_g):
            ign = (ig + 1) % n_g
            bm_l.faces.new((l_rings[ir][ig], l_rings[ir + 1][ig], l_rings[ir + 1][ign], l_rings[ir][ign]))

    bmesh.ops.recalc_face_normals(bm_g, faces=bm_g.faces[:])
    m_g = bpy.data.meshes.new(f"{char_id}_Goggles_Mesh")
    bm_g.to_mesh(m_g)
    bm_g.free()
    goggles = bpy.data.objects.new(f"{char_id}_Goggles", m_g)
    bpy.context.scene.collection.objects.link(goggles)
    set_smooth(goggles)
    smart_uv_object(goggles)
    bind_rigid_to_bone(goggles, rig, "head")

    bmesh.ops.recalc_face_normals(bm_l, faces=bm_l.faces[:])
    m_l = bpy.data.meshes.new(f"{char_id}_GoggleLens_Mesh")
    bm_l.to_mesh(m_l)
    bm_l.free()
    lens = bpy.data.objects.new(f"{char_id}_GoggleLens", m_l)
    bpy.context.scene.collection.objects.link(lens)
    set_smooth(lens)
    bind_rigid_to_bone(lens, rig, "head")

    # 8b. 3D HELMET HARDWARE (chin-bar vent bezel + louver ribs, CNC visor thumb-screws, goggle strap clips!)
    bm_hw = bmesh.new()

    def _add_hw_box(c_vec: Vector, s_xyz, rot_m: Matrix | None = None):
        ret = bmesh.ops.create_cube(bm_hw, size=1.0)
        vs = ret["verts"]
        m = Matrix.Diagonal((s_xyz[0], s_xyz[1], s_xyz[2], 1.0))
        if rot_m is not None:
            m = rot_m.to_4x4() @ m
        bmesh.ops.transform(bm_hw, matrix=Matrix.Translation(c_vec) @ m, verts=vs)
        edges = list({e for v in vs for e in v.link_edges})
        bmesh.ops.bevel(bm_hw, geom=edges, offset=min(s_xyz) * 0.16, segments=1, affect="EDGES", clamp_overlap=True)

    def _add_hw_cyl(center: Vector, axis_v: Vector, rad: float, depth: float, segs: int = 12):
        ax = axis_v.normalized()
        q = Vector((0.0, 0.0, 1.0)).rotation_difference(ax).to_matrix().to_4x4()
        ret = bmesh.ops.create_cone(bm_hw, cap_ends=True, cap_tris=False, segments=segs, radius1=rad, radius2=rad * 0.92, depth=depth)
        bmesh.ops.transform(bm_hw, matrix=Matrix.Translation(center) @ q, verts=ret["verts"])

    # Chin-bar intake vent bezel + 3 horizontal louver ribs (tucked flush into black chin-bar recess!)
    vent_c = Vector((0.0, h_min_y + 0.013, eye_z - 0.088 * z_scale))
    _add_hw_box(vent_c, (0.052 * z_scale, 0.010, 0.004))
    _add_hw_box(vent_c + Vector((0, 0, 0.020 * z_scale)), (0.052 * z_scale, 0.010, 0.004))
    _add_hw_box(vent_c + Vector((-0.024 * z_scale, 0, 0.010 * z_scale)), (0.0045, 0.010, 0.024 * z_scale))
    _add_hw_box(vent_c + Vector((+0.024 * z_scale, 0, 0.010 * z_scale)), (0.0045, 0.010, 0.024 * z_scale))
    for lz in (0.005, 0.010, 0.015):
        _add_hw_box(vent_c + Vector((0, -0.002, lz * z_scale)), (0.044 * z_scale, 0.007, 0.0024))

    # Twin anodized CNC visor thumb-screws at helmet visor temples
    for sgn in (-1.0, 1.0):
        _add_hw_cyl(Vector((sgn * h_hw * 0.87, h_cy - 0.024, h_max_z - 0.044 * z_scale)), Vector((sgn, -0.22, 0.14)), 0.0080, 0.009, segs=14)
        # Twin metallic goggle-strap side retention clips (seated flush where goggle frame meets strap!)
        _add_hw_box(Vector((sgn * (h_hw * 0.90), g_y0 + 0.068, g_z0 + 0.004)), (0.007, 0.018, 0.034 * z_scale))

    bmesh.ops.recalc_face_normals(bm_hw, faces=bm_hw.faces[:])
    m_hw = bpy.data.meshes.new(f"{char_id}_HelmetHardware_Mesh")
    bm_hw.to_mesh(m_hw)
    bm_hw.free()
    helmet_hw = bpy.data.objects.new(f"{char_id}_HelmetHardware", m_hw)
    bpy.context.scene.collection.objects.link(helmet_hw)
    set_smooth(helmet_hw)
    smart_uv_object(helmet_hw)
    bind_rigid_to_bone(helmet_hw, rig, "head")

    # 9. SURFACE-CONFORMING BEVELED CARBON-FIBER ARMOR (Upper + Knee separate so Samira/Rijlo get White knee/shoulder caps!) + STRAPS
    upper_armor_pcs, knee_armor_pcs, strap_pcs = [], [], []
    for side, sgn in (("l", 1.0), ("r", -1.0)):
        p_sh = rig.matrix_world @ rig.data.bones[f"upperarm_{side}"].head_local
        p_el = rig.matrix_world @ rig.data.bones[f"upperarm_{side}"].tail_local
        p_wr = rig.matrix_world @ rig.data.bones[f"lowerarm_{side}"].tail_local
        p_kn = rig.matrix_world @ rig.data.bones[f"thigh_{side}"].tail_local
        ua_d = (p_el - p_sh).normalized()
        la_d = (p_wr - p_el).normalized()

        sh_c = p_sh + Vector((sgn * 0.025 * z_scale, 0.0, 0.025 * z_scale))
        upper_armor_pcs.append(extract_surface_patch(
            jersey_outer_snap, f"ShPad_{side}",
            lambda c, n, sc=sh_c, sgn=sgn, zs=z_scale, shx=abs(p_sh.x), shz=p_sh.z: (c - sc).length < 0.092 * zs and (c.x * sgn > shx - 0.018 * zs) and (c.z > shz - 0.060 * zs) and (n.x * sgn > 0.15 or n.z > 0.35),
            offset_out=0.004, thickness=0.0075, smooth_iters=3,
        ))
        upper_armor_pcs.append(extract_surface_patch(
            jersey_outer_snap, f"ElPad_{side}",
            lambda c, n, pe=p_el, sgn=sgn, zs=z_scale: (c - pe).length < 0.072 * zs and (n.y > 0.05 or n.x * sgn > 0.25),
            offset_out=0.004, thickness=0.0070, smooth_iters=2,
        ))
        for dist_along, p_ref, d_vec, tag in ((-0.055 * z_scale, p_el, ua_d, "ElSt1"), (0.068 * z_scale, p_el, la_d, "ElSt2")):
            strap_pcs.append(extract_surface_patch(
                jersey_outer_snap, f"{tag}_{side}",
                lambda c, n, pr=p_ref, dv=d_vec, da=dist_along, sgn=sgn, zs=z_scale: abs((c - pr).dot(dv) - da) < 0.013 * zs and (c.x * sgn > 0.18 * zs) and (c - (pr + dv * da)).length < 0.095 * zs,
                offset_out=0.003, thickness=0.0038, smooth_iters=2,
            ))

        knee_armor_pcs.append(extract_surface_patch(
            pants_outer_snap, f"KnPad_{side}",
            lambda c, n, pk=p_kn, sgn=sgn, zs=z_scale: (c.x * sgn > 0.02) and abs(c.z - (pk.z + 0.012 * zs)) < 0.074 * zs and (n.y < -0.20),
            offset_out=0.005, thickness=0.011, smooth_iters=3, keel_axis="X", keel_amt=0.006,
        ))
        knee_armor_pcs.append(extract_surface_patch(
            pants_outer_snap, f"ShnPad_{side}",
            lambda c, n, pk=p_kn, sgn=sgn, zs=z_scale: (c.x * sgn > 0.02) and (pk.z - 0.205 * zs < c.z < pk.z - 0.068 * zs) and (n.y < -0.25),
            offset_out=0.004, thickness=0.0085, smooth_iters=3, keel_axis="X", keel_amt=0.004,
        ))
        for z_off, half_h, tag in ((0.088 * z_scale, 0.016 * z_scale, "KnCuff"), (-0.068 * z_scale, 0.013 * z_scale, "KnSt1"), (-0.165 * z_scale, 0.013 * z_scale, "KnSt2")):
            strap_pcs.append(extract_surface_patch(
                pants_outer_snap, f"{tag}_{side}",
                lambda c, n, pk=p_kn, zo=z_off, hh=half_h, sgn=sgn: (c.x * sgn > 0.02) and abs(c.z - (pk.z + zo)) < hh,
                offset_out=0.003, thickness=0.0042, smooth_iters=2,
            ))

    mat_arm_up = make_gltf_pbr_mat(f"{char_id}_MAT_ArmorUpper", base_col=C["armor_upper"], pbr_folder=os.path.join(PBR_ROOT, "Fabric004"), pbr_prefix="Fabric004", uv_scale=24.0, rough_val=0.40, nrm_str=0.38, metal_val=0.14, coat_val=0.26, coat_rough=0.26, use_rough_map=True, rough_min=0.28, rough_max=0.52)
    mat_arm_kn = make_gltf_pbr_mat(f"{char_id}_MAT_ArmorKnee", base_col=C["armor_knee"], pbr_folder=os.path.join(PBR_ROOT, "Fabric004"), pbr_prefix="Fabric004", uv_scale=24.0, rough_val=0.38, nrm_str=0.38, metal_val=0.12, coat_val=0.28, coat_rough=0.24, use_rough_map=True, rough_min=0.28, rough_max=0.52)
    mat_straps = make_gltf_pbr_mat(f"{char_id}_MAT_Straps", base_col=(0.016, 0.018, 0.020), pbr_folder=os.path.join(PBR_ROOT, "Fabric084"), pbr_prefix="Fabric084", uv_scale=30.0, rough_val=0.88, nrm_str=0.60, use_rough_map=True, rough_min=0.76, rough_max=0.95)

    armor_up = join_objects(upper_armor_pcs, f"{char_id}_ArmorUpper", mat_arm_up)
    armor_kn = join_objects(knee_armor_pcs, f"{char_id}_ArmorKnee", mat_arm_kn)
    straps = join_objects(strap_pcs, f"{char_id}_Straps", mat_straps)
    bake_shape_keys(weight_donor)
    for ao in (armor_up, armor_kn, straps):
        transfer_weights_from_donor(ao, weight_donor, rig)

    for tmp in (weight_donor, pants_outer_snap, jersey_outer_snap):
        bpy.data.objects.remove(tmp, do_unlink=True)

    # 10. OPTIMIZE GAME-READY LOD0 POLYGONS BEFORE BAKING (Preserves 100% of silhouette, ~48k-56k tris total!)
    decimate_preserving_rig(helmet, 11000)
    decimate_preserving_rig(jersey, 11500)
    decimate_preserving_rig(pants, 9000)
    decimate_preserving_rig(armor_up, 3200)
    decimate_preserving_rig(armor_kn, 3400)
    decimate_preserving_rig(straps, 3200)

    # Enforce <= 4 normalized bone weights & zero dangling shape keys on EVERY skinned mesh for strict Godot 4.8 compliance!
    all_meshes = [human, eye_obj, brow_obj, lash_obj, hair_obj, jersey, pants, gloves, shoes, helmet, helmet_hw, goggles, lens, armor_up, armor_kn, straps]
    for m_obj in all_meshes:
        bake_shape_keys(m_obj)
        limit_and_normalize_weights(m_obj, rig)

    # 11. REAL 2K CYCLES PBR TEXTURE BAKING -> 100% GODOT 4.8 glTF-NATIVE MATERIALS!
    # Clean non-overlapping Smart UVs on Jersey, Trousers & Helmet right before 2K Diffuse+AO bake
    smart_uv_object(jersey, 0.012)
    smart_uv_object(pants, 0.012)
    smart_uv_object(helmet, 0.012)

    fab_dir, fab_pref = resolve_pbr_pack("fabric_ripstop", "Fabric084")
    met_dir, met_pref = resolve_pbr_pack("metal_alum", "Rubber004")

    jersey.data.materials.clear()
    jersey.data.materials.append(make_source_jersey_shader(spec, z_scale))
    img_j = bake_object_albedo_png(jersey, os.path.join(tex_dir, f"{char_id}_jersey_albedo.png"), res=2048)
    jersey.data.materials.clear()
    jersey.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_Jersey", albedo_img=img_j, pbr_folder=fab_dir, pbr_prefix=fab_pref, uv_scale=30.0, rough_val=0.82, nrm_str=0.68, spec_val=0.16, use_rough_map=True, rough_min=0.72, rough_max=0.92))

    pants.data.materials.clear()
    pants.data.materials.append(make_source_trousers_shader(spec, z_scale))
    img_p = bake_object_albedo_png(pants, os.path.join(tex_dir, f"{char_id}_trousers_albedo.png"), res=2048)
    pants.data.materials.clear()
    pants.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_Trousers", albedo_img=img_p, pbr_folder=os.path.join(PBR_ROOT, "Fabric084"), pbr_prefix="Fabric084", uv_scale=34.0, rough_val=0.86, nrm_str=0.80, spec_val=0.16, use_rough_map=True, rough_min=0.76, rough_max=0.95))

    helmet.data.materials.clear()
    helmet.data.materials.append(make_source_helmet_shader(spec, eye_z))
    img_h = bake_object_albedo_png(helmet, os.path.join(tex_dir, f"{char_id}_helmet_albedo.png"), res=2048)
    helmet.data.materials.clear()
    helmet.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_Helmet", albedo_img=img_h, rough_val=0.14, metal_val=0.08, coat_val=0.96, coat_rough=0.045, spec_val=0.52))

    helmet_hw.data.materials.clear()
    helmet_hw.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_HelmetHardware", base_col=(0.74, 0.77, 0.80), pbr_folder=met_dir, pbr_prefix=met_pref, uv_scale=18.0, rough_val=0.24, nrm_str=0.24, metal_val=0.92, use_rough_map=True, rough_min=0.18, rough_max=0.34))

    # Goggles, iridescent Lens & Gloves clean glTF-native PBR
    goggles.data.materials.clear()
    goggles.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_Goggles", base_col=C["goggle_frame"], pbr_folder=os.path.join(PBR_ROOT, "Rubber004"), pbr_prefix="Rubber004", uv_scale=16.0, rough_val=0.45, nrm_str=0.45, use_rough_map=True, rough_min=0.34, rough_max=0.58))
    ah = C["accent_hex"].lstrip("#")
    a_rgb = tuple((int(ah[i : i + 2], 16) / 255.0) ** 2.2 for i in (0, 2, 4))
    lt = C["lens_tint"]
    lens_irid = (lt[0] * 0.72 + a_rgb[0] * 0.28, lt[1] * 0.72 + a_rgb[1] * 0.28, lt[2] * 0.72 + a_rgb[2] * 0.28)
    lens.data.materials.clear()
    lens.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_GoggleLens", base_col=lens_irid, rough_val=0.025, metal_val=0.32, coat_val=1.0, coat_rough=0.02, alpha_val=0.62, spec_val=0.95))
    gloves.data.materials.clear()
    gloves.data.materials.append(make_gltf_pbr_mat(f"{char_id}_MAT_Gloves", base_col=C["glove"], pbr_folder=os.path.join(PBR_ROOT, "Leather037"), pbr_prefix="Leather037", uv_scale=12.0, rough_val=0.58, nrm_str=0.72, use_rough_map=True, rough_min=0.45, rough_max=0.74))

    # Convert MPFB photographic skin, eyes, brows, lashes, hair & sneakers into 100% glTF-native packed PNG Principled BSDF!
    convert_mpfb_mat_to_gltf_native(human, tint_rgb=spec["skin_tint"], rough_val=0.50, tex_dir=tex_dir, out_tag=f"{char_id}_skin")
    # Add subtle organic skin SSS for Cycles renders (glTF ignores safely while keeping photographic albedo!)
    for m in human.data.materials:
        if m and m.node_tree:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED" and "Subsurface Weight" in n.inputs:
                    n.inputs["Subsurface Weight"].default_value = 0.14
                    if "Subsurface Scale" in n.inputs:
                        n.inputs["Subsurface Scale"].default_value = 0.008
    convert_mpfb_mat_to_gltf_native(eye_obj, tint_rgb=spec["eye_tint"], rough_val=0.04, coat_val=1.0, tex_dir=tex_dir, out_tag=f"{char_id}_eyes")
    convert_mpfb_mat_to_gltf_native(brow_obj, tint_rgb=spec["hair_tint"], rough_val=0.75, tex_dir=tex_dir, out_tag=f"{char_id}_brows", alpha_cut=True)
    convert_mpfb_mat_to_gltf_native(lash_obj, tint_rgb=(0.08, 0.06, 0.05), rough_val=0.70, tex_dir=tex_dir, out_tag=f"{char_id}_lashes", alpha_cut=True)
    if len(hair_obj.data.polygons) > 0:
        convert_mpfb_mat_to_gltf_native(hair_obj, tint_rgb=spec["hair_tint"], rough_val=0.46, tex_dir=tex_dir, out_tag=f"{char_id}_hair", alpha_cut=True)
    sr, sg, sb = C["shoe_tint_rgb"]
    convert_mpfb_mat_to_gltf_native(shoes, tint_rgb=(sr / 180.0, sg / 180.0, sb / 180.0), rough_val=0.72, tex_dir=tex_dir, out_tag=f"{char_id}_shoes", desaturate=True)

    # 12. GROUND TO EXACT Z = 0.0000 & SAVE .BLEND + EXPORT GODOT 4.8 .GLB!
    bpy.context.view_layer.update()
    valid_meshes = [o for o in all_meshes if len(o.data.polygons) > 0]
    min_z = min((o.matrix_world @ v.co).z for o in valid_meshes for v in o.data.vertices)
    if abs(min_z) > 1e-5:
        rig.location.z -= min_z
        bpy.ops.object.select_all(action="DESELECT")
        rig.select_set(True)
        for o in valid_meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
        bpy.context.view_layer.update()

    total_tris = 0
    for o in valid_meshes:
        o.data.calc_loop_triangles()
        total_tris += len(o.data.loop_triangles)
    max_z = max((o.matrix_world @ v.co).z for o in valid_meshes for v in o.data.vertices)
    min_z2 = min((o.matrix_world @ v.co).z for o in valid_meshes for v in o.data.vertices)

    blend_path = os.path.join(out_dir, f"{slug}.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    # Export clean A-pose rigged glTF 2.0 Binary (.glb) for Godot 4.8!
    reset_mpfb_pose(rig)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for o in valid_meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    glb_path = os.path.join(out_dir, f"{slug}.glb")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_def_bones=True,
        export_influence_nb=4,
        export_all_influences=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_image_quality=90,
        export_animations=False,
    )

    # 12b. Non-destructive rig-preserving LOD1 (~18k tris) & LOD2 (~7k tris) GLBs for 12-racer Iris Xe performance!
    glb_lod1_path = os.path.join(out_dir, f"{slug}_lod1.glb")
    glb_lod2_path = os.path.join(out_dir, f"{slug}_lod2.glb")
    tris_lod1 = export_character_lod(rig, valid_meshes, glb_lod1_path, lod_factor=0.31, jpeg_q=84, drop_tiny_tags=())
    tris_lod2 = export_character_lod(rig, valid_meshes, glb_lod2_path, lod_factor=0.115, jpeg_q=78, drop_tiny_tags=("eyelash", "eyebrow"))

    H = max_z - min_z2
    head_cam_z = eye_z - min_z

    manifest = {
        "id": char_id,
        "slug": slug,
        "version": "V2_upgraded_lod",
        "name": spec["name"],
        "country": spec["country"],
        "gender": spec["gender"],
        "has_braid": spec["has_braid"],
        "height_m": round(H, 3),
        "head_cam_z": round(head_cam_z, 4),
        "triangles": total_tris,
        "triangles_lod1": tris_lod1,
        "triangles_lod2": tris_lod2,
        "bones": len(rig.data.bones),
        "accent_hex": C["accent_hex"],
        "blend_path": blend_path,
        "glb_path": glb_path,
        "glb_lod1_path": glb_lod1_path,
        "glb_lod2_path": glb_lod2_path,
    }
    with open(os.path.join(out_dir, "asset_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    imgs = {}
    if do_renders:
        imgs = render_current_character_qa(char_id, assets_root=assets_root, render_samples=render_samples)

    return {
        "id": char_id,
        "name": spec["name"],
        "triangles": total_tris,
        "triangles_lod1": tris_lod1,
        "triangles_lod2": tris_lod2,
        "bones": len(rig.data.bones),
        "height_m": round(H, 3),
        "min_z": round(min_z2, 5),
        "blend_path": blend_path,
        "glb_path": glb_path,
        "glb_lod1_path": glb_lod1_path,
        "glb_lod2_path": glb_lod2_path,
        "renders": list(imgs.keys()),
    }


def export_character_lod(
    rig: bpy.types.Object,
    source_meshes: List[bpy.types.Object],
    glb_out_path: str,
    lod_factor: float,
    jpeg_q: int = 84,
    drop_tiny_tags: tuple = (),
) -> int:
    """Export a clean rig-preserving decimated LOD GLB without touching LOD0 source meshes."""
    dups: List[bpy.types.Object] = []
    total_tris = 0
    try:
        for src in source_meshes:
            low_name = src.name.lower()
            if any(t in low_name for t in drop_tiny_tags):
                continue
            dup = src.copy()
            dup.data = src.data.copy()
            dup.name = f"_TMP_LOD_{src.name}"
            bpy.context.scene.collection.objects.link(dup)
            dup.parent = rig
            dup.matrix_parent_inverse = src.matrix_parent_inverse.copy()

            src.data.calc_loop_triangles()
            cur_tris = len(src.data.loop_triangles)
            if cur_tris >= 320:
                arm_mods = [m for m in dup.modifiers if m.type == "ARMATURE"]
                for m in arm_mods:
                    m.show_viewport = False
                bpy.ops.object.select_all(action="DESELECT")
                dup.select_set(True)
                bpy.context.view_layer.objects.active = dup
                dec = dup.modifiers.new("DecimateLOD", type="DECIMATE")
                dec.ratio = max(0.06, min(0.92, lod_factor))
                dec.use_collapse_triangulate = False
                bpy.ops.object.modifier_apply(modifier="DecimateLOD")
                for m in arm_mods:
                    m.show_viewport = True
                set_smooth(dup)
            limit_and_normalize_weights(dup, rig)
            dup.data.calc_loop_triangles()
            total_tris += len(dup.data.loop_triangles)
            dups.append(dup)

        reset_mpfb_pose(rig)
        bpy.ops.object.select_all(action="DESELECT")
        rig.select_set(True)
        for d in dups:
            d.select_set(True)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.export_scene.gltf(
            filepath=glb_out_path,
            use_selection=True,
            export_format="GLB",
            export_yup=True,
            export_apply=False,
            export_skins=True,
            export_def_bones=True,
            export_influence_nb=4,
            export_all_influences=False,
            export_texcoords=True,
            export_normals=True,
            export_tangents=True,
            export_materials="EXPORT",
            export_image_format="JPEG",
            export_image_quality=jpeg_q,
            export_animations=False,
        )
    finally:
        for d in dups:
            md = d.data
            bpy.data.objects.remove(d, do_unlink=True)
            if md and md.users == 0:
                bpy.data.meshes.remove(md, do_unlink=True)
    return total_tris


def render_current_character_qa(
    char_id: str,
    assets_root: str = r"C:\Antigravity\Downhill Racing 2027\Assets",
    render_samples: int = 28,
) -> Dict[str, str]:
    """Render 5 studio Cycles QA shots of the currently loaded character (fast ~65s, zero timeouts!)."""
    spec = REALISTIC_CHAR_SPECS[char_id]
    slug = spec["slug"]
    out_dir = os.path.join(assets_root, "Characters", slug)
    ren_dir = os.path.join(out_dir, "renders")
    os.makedirs(ren_dir, exist_ok=True)
    with open(os.path.join(out_dir, "asset_manifest.json"), "r", encoding="utf-8") as f:
        manifest = json.load(f)

    rig = bpy.data.objects[f"{char_id}_Rig"]
    H = manifest["height_m"]
    mid_z = H * 0.51
    head_cam_z = manifest["head_cam_z"]

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = render_samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.028
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = 0.08

    if not scene.world:
        scene.world = bpy.data.worlds.new("StudioWorld")
    scene.world.use_nodes = True
    wnt = scene.world.node_tree
    wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wenv = wnt.nodes.new("ShaderNodeTexEnvironment")
    wenv.image = bpy.data.images.load(HDRI_PATH, check_existing=True)
    wbg.inputs["Strength"].default_value = 0.85
    wlp = wnt.nodes.new("ShaderNodeLightPath")
    wbg_cam = wnt.nodes.new("ShaderNodeBackground")
    wbg_cam.inputs["Color"].default_value = (0.068, 0.082, 0.098, 1.0)
    wbg_cam.inputs["Strength"].default_value = 0.85
    wmix = wnt.nodes.new("ShaderNodeMixShader")
    wnt.links.new(wlp.outputs["Is Camera Ray"], wmix.inputs["Fac"])
    wnt.links.new(wenv.outputs["Color"], wbg.inputs["Color"])
    wnt.links.new(wbg.outputs["Background"], wmix.inputs[1])
    wnt.links.new(wbg_cam.outputs["Background"], wmix.inputs[2])
    wnt.links.new(wmix.outputs["Shader"], wout.inputs["Surface"])

    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=4.5, depth=0.04, location=(0.0, 0.0, -0.02))
    floor = bpy.context.active_object
    floor.name = "Studio_Floor"
    fmat = bpy.data.materials.new("Studio_Floor_Mat")
    fmat.use_nodes = True
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.085, 0.098, 0.112, 1.0)
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.88
    floor.data.materials.append(fmat)

    def add_light(name, loc, target, energy, size, col):
        ld = bpy.data.lights.new(name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = col
        lo = bpy.data.objects.new(name, ld)
        bpy.context.scene.collection.objects.link(lo)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - lo.location).to_track_quat("-Z", "Y").to_euler()
        return lo

    l1 = add_light("Key", (-2.2, -2.5, 2.5), (0, 0, 0.95), 230.0, 1.4, (1.0, 0.98, 0.94))
    l2 = add_light("Rim", (1.9, 2.2, 2.3), (0, 0, 1.15), 280.0, 1.1, (0.90, 0.96, 1.0))

    def snap(name, loc, target, lens, w, h):
        cd = bpy.data.cameras.new(name)
        cd.lens = lens
        co = bpy.data.objects.new(name, cd)
        bpy.context.scene.collection.objects.link(co)
        co.location = Vector(loc)
        co.rotation_euler = (Vector(target) - co.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = co
        scene.render.resolution_x = w
        scene.render.resolution_y = h
        out = os.path.join(ren_dir, f"{name}.png")
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(co, do_unlink=True)
        return out

    reset_mpfb_pose(rig)
    imgs = {
        "hero_34": snap("hero_34", (0.95, -2.72, mid_z + 0.16), (0.0, -0.02, mid_z), 54.0, 720, 1080),
        "side_34": snap("side_34", (2.60, -0.45, mid_z + 0.12), (0.0, -0.02, mid_z), 54.0, 640, 960),
        "rear_34": snap("rear_34", (-0.85, 2.55, mid_z + 0.18), (0.0, 0.0, mid_z + 0.02), 54.0, 640, 960),
        "helmet_closeup": snap("helmet_closeup", (0.38, -0.78, head_cam_z + 0.05), (0.0, -0.05, head_cam_z - 0.01), 74.0, 640, 640),
    }
    apply_mpfb_dh_crouch(rig)
    imgs["riding_pose_check"] = snap("riding_pose_check", (1.95, -2.15, 0.98), (0.0, -0.05, 0.78), 50.0, 640, 640)
    reset_mpfb_pose(rig)

    for o in (floor, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)
    return imgs


if __name__ == "__main__":
    import argparse
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--char", default="CHAR-001", help="CHAR-001..CHAR-006 or ALL")
    ap.add_argument("--samples", type=int, default=26)
    ap.add_argument("--no-renders", action="store_true")
    cli = ap.parse_args(argv)
    targets = list(REALISTIC_CHAR_SPECS.keys()) if cli.char.upper() == "ALL" else [cli.char]
    for cid in targets:
        res = build_realistic_character(cid, render_samples=cli.samples, do_renders=not cli.no_renders)
        print(f"[DONE] {cid}: LOD0={res['triangles']} LOD1={res['triangles_lod1']} LOD2={res['triangles_lod2']} bones={res['bones']}")
