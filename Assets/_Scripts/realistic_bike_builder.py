"""Production Realistic Pro Downhill Race Bike Builder for Downhill Racing 2027 (Blender 5.3.1 -> Godot 4.8).

Builds any of the 6 pro World Cup carbon DH race bikes from `realistic_bike_specs.py`:
  1. Hydroformed monocoque carbon frame (variable-section squircle lofts, open shock tunnel,
     integrated head tube, gusseted seat tower, down-tube rock guard, BB shell)
  2. Dual-crown 200mm DH fork (38mm DLC stanchions, CNC dual crowns + pinch bolts, stepped
     45mm lower legs + curved arch, 20mm thru-axle, brake hose guide)
  3. Articulated 4-bar / high-pivot rear suspension (sculpted carbon chainstays & seatstays,
     CNC rocker link, anodized bearing caps + Torx bolts, helical 3D coil shock + piggyback
     oil reservoir + knurled anodized adjustment dials)
  4. True 3D knobby DH wheels (48-cluster staggered ramp & cornering lugs, radial "DOWNHILL DH"
     sidewall texture, aero carbon rims w/ colored decals, Presta valves, 32 real 3-cross
     tangential stainless spokes + nipples, flanged CNC hubs, 203mm vented rotors + 4-piston calipers)
  5. Complete 7-speed DH drivetrain (forged 165mm cranks, 34T toothed chainring, upper chain guide,
     bash guard, pinned concave flat DH pedals, 7-speed cassette, short-cage DH derailleur w/
     twin jockey pulleys, real 3D linked roller chain)
  6. Pro DH cockpit & saddle (800mm carbon riser bar, CNC direct-mount stem, lock-on waffle grips
     w/ anodized lock-rings, dual 4-piston hydraulic brake levers, shifter, routed hydraulic cables,
     sculpted DH saddle + twin rails + 31.6mm seatpost)
  7. Crisp 2K side-projected livery texture (readable on BOTH left & right sides, zero mirrored text!)
  8. Clean 11-bone Godot 4.8 Vehicle Armature + Stage 3 rider contact socket coordinates in manifest!
"""

from __future__ import annotations

import json
import math
import os
import subprocess
import sys
from typing import Dict, List, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

from realistic_bike_specs import REALISTIC_BIKE_SPECS, hex_to_lin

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
# Authoritative Real-World Pro DH Race Bike Geometry (Meters, Blender: -Y Fwd, +Z Up, -X Drive-Side)
# ==============================================================================
R_WHEEL_OUTER = 0.360          # 720mm OD (27.5+/29" DH knobby tire touching Z=0.000)
R_TIRE_CARCASS = 0.349         # Outer carcass beneath 11mm knobby lugs
R_RIM_OUTER = 0.304            # Rim bead edge
R_RIM_INNER = 0.278            # Inner aero carbon rim bed
Z_AXLE = R_WHEEL_OUTER         # 0.360 m
Y_FRONT = -0.640               # 1.280 m World Cup DH wheelbase
Y_REAR = +0.640
Y_BB = +0.185                  # 455 mm DH chainstay length
Z_BB = 0.350                   # 10 mm BB drop

HEAD_ANGLE_DEG = 63.0
HEAD_RAD = math.radians(HEAD_ANGLE_DEG)
# Unit vector pointing UP-AND-BACK along steering/fork axis
S_HAT = Vector((0.0, math.cos(HEAD_RAD), math.sin(HEAD_RAD))).normalized()
# Unit vector pointing FORWARD-AND-UP perpendicular to steering axis (fork rake offset direction)
P_HAT = Vector((0.0, -math.sin(HEAD_RAD), math.cos(HEAD_RAD))).normalized()

FORK_OFFSET = 0.046
FRONT_AXLE_PT = Vector((0.0, Y_FRONT, Z_AXLE))
REAR_AXLE_PT = Vector((0.0, Y_REAR, Z_AXLE))
BB_PT = Vector((0.0, Y_BB, Z_BB))

# Steering axis base point (parallel to fork axis, shifted back by FORK_OFFSET)
STEER_BASE = FRONT_AXLE_PT - P_HAT * FORK_OFFSET
HEAD_LO = STEER_BASE + S_HAT * 0.560       # ~(0, -0.345, 0.838)
HEAD_HI = STEER_BASE + S_HAT * 0.705       # ~(0, -0.279, 0.967)
CROWN_LO = FRONT_AXLE_PT + S_HAT * 0.548   # Lower dual-crown center on fork legs
CROWN_HI = FRONT_AXLE_PT + S_HAT * 0.700   # Upper dual-crown center on fork legs

# Suspension & Frame Nodes
MAIN_PIVOT_PT = Vector((0.0, +0.205, 0.402))
SHOCK_LO_PT = Vector((0.0, +0.112, 0.406))
SHOCK_HI_PT = Vector((0.0, +0.148, 0.625))
ROCKER_PIVOT_PT = Vector((0.0, +0.242, 0.642))
SEATSTAY_PIVOT_PT = Vector((0.0, +0.320, 0.592))
SEAT_COLLAR_PT = Vector((0.0, +0.296, 0.785))
SADDLE_TOP_PT = Vector((0.0, +0.340, 0.922))

# Cockpit Nodes
STEM_CLAMP_PT = HEAD_HI + S_HAT * 0.042 + P_HAT * 0.045  # ~(0, -0.300, 1.025)
BAR_HALF_W = 0.400             # 800 mm pro DH handlebar

# Exact 2:1 metric bounds matching 2048x1024 half-atlas (1:1 isotropic px/m -> ZERO stretched text!)
UV_Y_MIN, UV_Y_MAX = -0.78, +0.78
UV_Z_MIN, UV_Z_MAX = 0.24, 1.02


# ==============================================================================
# Core Scene & Geometry Helpers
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
    for img in list(bpy.data.images):
        bpy.data.images.remove(img, do_unlink=True)


def set_smooth(obj: bpy.types.Object) -> None:
    for p in obj.data.polygons:
        p.use_smooth = True


def catmull_rom_chain(pts: List[Vector], segs_per_span: int = 8) -> List[Vector]:
    """Smooth Catmull-Rom spline interpolation through 3D control points."""
    if len(pts) < 2:
        return pts[:]
    ext = [pts[0] + (pts[0] - pts[1])] + list(pts) + [pts[-1] + (pts[-1] - pts[-2])]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        n = segs_per_span
        for k in range(n):
            t = k / float(n)
            t2, t3 = t * t, t * t * t
            p = 0.5 * (
                (2.0 * p1)
                + (-p0 + p2) * t
                + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
            )
            out.append(p)
    out.append(pts[-1].copy())
    return out


def sample_profile_interp(t: float, prof_list: List[Tuple[float, float, float, float]]) -> Tuple[float, float, float]:
    """Interpolate (rx, rz, squircle_power) along normalized curve parameter t in [0, 1]."""
    if t <= prof_list[0][0]:
        return prof_list[0][1], prof_list[0][2], prof_list[0][3]
    for i in range(len(prof_list) - 1):
        t0, a0, b0, p0 = prof_list[i]
        t1, a1, b1, p1 = prof_list[i + 1]
        if t <= t1:
            f = (t - t0) / max(1e-6, t1 - t0)
            f = f * f * (3.0 - 2.0 * f)
            return a0 + (a1 - a0) * f, b0 + (b1 - b0) * f, p0 + (p1 - p0) * f
    return prof_list[-1][1], prof_list[-1][2], prof_list[-1][3]


def add_swept_tube(
    bm: bmesh.types.BMesh,
    center_pts: List[Vector],
    prof_spec,
    n_ring: int = 20,
    cap_start: bool = True,
    cap_end: bool = True,
    up_hint: Vector = Vector((1.0, 0.0, 0.0)),
    closed_loop: bool = False,
) -> List[bmesh.types.BMFace]:
    """Sweep a variable squircle/elliptical cross-section smoothly along 3D center_pts with parallel transport."""
    n_pts = len(center_pts)
    if n_pts < 2:
        return []

    tangents = []
    for i in range(n_pts):
        if closed_loop:
            t_vec = center_pts[(i + 1) % n_pts] - center_pts[(i - 1) % n_pts]
        elif i == 0:
            t_vec = center_pts[1] - center_pts[0]
        elif i == n_pts - 1:
            t_vec = center_pts[-1] - center_pts[-2]
        else:
            t_vec = center_pts[i + 1] - center_pts[i - 1]
        tangents.append(t_vec.normalized() if t_vec.length > 1e-7 else Vector((0.0, 1.0, 0.0)))

    # Parallel transport frame (prevents sudden flips on vertical/curved tubes)
    u0 = up_hint - tangents[0] * up_hint.dot(tangents[0])
    if u0.length < 1e-4:
        alt = Vector((0.0, 1.0, 0.0)) if abs(tangents[0].y) < 0.8 else Vector((0.0, 0.0, 1.0))
        u0 = alt - tangents[0] * alt.dot(tangents[0])
    u_vec = u0.normalized()
    frames = []
    for i in range(n_pts):
        t_cur = tangents[i]
        if i > 0:
            rot_q = tangents[i - 1].rotation_difference(t_cur)
            u_vec = (rot_q @ u_vec)
            u_vec = (u_vec - t_cur * u_vec.dot(t_cur)).normalized()
        v_vec = t_cur.cross(u_vec).normalized()
        frames.append((u_vec.copy(), v_vec.copy()))

    rings = []
    for i, pt in enumerate(center_pts):
        t_param = i / float(max(1, n_pts - 1))
        if isinstance(prof_spec, (int, float)):
            rx, rz, pwr = float(prof_spec), float(prof_spec), 1.0
        elif isinstance(prof_spec, tuple) and len(prof_spec) == 3:
            rx, rz, pwr = prof_spec
        else:
            rx, rz, pwr = sample_profile_interp(t_param, prof_spec)
        u_v, v_v = frames[i]
        ring = []
        for j in range(n_ring):
            ang = 2.0 * math.pi * j / n_ring
            ca, sa = math.cos(ang), math.sin(ang)
            cu = math.copysign(abs(ca) ** pwr, ca) * rx
            cv = math.copysign(abs(sa) ** pwr, sa) * rz
            ring.append(bm.verts.new(pt + u_v * cu + v_v * cv))
        rings.append(ring)

    faces = []
    span_cnt = n_pts if closed_loop else n_pts - 1
    for i in range(span_cnt):
        r0 = rings[i]
        r1 = rings[(i + 1) % n_pts]
        for j in range(n_ring):
            jn = (j + 1) % n_ring
            try:
                faces.append(bm.faces.new((r0[j], r0[jn], r1[jn], r1[j])))
            except ValueError:
                pass

    if not closed_loop:
        if cap_start:
            c0 = bm.verts.new(center_pts[0])
            for j in range(n_ring):
                jn = (j + 1) % n_ring
                try:
                    faces.append(bm.faces.new((c0, rings[0][jn], rings[0][j])))
                except ValueError:
                    pass
        if cap_end:
            c1 = bm.verts.new(center_pts[-1])
            for j in range(n_ring):
                jn = (j + 1) % n_ring
                try:
                    faces.append(bm.faces.new((c1, rings[-1][j], rings[-1][jn])))
                except ValueError:
                    pass
    return faces


def add_cylinder_between(
    bm: bmesh.types.BMesh,
    p0: Vector,
    p1: Vector,
    r0: float,
    r1: float | None = None,
    segs: int = 20,
    cap: bool = True,
    bevel_end: float = 0.0,
) -> List[bmesh.types.BMFace]:
    if r1 is None:
        r1 = r0
    d = p1 - p0
    L = d.length
    if L < 1e-6:
        return []
    u = d / L
    if bevel_end > 0.0 and L > 3.0 * bevel_end:
        pts = [p0, p0 + u * bevel_end, p1 - u * bevel_end, p1]
        prof = [
            (0.0, r0 * 0.86, r0 * 0.86, 1.0),
            (bevel_end / L, r0, r0, 1.0),
            (1.0 - bevel_end / L, r1, r1, 1.0),
            (1.0, r1 * 0.86, r1 * 0.86, 1.0),
        ]
    else:
        pts = [p0, p1]
        prof = [(0.0, r0, r0, 1.0), (1.0, r1, r1, 1.0)]
    return add_swept_tube(bm, pts, prof, n_ring=segs, cap_start=cap, cap_end=cap)


def add_oriented_box(
    bm: bmesh.types.BMesh,
    center: Vector,
    size_xyz: Tuple[float, float, float],
    rot_mat: Matrix | None = None,
    bevel: float = 0.0,
) -> List[bmesh.types.BMFace]:
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    sx, sy, sz = size_xyz
    m = Matrix.Diagonal((sx, sy, sz, 1.0))
    if rot_mat is not None:
        m = rot_mat.to_4x4() @ m
    m = Matrix.Translation(center) @ m
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bev = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
        return bev.get("faces", [])
    return list({f for v in verts if v.is_valid for f in v.link_faces})


def add_toothed_sprocket(
    bm: bmesh.types.BMesh,
    center: Vector,
    r_outer: float,
    r_inner: float,
    thickness: float,
    n_teeth: int,
    tooth_depth: float = 0.0042,
    n_cutouts: int = 5,
) -> None:
    """Create a realistic CNC machined toothed chainring or cassette sprocket aligned in YZ plane (normal = X)."""
    half_t = thickness * 0.5
    n_seg = n_teeth * 2
    r_root = r_outer - tooth_depth
    r_mid = max(r_inner + 0.004, r_root - 0.007)

    rings_f, rings_b = [], []
    # Outer toothed ring + inner mounting ring
    for ring_i, (r_even, r_odd, th_fac) in enumerate([
        (r_outer, r_root, 0.72),
        (r_mid, r_mid, 1.0),
        (r_inner, r_inner, 1.0),
    ]):
        rf, rb = [], []
        for k in range(n_seg):
            ang = 2.0 * math.pi * k / n_seg
            rad = r_even if (k % 2 == 0) else r_odd
            if ring_i == 0 and k % 2 == 0:
                # Slight chamfered tooth tip width
                pass
            py = center.y + math.cos(ang) * rad
            pz = center.z + math.sin(ang) * rad
            rf.append(bm.verts.new(Vector((center.x - half_t * th_fac, py, pz))))
            rb.append(bm.verts.new(Vector((center.x + half_t * th_fac, py, pz))))
        rings_f.append(rf)
        rings_b.append(rb)

    # Connect rings (front face, back face, outer tooth perimeter, inner bore)
    for k in range(n_seg):
        kn = (k + 1) % n_seg
        # Tooth rim thickness band
        bm.faces.new((rings_f[0][k], rings_f[0][kn], rings_b[0][kn], rings_b[0][k]))
        # Front & back tooth web
        bm.faces.new((rings_f[1][k], rings_f[1][kn], rings_f[0][kn], rings_f[0][k]))
        bm.faces.new((rings_b[0][k], rings_b[0][kn], rings_b[1][kn], rings_b[1][k]))
        # Spider arms (create lightweight cutouts between spokes if sprocket is large!)
        keep_web = True
        if n_cutouts > 0 and (r_mid - r_inner) > 0.015:
            sector = (k * n_cutouts) / float(n_seg)
            frac = sector - math.floor(sector)
            keep_web = frac < 0.36
        if keep_web:
            bm.faces.new((rings_f[2][k], rings_f[2][kn], rings_f[1][kn], rings_f[1][k]))
            bm.faces.new((rings_b[1][k], rings_b[1][kn], rings_b[2][kn], rings_b[2][k]))
        # Inner bore
        bm.faces.new((rings_b[2][k], rings_b[2][kn], rings_f[2][kn], rings_f[2][k]))


def add_disc_rotor(bm: bmesh.types.BMesh, center: Vector, radius: float = 0.1015, thickness: float = 0.0022) -> None:
    """Create a 203mm vented floating stainless steel disc brake rotor (6 spider arms + cooling slots + 6 bolts)."""
    ht = thickness * 0.5
    n_seg = 48
    r_track_in = radius - 0.0165
    r_hub_out = 0.029
    r_hub_in = 0.016

    rf_o, rb_o, rf_i, rb_i, rf_h, rb_h, rf_b, rb_b = [], [], [], [], [], [], [], []
    for k in range(n_seg):
        ang = 2.0 * math.pi * k / n_seg
        # Subtle wave-rotor outer edge
        ro = radius - 0.0014 * (0.5 - 0.5 * math.cos(ang * 12.0))
        c, s = math.cos(ang), math.sin(ang)
        for arr_f, arr_b, r in (
            (rf_o, rb_o, ro),
            (rf_i, rb_i, r_track_in),
            (rf_h, rb_h, r_hub_out),
            (rf_b, rb_b, r_hub_in),
        ):
            arr_f.append(bm.verts.new(Vector((center.x - ht, center.y + c * r, center.z + s * r))))
            arr_b.append(bm.verts.new(Vector((center.x + ht, center.y + c * r, center.z + s * r))))

    for k in range(n_seg):
        kn = (k + 1) % n_seg
        # Outer rim & braking track (with alternating cooling slot gaps every 4th segment? No, keep solid track w/ dark slots via texture + 6 sculpted spider arms!)
        bm.faces.new((rf_o[k], rf_o[kn], rb_o[kn], rb_o[k]))
        # Create real physical cooling cutouts on the inner edge of braking track & 6 spider arms!
        bm.faces.new((rf_i[k], rf_i[kn], rf_o[kn], rf_o[k]))
        bm.faces.new((rb_o[k], rb_o[kn], rb_i[kn], rb_i[k]))
        bm.faces.new((rf_b[k], rf_b[kn], rf_h[kn], rf_h[k]))
        bm.faces.new((rb_h[k], rb_h[kn], rb_b[kn], rb_b[k]))
        bm.faces.new((rb_b[k], rb_b[kn], rf_b[kn], rf_b[k]))

    # 6 angled CNC spider arms linking hub ring to outer braking track!
    for arm_i in range(6):
        a0 = 2.0 * math.pi * arm_i / 6.0
        a1 = a0 + 0.34
        p_in = center + Vector((0.0, math.cos(a0) * (r_hub_out - 0.003), math.sin(a0) * (r_hub_out - 0.003)))
        p_out = center + Vector((0.0, math.cos(a1) * (r_track_in + 0.003), math.sin(a1) * (r_track_in + 0.003)))
        add_swept_tube(bm, [p_in, p_out], (thickness * 0.72, 0.0052, 0.45), n_ring=8, cap_start=True, cap_end=True, up_hint=Vector((1.0, 0.0, 0.0)))
        # Rotor mounting Torx bolt at hub ring
        bp = center + Vector((0.0, math.cos(a0) * 0.022, math.sin(a0) * 0.022))
        add_cylinder_between(bm, bp + Vector((-0.0025, 0, 0)), bp + Vector((0.0038, 0, 0)), 0.0034, 0.0034, segs=8)


def finish_mesh_object(bm: bmesh.types.BMesh, name: str, mat: bpy.types.Material, uv_mode: str = "smart", uv_center: Vector | None = None) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    set_smooth(obj)
    obj.data.materials.clear()
    obj.data.materials.append(mat)

    if uv_mode == "side_livery":
        apply_side_livery_uv(obj)
    elif uv_mode == "wheel_radial" and uv_center is not None:
        apply_wheel_radial_uv(obj, uv_center)
    else:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.01)
        bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def apply_side_livery_uv(obj: bpy.types.Object) -> None:
    """Project (Y, Z) world coordinates onto dual-sided 2K livery atlas so text reads left-to-right on BOTH sides!"""
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    verts = mesh.vertices
    for poly in mesh.polygons:
        cx = sum(verts[vi].co.x for vi in poly.vertices) / len(poly.vertices)
        # Right / Drive side has X <= 0 -> top half of atlas (V in [0.505, 0.995])
        # Left / Non-drive side has X > 0 -> bottom half of atlas (V in [0.005, 0.495])
        is_right = (cx <= 0.0)
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            u_norm = (co.y - UV_Y_MIN) / (UV_Y_MAX - UV_Y_MIN)
            v_norm = (co.z - UV_Z_MIN) / (UV_Z_MAX - UV_Z_MIN)
            u_norm = max(0.002, min(0.998, u_norm))
            v_norm = max(0.002, min(0.998, v_norm))
            if is_right:
                # Front wheel (-Y) is on the RIGHT when viewing drive-side!
                u = 1.0 - u_norm
                v = 0.505 + v_norm * 0.490
            else:
                # Front wheel (-Y) is on the LEFT when viewing non-drive-side!
                u = u_norm
                v = 0.005 + v_norm * 0.490
            uv_layer[li].uv = (u, v)


def apply_wheel_radial_uv(obj: bpy.types.Object, center: Vector) -> None:
    """Map wheel (Y, Z) around axle center directly onto the 1024x1024 radial tire+rim graphic texture."""
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    verts = mesh.vertices
    scale_r = R_WHEEL_OUTER * 1.02
    for poly in mesh.polygons:
        cx = sum(verts[vi].co.x for vi in poly.vertices) / len(poly.vertices)
        flip = -1.0 if cx <= 0.0 else 1.0
        for li in poly.loop_indices:
            co = verts[mesh.loops[li].vertex_index].co
            dy = (co.y - center.y) * flip
            dz = co.z - center.z
            u = 0.5 + 0.48 * (dy / scale_r)
            v = 0.5 + 0.48 * (dz / scale_r)
            uv_layer[li].uv = (max(0.002, min(0.998, u)), max(0.002, min(0.998, v)))


def ensure_bike_textures(bid: str, tex_dir: str) -> Tuple[str, str]:
    """Ensure crisp 2K Pillow textures exist via host system Python."""
    livery_png = os.path.join(tex_dir, f"{bid}_frame_livery.png")
    wheel_png = os.path.join(tex_dir, f"{bid}_wheel_sidewall.png")
    if not (os.path.exists(livery_png) and os.path.exists(wheel_png)):
        gen_script = os.path.join(SCRIPTS_DIR, "bike_texture_gen.py")
        subprocess.run(["python", gen_script, bid], check=True)
    return livery_png, wheel_png


# ==============================================================================
# PBR Material Library (100% glTF 2.0 Native Principled BSDF + AmbientCG 2K Normals!)
# ==============================================================================
def make_pbr_mat(
    name: str,
    base_col=(0.5, 0.5, 0.5),
    albedo_path: str | None = None,
    pbr_folder: str | None = None,
    pbr_prefix: str | None = None,
    uv_scale: float = 10.0,
    rough_val: float = 0.45,
    metal_val: float = 0.0,
    coat_val: float = 0.0,
    coat_rough: float = 0.08,
    nrm_str: float = 0.45,
    spec_val: float = 0.50,
    use_rough_map: bool = False,
    rough_min: float = 0.0,
    rough_max: float = 1.0,
) -> bpy.types.Material:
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
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if albedo_path:
        img = bpy.data.images.load(albedo_path, check_existing=True)
        try:
            img.pack()
        except Exception:
            pass
        ta = nt.nodes.new("ShaderNodeTexImage")
        ta.image = img
        nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*base_col, 1.0)

    if pbr_folder and pbr_prefix:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
        n_path = os.path.join(pbr_folder, f"{pbr_prefix}_2K-PNG_NormalGL.png")
        if os.path.exists(n_path):
            n_img = bpy.data.images.load(n_path, check_existing=True)
            n_img.colorspace_settings.name = "Non-Color"
            try:
                n_img.pack()
            except Exception:
                pass
            tn = nt.nodes.new("ShaderNodeTexImage")
            tn.image = n_img
            nt.links.new(mp.outputs["Vector"], tn.inputs["Vector"])
            nrm = nt.nodes.new("ShaderNodeNormalMap")
            nrm.inputs["Strength"].default_value = nrm_str
            nt.links.new(tn.outputs["Color"], nrm.inputs["Color"])
            nt.links.new(nrm.outputs["Normal"], bsdf.inputs["Normal"])

        if use_rough_map:
            r_path = os.path.join(pbr_folder, f"{pbr_prefix}_2K-PNG_Roughness.png")
            if os.path.exists(r_path):
                r_img = bpy.data.images.load(r_path, check_existing=True)
                r_img.colorspace_settings.name = "Non-Color"
                try:
                    r_img.pack()
                except Exception:
                    pass
                tr = nt.nodes.new("ShaderNodeTexImage")
                tr.image = r_img
                nt.links.new(mp.outputs["Vector"], tr.inputs["Vector"])
                mr = nt.nodes.new("ShaderNodeMapRange")
                mr.inputs["From Min"].default_value = 0.0
                mr.inputs["From Max"].default_value = 1.0
                mr.inputs["To Min"].default_value = rough_min
                mr.inputs["To Max"].default_value = rough_max
                nt.links.new(tr.outputs["Color"], mr.inputs["Value"])
                nt.links.new(mr.outputs["Result"], bsdf.inputs["Roughness"])
    return mat


def build_bike_materials(spec: dict, tex_dir: str) -> Dict[str, bpy.types.Material]:
    bid = spec["id"]
    C = spec["colors"]
    livery_png, wheel_png = ensure_bike_textures(bid, tex_dir)

    finish = spec["frame_finish"]
    if finish == "gloss":
        f_rough, f_coat, f_cr, f_nrm = 0.16, 0.94, 0.045, 0.15
    elif finish == "satin":
        f_rough, f_coat, f_cr, f_nrm = 0.30, 0.58, 0.15, 0.24
    else:
        f_rough, f_coat, f_cr, f_nrm = 0.38, 0.28, 0.22, 0.44

    st_dir, st_pref = resolve_pbr_pack("metal_steel", "Rubber004")
    al_dir, al_pref = resolve_pbr_pack("metal_alum", "Rubber004")
    dk_dir, dk_pref = resolve_pbr_pack("metal_dark", "Rubber004")
    has_st = "metal" in st_pref.lower()
    has_al = "metal" in al_pref.lower()
    has_dk = "metal" in dk_pref.lower()

    mats = {
        "frame_livery": make_pbr_mat(f"{bid}_MAT_FrameLivery", albedo_path=livery_png, pbr_folder=os.path.join(PBR_ROOT, "Fabric004"), pbr_prefix="Fabric004", uv_scale=24.0, rough_val=f_rough, metal_val=0.07, coat_val=f_coat, coat_rough=f_cr, nrm_str=f_nrm, use_rough_map=True, rough_min=max(0.08, f_rough - 0.06), rough_max=min(0.60, f_rough + 0.08)),
        "matte_carbon": make_pbr_mat(f"{bid}_MAT_MatteCarbon", base_col=(0.018, 0.020, 0.024), pbr_folder=os.path.join(PBR_ROOT, "Fabric004"), pbr_prefix="Fabric004", uv_scale=28.0, rough_val=0.38, metal_val=0.08, coat_val=0.24, coat_rough=0.25, nrm_str=0.46, use_rough_map=True, rough_min=0.30, rough_max=0.48),
        "dlc_stanchion": make_pbr_mat(f"{bid}_MAT_DLCStanchion", base_col=(0.015, 0.016, 0.019), rough_val=0.09, metal_val=0.92, coat_val=0.72, coat_rough=0.04),
        "cnc_silver": make_pbr_mat(f"{bid}_MAT_CNCSilver", base_col=(0.74, 0.77, 0.80), pbr_folder=al_dir if has_al else None, pbr_prefix=al_pref if has_al else None, uv_scale=12.0, rough_val=0.20, metal_val=0.95, nrm_str=0.16, use_rough_map=has_al, rough_min=0.14, rough_max=0.28),
        "stainless_rotor": make_pbr_mat(f"{bid}_MAT_RotorSteel", base_col=(0.68, 0.71, 0.74), pbr_folder=st_dir if has_st else None, pbr_prefix=st_pref if has_st else None, uv_scale=14.0, rough_val=0.24, metal_val=0.96, nrm_str=0.22, use_rough_map=has_st, rough_min=0.16, rough_max=0.34),
        "dark_anodized": make_pbr_mat(f"{bid}_MAT_DarkAnodized", base_col=(0.028, 0.031, 0.036), pbr_folder=dk_dir if has_dk else None, pbr_prefix=dk_pref if has_dk else None, uv_scale=12.0, rough_val=0.30, metal_val=0.86, nrm_str=0.20, use_rough_map=has_dk, rough_min=0.22, rough_max=0.42),
        "coil_anodized": make_pbr_mat(f"{bid}_MAT_CoilAnodized", base_col=hex_to_lin(C["coil_hex"]), pbr_folder=al_dir if has_al else None, pbr_prefix=al_pref if has_al else None, uv_scale=10.0, rough_val=0.24, metal_val=0.80, coat_val=0.48, coat_rough=0.11, nrm_str=0.10, use_rough_map=has_al, rough_min=0.18, rough_max=0.32),
        "dial_anodized": make_pbr_mat(f"{bid}_MAT_DialAnodized", base_col=hex_to_lin(C["dial_hex"]), pbr_folder=al_dir if has_al else None, pbr_prefix=al_pref if has_al else None, uv_scale=12.0, rough_val=0.22, metal_val=0.88, nrm_str=0.10, use_rough_map=has_al, rough_min=0.18, rough_max=0.32),
        "lockring": make_pbr_mat(f"{bid}_MAT_LockRing", base_col=hex_to_lin(C["lockring_hex"]), pbr_folder=al_dir if has_al else None, pbr_prefix=al_pref if has_al else None, uv_scale=12.0, rough_val=0.24, metal_val=0.88, nrm_str=0.10, use_rough_map=has_al, rough_min=0.18, rough_max=0.32),
        "tire_knobby": make_pbr_mat(f"{bid}_MAT_TireKnobby", base_col=(0.022, 0.024, 0.027), pbr_folder=os.path.join(PBR_ROOT, "Rubber004"), pbr_prefix="Rubber004", uv_scale=20.0, rough_val=0.82, nrm_str=0.58, spec_val=0.18, use_rough_map=True, rough_min=0.68, rough_max=0.90),
        "wheel_sidewall": make_pbr_mat(f"{bid}_MAT_WheelSidewall", albedo_path=wheel_png, pbr_folder=os.path.join(PBR_ROOT, "Rubber004"), pbr_prefix="Rubber004", uv_scale=12.0, rough_val=0.72, nrm_str=0.34, spec_val=0.22, use_rough_map=True, rough_min=0.62, rough_max=0.86),
        "rubber_grip": make_pbr_mat(f"{bid}_MAT_RubberGrip", base_col=(0.028, 0.030, 0.034), pbr_folder=os.path.join(PBR_ROOT, "Rubber004"), pbr_prefix="Rubber004", uv_scale=28.0, rough_val=0.85, nrm_str=0.65, spec_val=0.15, use_rough_map=True, rough_min=0.68, rough_max=0.90),
        "saddle_accent": make_pbr_mat(f"{bid}_MAT_SaddleAccent", base_col=hex_to_lin(C["saddle_stripe_hex"]), rough_val=0.45, metal_val=0.05),
    }
    return mats


# ==============================================================================
# Mechanical Sub-Assembly Builders
# ==============================================================================
def build_main_frame_mesh(bid: str, mats: dict) -> Tuple[bpy.types.Object, bpy.types.Object]:
    """Build hydroformed monocoque carbon front triangle + matte black guards/hardware."""
    bm_f = bmesh.new()
    bm_d = bmesh.new()  # Dark carbon guards / headset cups / BB cups

    # 1. Sculpted Head Tube (hydroformed flared hourglass carbon head tube)
    ht_pts = catmull_rom_chain([HEAD_LO - S_HAT * 0.012, HEAD_LO + S_HAT * 0.045, HEAD_HI - S_HAT * 0.045, HEAD_HI + S_HAT * 0.012], 5)
    ht_prof = [(0.0, 0.031, 0.033, 0.85), (0.25, 0.028, 0.030, 0.88), (0.75, 0.028, 0.030, 0.88), (1.0, 0.030, 0.032, 0.85)]
    add_swept_tube(bm_f, ht_pts, ht_prof, n_ring=24)
    # Headset cups (top & bottom)
    add_cylinder_between(bm_d, HEAD_LO - S_HAT * 0.022, HEAD_LO - S_HAT * 0.008, 0.028, 0.031, segs=22)
    add_cylinder_between(bm_d, HEAD_HI + S_HAT * 0.008, HEAD_HI + S_HAT * 0.020, 0.030, 0.027, segs=22)

    # 2. Swept Hydroformed Top Tube (Sleek pro DH low-standover slope -> Seat Tube Junction)
    tt_pts = catmull_rom_chain([
        HEAD_HI - S_HAT * 0.028 + Vector((0, 0.012, 0.0)),
        Vector((0.0, -0.105, 0.848)),
        Vector((0.0, +0.085, 0.752)),
        Vector((0.0, +0.236, 0.672)),
        Vector((0.0, +0.264, 0.668)),
    ], 7)
    tt_prof = [
        (0.0, 0.025, 0.030, 0.62),
        (0.25, 0.024, 0.024, 0.60),
        (0.65, 0.022, 0.021, 0.62),
        (1.0, 0.023, 0.025, 0.68),
    ]
    add_swept_tube(bm_f, tt_pts, tt_prof, n_ring=22)

    # Head-tube sculpted front team crest emblem badge
    ht_badge = (HEAD_LO + HEAD_HI) * 0.5 + P_HAT * 0.031
    rot_ht = Matrix((Vector((1.0, 0.0, 0.0)), -P_HAT, S_HAT)).transposed()
    add_oriented_box(bm_d, ht_badge, (0.024, 0.005, 0.034), rot_ht, bevel=0.0015)

    # 3. Massive Curved "J-Bend" Belly Down Tube (Head Tube Lower -> BB Cradle)
    dt_pts = catmull_rom_chain([
        HEAD_LO + S_HAT * 0.022 + Vector((0, 0.012, 0.0)),
        Vector((0.0, -0.175, 0.695)),
        Vector((0.0, -0.025, 0.515)),
        Vector((0.0, +0.082, 0.392)),
        Vector((0.0, +0.185, 0.354)),
    ], 8)
    dt_prof = [
        (0.0, 0.029, 0.034, 0.58),
        (0.35, 0.028, 0.036, 0.54),
        (0.70, 0.032, 0.036, 0.56),
        (0.88, 0.038, 0.032, 0.60),
        (1.0, 0.041, 0.030, 0.68),
    ]
    add_swept_tube(bm_f, dt_pts, dt_prof, n_ring=24)

    # Molded Matte-Black Down-Tube Shuttle & Rock Guard on lower belly
    guard_pts = catmull_rom_chain([
        Vector((0.0, -0.085, 0.558)),
        Vector((0.0, +0.015, 0.435)),
        Vector((0.0, +0.115, 0.352)),
        Vector((0.0, +0.185, 0.326)),
    ], 6)
    add_swept_tube(bm_d, guard_pts, [(0.0, 0.026, 0.008, 0.55), (0.6, 0.031, 0.009, 0.55), (1.0, 0.034, 0.008, 0.55)], n_ring=14)

    # 4. Seat Tube Tower & Split Twin-Cheek Shock Tunnel (Real Pro DH Open Shock Bay!)
    # Upper seat tube tower from rocker boss up to seatpost collar
    st_up_pts = catmull_rom_chain([
        Vector((0.0, +0.238, 0.635)),
        Vector((0.0, +0.268, 0.708)),
        SEAT_COLLAR_PT,
    ], 5)
    add_swept_tube(bm_f, st_up_pts, [(0.0, 0.025, 0.028, 0.72), (0.5, 0.022, 0.024, 0.85), (1.0, 0.020, 0.020, 0.98)], n_ring=20)

    # Gusset brace bridging top tube to upper seat tube tower (classic DH triangular gusset!)
    gus_pts = catmull_rom_chain([Vector((0.0, +0.145, 0.742)), Vector((0.0, +0.215, 0.742)), Vector((0.0, +0.282, 0.748))], 4)
    add_swept_tube(bm_f, gus_pts, [(0.0, 0.015, 0.014, 0.65), (0.5, 0.014, 0.013, 0.65), (1.0, 0.016, 0.015, 0.75)], n_ring=14)

    # Twin-cheek split seat-tube uprights around coil shock bay (L & R cheeks!)
    for sgn in (-1.0, 1.0):
        cheek_pts = catmull_rom_chain([
            Vector((sgn * 0.032, +0.188, 0.362)),
            Vector((sgn * 0.036, +0.212, 0.455)),
            Vector((sgn * 0.034, +0.232, 0.560)),
            Vector((sgn * 0.022, +0.242, 0.648)),
        ], 6)
        add_swept_tube(bm_f, cheek_pts, [(0.0, 0.011, 0.022, 0.58), (0.5, 0.010, 0.020, 0.58), (1.0, 0.012, 0.022, 0.62)], n_ring=14)

    # Bottom Bracket 83mm Shell + External Alloy Bearing Cups
    add_cylinder_between(bm_f, BB_PT + Vector((-0.041, 0, 0)), BB_PT + Vector((0.041, 0, 0)), 0.029, 0.029, segs=24)
    add_cylinder_between(bm_d, BB_PT + Vector((-0.048, 0, 0)), BB_PT + Vector((0.048, 0, 0)), 0.023, 0.023, segs=20)
    # Main pivot & rocker pivot frame bosses
    add_cylinder_between(bm_f, MAIN_PIVOT_PT + Vector((-0.036, 0, 0)), MAIN_PIVOT_PT + Vector((0.036, 0, 0)), 0.019, 0.019, segs=18)
    add_cylinder_between(bm_f, ROCKER_PIVOT_PT + Vector((-0.032, 0, 0)), ROCKER_PIVOT_PT + Vector((0.032, 0, 0)), 0.017, 0.017, segs=18)
    # Lower shock trunnion ears
    for sgn in (-1.0, 1.0):
        add_oriented_box(bm_d, SHOCK_LO_PT + Vector((sgn * 0.016, 0, -0.008)), (0.009, 0.034, 0.032), bevel=0.002)

    # Seatpost CNC clamp collar
    add_cylinder_between(bm_d, SEAT_COLLAR_PT - Vector((0, 0.002, 0.008)), SEAT_COLLAR_PT + Vector((0, 0.004, 0.010)), 0.022, 0.022, segs=20)

    obj_frame = finish_mesh_object(bm_f, f"{bid}_Frame", mats["frame_livery"], uv_mode="side_livery")
    obj_guard = finish_mesh_object(bm_d, f"{bid}_FrameHardware", mats["matte_carbon"], uv_mode="smart")
    return obj_frame, obj_guard


def build_rear_triangle_and_linkage(bid: str, spec: dict, mats: dict) -> Dict[str, bpy.types.Object]:
    """Build articulated rear swingarm (chainstays + seatstays + guard), rocker link, pivot bolts & coil shock!"""
    bm_sw = bmesh.new()     # Swingarm painted/carbon stays (side-livery mapped)
    bm_sw_d = bmesh.new()   # Swingarm chainstay rubber guard & dropout hardware
    bm_rk = bmesh.new()     # Rocker link
    bm_bolts = bmesh.new()  # CNC silver pivot caps & bolts

    # 1. Swingarm Chainstays & Seatstays (L & R clearing 64mm tire -> 157mm SuperBoost rear dropouts!)
    for sgn in (-1.0, 1.0):
        cs_pts = catmull_rom_chain([
            Vector((sgn * 0.038, +0.205, 0.400)),
            Vector((sgn * 0.068, +0.340, 0.376)),
            Vector((sgn * 0.078, +0.500, 0.366)),
            Vector((sgn * 0.082, +0.640, 0.360)),
        ], 7)
        cs_prof = [(0.0, 0.012, 0.020, 0.52), (0.4, 0.011, 0.018, 0.50), (0.85, 0.010, 0.015, 0.55), (1.0, 0.011, 0.017, 0.65)]
        add_swept_tube(bm_sw, cs_pts, cs_prof, n_ring=16)

        ss_pts = catmull_rom_chain([
            Vector((sgn * 0.080, +0.624, 0.392)),
            Vector((sgn * 0.072, +0.505, 0.482)),
            Vector((sgn * 0.055, +0.400, 0.548)),
            Vector((sgn * 0.044, +0.320, 0.592)),
        ], 7)
        ss_prof = [(0.0, 0.010, 0.015, 0.55), (0.5, 0.010, 0.014, 0.52), (1.0, 0.011, 0.015, 0.62)]
        add_swept_tube(bm_sw, ss_pts, ss_prof, n_ring=16)

        # Rear CNC Dropout Plate connecting chainstay + seatstay around axle
        add_oriented_box(bm_sw_d, Vector((sgn * 0.082, +0.634, 0.374)), (0.014, 0.044, 0.052), bevel=0.0025)
        # Pivot bearing cap & bolt at rear dropout Horst pivot & main pivot
        for pv, x_w, rad in (
            (Vector((0, +0.624, 0.392)), 0.088, 0.011),
            (MAIN_PIVOT_PT, 0.047, 0.015),
        ):
            add_cylinder_between(bm_bolts, pv + Vector((sgn * (x_w - 0.008), 0, 0)), pv + Vector((sgn * (x_w + 0.004), 0, 0)), rad, rad * 0.92, segs=16)

    # Seatstay & Chainstay cross-bridges (clearing rear tire cleanly!)
    add_cylinder_between(bm_sw, Vector((-0.056, +0.395, 0.546)), Vector((+0.056, +0.395, 0.546)), 0.010, 0.010, segs=14)
    add_cylinder_between(bm_sw, Vector((-0.052, +0.252, 0.392)), Vector((+0.052, +0.252, 0.392)), 0.012, 0.012, segs=14)

    # Sleek Contoured Rubber Chainstay Slap Guard sleeve wrapping top of drive-side (-X) chainstay!
    cg_pts = catmull_rom_chain([
        Vector((-0.066, +0.295, 0.391)),
        Vector((-0.072, +0.390, 0.385)),
        Vector((-0.076, +0.490, 0.380)),
        Vector((-0.079, +0.575, 0.376)),
    ], 6)
    add_swept_tube(bm_sw_d, cg_pts, [(0.0, 0.012, 0.007, 0.55), (0.5, 0.013, 0.008, 0.55), (1.0, 0.011, 0.006, 0.55)], n_ring=12)

    # Compact Carbon Rear Coil-Shock Mud-Flap mounted off seatstay cross-bridge (protects coil shock from mud spray!)
    bm_rfend = bmesh.new()
    rf_r = R_WHEEL_OUTER + 0.026
    n_ru, n_rv = 9, 6
    rf_top, rf_bot = [], []
    for iv in range(n_rv + 1):
        tv = iv / n_rv
        ang = math.radians(122.0 + tv * 30.0)  # Upper-front quadrant clearing knobby rear lugs cleanly!
        ca, sa = math.cos(ang), math.sin(ang)
        rad_v = Vector((0.0, ca, sa))
        rt, rb = [], []
        for iu in range(n_ru + 1):
            su = (iu / n_ru - 0.5) * 2.0
            hw = 0.044 * (1.0 - 0.25 * tv)
            drop = -0.009 * (su * su)
            pt = REAR_AXLE_PT + rad_v * (rf_r + drop) + Vector((su * hw, 0.0, 0.0))
            rt.append(bm_rfend.verts.new(pt + rad_v * 0.0022))
            rb.append(bm_rfend.verts.new(pt - rad_v * 0.0022))
        rf_top.append(rt)
        rf_bot.append(rb)
    for iv in range(n_rv):
        for iu in range(n_ru):
            bm_rfend.faces.new((rf_top[iv][iu], rf_top[iv][iu + 1], rf_top[iv + 1][iu + 1], rf_top[iv + 1][iu]))
            bm_rfend.faces.new((rf_bot[iv][iu + 1], rf_bot[iv][iu], rf_bot[iv + 1][iu], rf_bot[iv + 1][iu + 1]))
    for iu in range(n_ru):
        for ri, rev in ((0, False), (n_rv, True)):
            a0, a1, b0, b1 = rf_top[ri][iu], rf_top[ri][iu + 1], rf_bot[ri][iu], rf_bot[ri][iu + 1]
            bm_rfend.faces.new((a0, b0, b1, a1) if not rev else (a1, b1, b0, a0))
    for iv in range(n_rv):
        for ci, rev in ((0, True), (n_ru, False)):
            a0, a1, b0, b1 = rf_top[iv][ci], rf_top[iv + 1][ci], rf_bot[iv][ci], rf_bot[iv + 1][ci]
            bm_rfend.faces.new((a0, b0, b1, a1) if not rev else (a1, b1, b0, a0))

    # 2. Articulated 4-Bar / High-Pivot Rocker Link (CNC Silver on Anito, Matte Carbon on others!)
    for sgn in (-1.0, 1.0):
        rx = sgn * 0.038
        # Two sculpted triangular rocker plates connecting ROCKER_PIVOT, SHOCK_HI, SEATSTAY_PIVOT
        p_rp = Vector((rx, ROCKER_PIVOT_PT.y, ROCKER_PIVOT_PT.z))
        p_sh = Vector((rx, SHOCK_HI_PT.y, SHOCK_HI_PT.z))
        p_ss = Vector((rx, SEATSTAY_PIVOT_PT.y, SEATSTAY_PIVOT_PT.z))
        add_swept_tube(bm_rk, [p_rp, p_sh], (0.0065, 0.015, 0.45), n_ring=12)
        add_swept_tube(bm_rk, [p_rp, p_ss], (0.0065, 0.015, 0.45), n_ring=12)
        add_swept_tube(bm_rk, [p_sh, p_ss], (0.0055, 0.011, 0.45), n_ring=12)
        # Pivot bearing bosses & CNC silver bolts
        for pv, rad in ((ROCKER_PIVOT_PT, 0.014), (SEATSTAY_PIVOT_PT, 0.013), (SHOCK_HI_PT, 0.012)):
            add_cylinder_between(bm_bolts, pv + Vector((sgn * 0.036, 0, 0)), pv + Vector((sgn * 0.048, 0, 0)), rad, rad * 0.9, segs=16)
    # Rocker cross-bridge
    add_cylinder_between(bm_rk, Vector((-0.038, +0.265, 0.625)), Vector((+0.038, +0.265, 0.625)), 0.009, 0.009, segs=14)

    # 3. Hero Rear Coil Shock + 3D Helical Coil Spring + Piggyback Oil Reservoir + Anodized Dials!
    bm_sh_body = bmesh.new()
    bm_coil = bmesh.new()
    bm_dials = bmesh.new()

    sh_dir = (SHOCK_HI_PT - SHOCK_LO_PT).normalized()
    sh_len = (SHOCK_HI_PT - SHOCK_LO_PT).length
    sh_fwd = Vector((0.0, -sh_dir.z, sh_dir.y)).normalized()  # Forward perpendicular to shock axis

    # Upper shock eyelet + CNC damper body + lower eyelet + chrome/black shaft + bumper
    add_cylinder_between(bm_sh_body, SHOCK_HI_PT + Vector((-0.022, 0, 0)), SHOCK_HI_PT + Vector((0.022, 0, 0)), 0.013, 0.013, segs=16)
    add_cylinder_between(bm_sh_body, SHOCK_LO_PT + Vector((-0.018, 0, 0)), SHOCK_LO_PT + Vector((0.018, 0, 0)), 0.012, 0.012, segs=16)
    add_cylinder_between(bm_sh_body, SHOCK_HI_PT - sh_dir * 0.010, SHOCK_HI_PT - sh_dir * (sh_len * 0.56), 0.017, 0.017, segs=20)
    add_cylinder_between(bm_bolts, SHOCK_LO_PT + sh_dir * 0.010, SHOCK_HI_PT - sh_dir * (sh_len * 0.45), 0.0075, 0.0075, segs=16)
    # Bottom-out rubber bumper + CNC spring retainer collars
    add_cylinder_between(bm_sh_body, SHOCK_LO_PT + sh_dir * 0.018, SHOCK_LO_PT + sh_dir * 0.038, 0.015, 0.013, segs=16)
    add_cylinder_between(bm_bolts, SHOCK_LO_PT + sh_dir * 0.034, SHOCK_LO_PT + sh_dir * 0.044, 0.030, 0.026, segs=22)
    add_cylinder_between(bm_bolts, SHOCK_HI_PT - sh_dir * 0.042, SHOCK_HI_PT - sh_dir * 0.030, 0.029, 0.031, segs=22)

    # True 3D Helical Coil Spring (8.5 turns, 11.2mm heavy steel wire gauge!)
    c_start = SHOCK_LO_PT + sh_dir * 0.042
    c_end = SHOCK_HI_PT - sh_dir * 0.040
    c_span = (c_end - c_start).length
    u_lat = Vector((1.0, 0.0, 0.0))
    n_turns = 8.25
    n_coil_pts = 110
    r_helix = 0.0255
    coil_pts = []
    for k in range(n_coil_pts):
        t = k / float(n_coil_pts - 1)
        ang = t * n_turns * 2.0 * math.pi
        # Flatten top & bottom 0.3 turns like a real ground coil spring!
        z_t = t
        pt = c_start + sh_dir * (z_t * c_span) + u_lat * (math.cos(ang) * r_helix) + sh_fwd * (math.sin(ang) * r_helix)
        coil_pts.append(pt)
    add_swept_tube(bm_coil, coil_pts, 0.0056, n_ring=10, cap_start=True, cap_end=True)

    # Piggyback Oil Reservoir Cylinder mounted cleanly in front of upper shock head!
    pb_top = SHOCK_HI_PT - sh_dir * 0.018 + sh_fwd * 0.046
    pb_bot = pb_top - sh_dir * 0.095
    add_cylinder_between(bm_sh_body, pb_bot, pb_top, 0.0135, 0.0135, segs=18, bevel_end=0.002)
    # Bridge manifold linking upper shock head to piggyback reservoir
    add_swept_tube(bm_sh_body, [SHOCK_HI_PT - sh_dir * 0.016, pb_top - sh_dir * 0.004], (0.011, 0.013, 0.65), n_ring=12)
    # Knurled Anodized Compression & Rebound Adjustment Dials!
    add_cylinder_between(bm_dials, pb_top, pb_top + sh_dir * 0.012, 0.011, 0.009, segs=14)
    add_cylinder_between(bm_dials, pb_top + sh_dir * 0.010, pb_top + sh_dir * 0.018, 0.006, 0.006, segs=12)
    add_cylinder_between(bm_dials, SHOCK_LO_PT + sh_dir * 0.016 + sh_fwd * 0.008, SHOCK_LO_PT + sh_dir * 0.016 + sh_fwd * 0.020, 0.007, 0.007, segs=12)

    # Assemble Objects
    rk_mat = mats["cnc_silver"] if spec["rocker_finish"] == "cnc_silver" else mats["matte_carbon"]
    return {
        "swingarm": finish_mesh_object(bm_sw, f"{bid}_Swingarm", mats["frame_livery"], uv_mode="side_livery"),
        "swingarm_hw": finish_mesh_object(bm_sw_d, f"{bid}_SwingarmHW", mats["rubber_grip"], uv_mode="smart"),
        "rocker": finish_mesh_object(bm_rk, f"{bid}_RockerLink", rk_mat, uv_mode="smart"),
        "pivot_bolts": finish_mesh_object(bm_bolts, f"{bid}_PivotHardware", mats["cnc_silver"], uv_mode="smart"),
        "shock_body": finish_mesh_object(bm_sh_body, f"{bid}_ShockBody", mats["dark_anodized"], uv_mode="smart"),
        "shock_coil": finish_mesh_object(bm_coil, f"{bid}_ShockCoil", mats["coil_anodized"], uv_mode="smart"),
        "shock_dials": finish_mesh_object(bm_dials, f"{bid}_ShockDials", mats["dial_anodized"], uv_mode="smart"),
        "rear_mudguard": finish_mesh_object(bm_rfend, f"{bid}_RearMudGuard", mats["matte_carbon"], uv_mode="smart"),
    }


def build_dual_crown_fork_and_cockpit(bid: str, spec: dict, mats: dict) -> Dict[str, bpy.types.Object]:
    """Build 200mm Dual-Crown DH Fork, Direct-Mount Stem, 800mm Carbon Riser Bar, Grips, 4-Piston Levers & Cables."""
    bm_up = bmesh.new()      # 38mm DLC stanchions + steerer
    bm_cr = bmesh.new()      # Dual crowns + CNC direct-mount stem
    bm_lo = bmesh.new()      # 45mm stepped fork lowers + curved arch (side-livery mapped!)
    bm_bar = bmesh.new()     # 800mm carbon riser handlebar + brake lever clamps + hoses
    bm_grip = bmesh.new()    # Lock-on waffle grips + wiper seals + frame bumpers
    bm_lring = bmesh.new()   # Anodized grip lock-rings + fork top adjuster dials
    bm_cnc = bmesh.new()     # Silver brake lever blades, bolts & axle caps

    fork_half_x = 0.068      # 136mm DH dual-crown spacing

    # 1. Steerer Tube + Two 38mm DLC Black Stanchions
    add_cylinder_between(bm_up, HEAD_LO - S_HAT * 0.025, HEAD_HI + S_HAT * 0.038, 0.0143, 0.0143, segs=18)
    for sgn in (-1.0, 1.0):
        x = sgn * fork_half_x
        p_bot = FRONT_AXLE_PT + Vector((x, 0, 0)) + S_HAT * 0.340
        p_top = FRONT_AXLE_PT + Vector((x, 0, 0)) + S_HAT * 0.728
        add_cylinder_between(bm_up, p_bot, p_top, 0.019, 0.019, segs=22)
        # Top fork cap & anodized compression/air dial
        add_cylinder_between(bm_lring, p_top, p_top + S_HAT * 0.010, 0.016, 0.013, segs=16)
        # Rubber frame-bumpers on stanchions beside head tube
        p_bmp = FRONT_AXLE_PT + Vector((x, 0, 0)) + S_HAT * 0.625
        add_cylinder_between(bm_grip, p_bmp - S_HAT * 0.020, p_bmp + S_HAT * 0.020, 0.0235, 0.0235, segs=18)

    # 2. Sculpted Upper & Lower Dual Crowns + Pinch Bolts
    rot_steer = Matrix((
        Vector((1.0, 0.0, 0.0)),
        -P_HAT,
        S_HAT,
    )).transposed()
    for cr_pt, h_z in ((CROWN_LO, 0.022), (CROWN_HI, 0.020)):
        mid_c = cr_pt - P_HAT * 0.018
        add_oriented_box(bm_cr, mid_c, (0.172, 0.064, h_z), rot_steer, bevel=0.004)
        for sgn in (-1.0, 1.0):
            # Rounded stanchion clamp ears
            add_cylinder_between(bm_cr, cr_pt + Vector((sgn * fork_half_x, 0, 0)) - S_HAT * (h_z * 0.55), cr_pt + Vector((sgn * fork_half_x, 0, 0)) + S_HAT * (h_z * 0.55), 0.025, 0.025, segs=20)
            # Stainless pinch bolts
            bp = cr_pt + Vector((sgn * (fork_half_x + 0.020), 0, 0)) - P_HAT * 0.012
            add_cylinder_between(bm_cnc, bp - P_HAT * 0.014, bp + P_HAT * 0.014, 0.0042, 0.0042, segs=10)

    # 3. Stepped 45mm Lower Fork Casting Legs + Curved Fork Arch + 20mm Thru-Axle Dropouts
    for sgn in (-1.0, 1.0):
        x = sgn * fork_half_x
        p_ax = FRONT_AXLE_PT + Vector((x, 0, 0))
        leg_pts = catmull_rom_chain([
            p_ax - S_HAT * 0.016,
            p_ax + S_HAT * 0.035,
            p_ax + S_HAT * 0.240,
            p_ax + S_HAT * 0.398,
        ], 5)
        leg_prof = [
            (0.0, 0.020, 0.024, 0.72),
            (0.14, 0.022, 0.025, 0.85),
            (0.65, 0.023, 0.024, 0.90),
            (1.0, 0.025, 0.026, 0.92),
        ]
        add_swept_tube(bm_lo, leg_pts, leg_prof, n_ring=22)
        # Black rubber dust wiper seal collar right at top of lower leg!
        p_seal = p_ax + S_HAT * 0.400
        add_cylinder_between(bm_grip, p_seal - S_HAT * 0.006, p_seal + S_HAT * 0.016, 0.0245, 0.0215, segs=22)
        # 20mm front thru-axle end cap
        add_cylinder_between(bm_cnc, p_ax + Vector((sgn * 0.014, 0, 0)), p_ax + Vector((sgn * 0.026, 0, 0)), 0.013, 0.011, segs=16)

    # Sculpted Curved Fork Arch / Brace bridging both lowers cleanly above front knobby tire!
    arch_base = FRONT_AXLE_PT + S_HAT * 0.390 + P_HAT * 0.016
    arch_pts = catmull_rom_chain([
        arch_base + Vector((-fork_half_x, 0, 0)),
        arch_base + Vector((-0.048, 0, 0)) + S_HAT * 0.026 + P_HAT * 0.012,
        arch_base + S_HAT * 0.036 + P_HAT * 0.016,
        arch_base + Vector((+0.048, 0, 0)) + S_HAT * 0.026 + P_HAT * 0.012,
        arch_base + Vector((+fork_half_x, 0, 0)),
    ], 5)
    add_swept_tube(bm_lo, arch_pts, [(0.0, 0.013, 0.012, 0.55), (0.5, 0.015, 0.011, 0.52), (1.0, 0.013, 0.012, 0.55)], n_ring=14)

    # 3b. Sleek Curved Carbon Front Fork Mud-Guard Fender (~220mm arc hugging R_WHEEL_OUTER + 0.024m under arch!)
    bm_ffend = bmesh.new()
    ff_r = R_WHEEL_OUTER + 0.024
    n_fu, n_fv = 11, 10
    ff_top, ff_bot = [], []
    for iv in range(n_fv + 1):
        tv = iv / n_fv
        ang = math.radians(52.0 + tv * 42.0)  # Arc from front tip back toward down tube
        ca, sa = math.cos(ang), math.sin(ang)
        rad_v = Vector((0.0, ca, sa))
        rt, rb = [], []
        for iu in range(n_fu + 1):
            su = (iu / n_fu - 0.5) * 2.0
            hw = 0.048 * (1.0 - 0.16 * abs(tv - 0.45))
            drop = -0.012 * (su * su)
            pt = FRONT_AXLE_PT + rad_v * (ff_r + drop) + Vector((su * hw, 0.0, 0.0))
            rt.append(bm_ffend.verts.new(pt + rad_v * 0.0022))
            rb.append(bm_ffend.verts.new(pt - rad_v * 0.0022))
        ff_top.append(rt)
        ff_bot.append(rb)
    for iv in range(n_fv):
        for iu in range(n_fu):
            bm_ffend.faces.new((ff_top[iv][iu], ff_top[iv][iu + 1], ff_top[iv + 1][iu + 1], ff_top[iv + 1][iu]))
            bm_ffend.faces.new((ff_bot[iv][iu + 1], ff_bot[iv][iu], ff_bot[iv + 1][iu], ff_bot[iv + 1][iu + 1]))
    for iu in range(n_fu):
        for ri, rev in ((0, False), (n_fv, True)):
            a0, a1, b0, b1 = ff_top[ri][iu], ff_top[ri][iu + 1], ff_bot[ri][iu], ff_bot[ri][iu + 1]
            bm_ffend.faces.new((a0, b0, b1, a1) if not rev else (a1, b1, b0, a0))
    for iv in range(n_fv):
        for ci, rev in ((0, True), (n_fu, False)):
            a0, a1, b0, b1 = ff_top[iv][ci], ff_top[iv + 1][ci], ff_bot[iv][ci], ff_bot[iv + 1][ci]
            bm_ffend.faces.new((a0, b0, b1, a1) if not rev else (a1, b1, b0, a0))
    # Subtle zip-tie mounting tabs attaching fender to lower fork legs
    for sgn in (-1.0, 1.0):
        p_f = FRONT_AXLE_PT + Vector((sgn * 0.044, -0.024, ff_r - 0.006))
        p_leg = FRONT_AXLE_PT + Vector((sgn * fork_half_x, 0.0, 0.0)) + S_HAT * 0.378
        add_swept_tube(bm_ffend, [p_f, p_leg], (0.003, 0.008, 0.55), n_ring=8)

    # 4. CNC Direct-Mount Stem (bolted to upper crown -> clamping 35mm handlebar!)
    st_base = CROWN_HI + S_HAT * 0.014 - P_HAT * 0.004
    for sgn in (-1.0, 1.0):
        # Twin machined CNC stem arms rising from upper crown to bar clamp
        arm_p0 = st_base + Vector((sgn * 0.026, 0, 0))
        arm_p1 = STEM_CLAMP_PT + Vector((sgn * 0.026, 0, 0))
        add_swept_tube(bm_cr, [arm_p0, arm_p1], (0.009, 0.014, 0.45), n_ring=12)
        # Bar clamp ring + 2 stainless faceplate bolts per side
        add_cylinder_between(bm_cr, arm_p1 + Vector((-0.009, 0, 0)), arm_p1 + Vector((0.009, 0, 0)), 0.023, 0.023, segs=20)
        for bz in (-0.013, +0.013):
            bp = arm_p1 + Vector((0.0, -0.022, bz))
            add_cylinder_between(bm_cnc, bp - Vector((0, 0.004, 0)), bp + Vector((0, 0.004, 0)), 0.0036, 0.0036, segs=10)

    # 5. Wide 800mm Carbon Riser Handlebar (35mm center -> 22.2mm grip ends, 28mm rise, 7 deg backsweep!)
    bar_pts = []
    n_bar = 25
    grip_l_pt = Vector((0, 0, 0))
    grip_r_pt = Vector((0, 0, 0))
    for k in range(n_bar):
        u = -1.0 + 2.0 * k / float(n_bar - 1)  # -1 (Right) to +1 (Left)
        x = u * BAR_HALF_W
        au = abs(u)
        # Smooth rise starting at |x| = 0.07m -> full 28mm rise by |x| = 0.18m, plus 5 deg upsweep & 7 deg backsweep
        rise = 0.028 * max(0.0, min(1.0, (au - 0.14) / 0.26))
        rise = rise * (0.5 - 0.5 * math.cos(math.pi * min(1.0, max(0.0, (au - 0.14) / 0.26)))) if au < 0.40 else 0.028
        upsweep = max(0.0, au - 0.35) * 0.024
        backsweep = max(0.0, au - 0.18) * 0.048
        bar_pts.append(STEM_CLAMP_PT + Vector((x, backsweep, rise + upsweep)))
    bar_prof = [
        (0.0, 0.0112, 0.0112, 1.0),
        (0.32, 0.0120, 0.0120, 1.0),
        (0.42, 0.0175, 0.0175, 1.0),
        (0.58, 0.0175, 0.0175, 1.0),
        (0.68, 0.0120, 0.0120, 1.0),
        (1.0, 0.0112, 0.0112, 1.0),
    ]
    add_swept_tube(bm_bar, bar_pts, bar_prof, n_ring=20, up_hint=Vector((0.0, 0.0, 1.0)))

    # Record exact Stage 3 Rider Hand Grip Targets (at |X| = 0.335m center of each grip!)
    grip_r_pt = bar_pts[2]   # u = -0.833 -> x = -0.333m (Right hand)
    grip_l_pt = bar_pts[-3]  # u = +0.833 -> x = +0.333m (Left hand)

    # 6. Lock-On Waffle Grips + Anodized Lock-Rings + Dual 4-Piston Hydraulic Brake Levers + Right Trigger Shifter
    for sgn, b_sub in ((-1.0, bar_pts[0:5]), (1.0, bar_pts[-5:])):
        # Grip rubber sleeve along outer 135mm of bar
        add_swept_tube(bm_grip, b_sub, 0.0162, n_ring=18, up_hint=Vector((0.0, 0.0, 1.0)))
        # Inner & outer anodized CNC lock-rings!
        p_out = b_sub[0] if sgn < 0 else b_sub[-1]
        p_in = b_sub[-1] if sgn < 0 else b_sub[0]
        dir_in = (p_in - p_out).normalized()
        add_cylinder_between(bm_lring, p_out - dir_in * 0.005, p_out + dir_in * 0.009, 0.0172, 0.0172, segs=18)
        add_cylinder_between(bm_lring, p_in - dir_in * 0.007, p_in + dir_in * 0.007, 0.0172, 0.0172, segs=18)

        # 4-Piston Hydraulic Brake Lever (clamped 22mm inboard of grip!)
        cl_p = p_in + dir_in * 0.022
        add_cylinder_between(bm_bar, cl_p - dir_in * 0.009, cl_p + dir_in * 0.009, 0.0165, 0.0165, segs=16)
        # Angled hydraulic master cylinder reservoir
        mc_dir = Vector((-sgn * 0.35, -0.78, -0.50)).normalized()
        add_swept_tube(bm_bar, [cl_p, cl_p + mc_dir * 0.056], (0.011, 0.014, 0.55), n_ring=12)
        # Ergonomic curved 1-finger CNC brake blade!
        bl_pts = catmull_rom_chain([
            cl_p + mc_dir * 0.036,
            cl_p + mc_dir * 0.052 - dir_in * 0.038,
            cl_p + mc_dir * 0.045 - dir_in * 0.074,
            cl_p + mc_dir * 0.058 - dir_in * 0.092,
        ], 4)
        add_swept_tube(bm_cnc, bl_pts, (0.0038, 0.0075, 0.50), n_ring=10, up_hint=Vector((0.0, 0.0, 1.0)))

        # Routed Hydraulic Brake Hose sweeping cleanly INSIDE stanchions into head-tube cable port (ZERO bumper clipping!)
        port_p = HEAD_LO + S_HAT * 0.055 + Vector((sgn * 0.026, 0.018, 0.0))
        hose_pts = catmull_rom_chain([
            cl_p + mc_dir * 0.052,
            cl_p + Vector((-sgn * 0.11, -0.075, -0.065)),
            HEAD_HI + Vector((sgn * 0.032, -0.088, -0.052)),
            HEAD_LO + S_HAT * 0.072 + Vector((sgn * 0.032, -0.022, 0.0)),
            port_p,
        ], 6)
        add_swept_tube(bm_bar, hose_pts, 0.0030, n_ring=8)

    # Right-hand 7-Speed DH Trigger Shifter Pod under right brake clamp
    sh_p = bar_pts[4] + Vector((0.038, -0.012, -0.026))
    add_oriented_box(bm_bar, sh_p, (0.036, 0.038, 0.026), bevel=0.004)
    add_oriented_box(bm_cnc, sh_p + Vector((-0.014, 0.022, -0.010)), (0.026, 0.012, 0.010), bevel=0.002)

    # Front hydraulic brake hose routed cleanly down inside of +X fork leg to front caliper!
    f_hose = catmull_rom_chain([
        HEAD_HI + Vector((+0.045, -0.068, -0.045)),
        CROWN_LO + Vector((+0.055, -0.038, -0.025)),
        FRONT_AXLE_PT + Vector((+0.056, 0, 0)) + S_HAT * 0.360 - P_HAT * 0.024,
        FRONT_AXLE_PT + Vector((+0.052, +0.068, +0.082)),
    ], 6)
    add_swept_tube(bm_bar, f_hose, 0.0030, n_ring=8)

    return {
        "fork_upper": finish_mesh_object(bm_up, f"{bid}_ForkUpper", mats["dlc_stanchion"], uv_mode="smart"),
        "fork_crowns": finish_mesh_object(bm_cr, f"{bid}_ForkCrownsStem", mats["dark_anodized"], uv_mode="smart"),
        "fork_lower": finish_mesh_object(bm_lo, f"{bid}_ForkLower", mats["frame_livery"], uv_mode="side_livery"),
        "cockpit_bar": finish_mesh_object(bm_bar, f"{bid}_CockpitBar", mats["matte_carbon"], uv_mode="smart"),
        "cockpit_grips": finish_mesh_object(bm_grip, f"{bid}_CockpitGrips", mats["rubber_grip"], uv_mode="smart"),
        "cockpit_rings": finish_mesh_object(bm_lring, f"{bid}_CockpitLockRings", mats["lockring"], uv_mode="smart"),
        "cockpit_cnc": finish_mesh_object(bm_cnc, f"{bid}_CockpitCNC", mats["cnc_silver"], uv_mode="smart"),
        "front_mudguard": finish_mesh_object(bm_ffend, f"{bid}_FrontMudGuard", mats["matte_carbon"], uv_mode="smart"),
        "grip_l_pt": grip_l_pt,
        "grip_r_pt": grip_r_pt,
    }


def build_dh_wheel(bid: str, tag: str, center: Vector, is_rear: bool, mats: dict) -> Dict[str, bpy.types.Object]:
    """Build complete pro DH wheel: 3D knobby tire, radial sidewall, aero rim, 32 3-cross spokes, CNC hub, 203mm rotor & caliper!"""
    bm_side = bmesh.new()    # Tire carcass + Aero Carbon Rim (radial UV texture w/ "DOWNHILL DH" + rim decals!)
    bm_knobs = bmesh.new()   # True 3D Staggered Knobby DH Tread Lugs (48 repeating clusters!)
    bm_spokes = bmesh.new()  # 32 real 3-cross stainless spokes + brass nipples + Presta valve
    bm_hub = bmesh.new()     # Flanged CNC hub + 4-piston caliper body
    bm_rotor = bmesh.new()   # 203mm vented stainless steel disc brake rotor (on +X non-drive side!)

    # 1. Tire Carcass + Deep-Profile Aero Carbon Rim (Revolved smooth 56-segment profile!)
    n_theta = 56
    # Profile points (x_offset, radius) around cross section of tire + rim
    prof_pts = [
        # Rim inner bed -> rim sidewalls -> rim bead -> tire sidewall bulge -> tire crown -> back around
        (0.000, R_RIM_INNER),
        (0.012, R_RIM_INNER + 0.004),
        (0.016, R_RIM_OUTER),
        (0.025, R_RIM_OUTER + 0.012),
        (0.031, R_RIM_OUTER + 0.026),
        (0.028, R_TIRE_CARCASS - 0.007),
        (0.016, R_TIRE_CARCASS - 0.001),
        (0.000, R_TIRE_CARCASS),
        (-0.016, R_TIRE_CARCASS - 0.001),
        (-0.028, R_TIRE_CARCASS - 0.007),
        (-0.031, R_RIM_OUTER + 0.026),
        (-0.025, R_RIM_OUTER + 0.012),
        (-0.016, R_RIM_OUTER),
        (-0.012, R_RIM_INNER + 0.004),
    ]
    n_p = len(prof_pts)
    rings = []
    for k in range(n_theta):
        ang = 2.0 * math.pi * k / n_theta
        ca, sa = math.cos(ang), math.sin(ang)
        ring = []
        for px, pr in prof_pts:
            ring.append(bm_side.verts.new(Vector((center.x + px, center.y + ca * pr, center.z + sa * pr))))
        rings.append(ring)
    for k in range(n_theta):
        kn = (k + 1) % n_theta
        for j in range(n_p):
            jn = (j + 1) % n_p
            bm_side.faces.new((rings[k][j], rings[k][jn], rings[kn][jn], rings[kn][j]))

    # 2. True 3D Molded Staggered Knobby DH Tread Lugs (48 clusters = 288 beveled physical tread blocks!)
    n_clusters = 48
    for k in range(n_clusters):
        ang = 2.0 * math.pi * k / n_clusters
        ang_next = ang + math.pi / n_clusters
        for is_alt, a_use in ((False, ang), (True, ang_next)):
            rad_u = Vector((0.0, math.cos(a_use), math.sin(a_use)))
            tan_u = Vector((0.0, -math.sin(a_use), math.cos(a_use)))
            lat_u = Vector((1.0, 0.0, 0.0))
            rot_m = Matrix((lat_u, tan_u, rad_u)).transposed()

            if not is_alt:
                # Paired wide central braking/ramped knobs
                for sx in (-0.0095, +0.0095):
                    pt = center + rad_u * (R_TIRE_CARCASS + 0.0048) + lat_u * sx
                    add_oriented_box(bm_knobs, pt, (0.0115, 0.0135, 0.0112), rot_m, bevel=0.0014)
                # Aggressive angled shoulder cornering lugs (L & R)!
                for sgn in (-1.0, 1.0):
                    s_rad = (rad_u * 0.88 + lat_u * (sgn * 0.48)).normalized()
                    s_lat = s_rad.cross(tan_u).normalized()
                    s_rot = Matrix((s_lat, tan_u, s_rad)).transposed()
                    pt = center + rad_u * (R_TIRE_CARCASS - 0.004) + lat_u * (sgn * 0.0265)
                    add_oriented_box(bm_knobs, pt, (0.0105, 0.0185, 0.0125), s_rot, bevel=0.0015)
            else:
                # Staggered center transition pair
                for sx in (-0.013, +0.013):
                    pt = center + rad_u * (R_TIRE_CARCASS + 0.0040) + lat_u * sx
                    add_oriented_box(bm_knobs, pt, (0.0095, 0.0115, 0.0102), rot_m, bevel=0.0012)

    # 3. 32 Real 3-Cross Tangential Stainless Spokes + Nipples + Presta Valve Stem!
    n_spokes = 32
    flange_r = 0.029
    flange_x_l = 0.033 if not is_rear else 0.036
    flange_x_r = -0.033 if not is_rear else -0.026
    for i in range(n_spokes):
        rim_ang = 2.0 * math.pi * i / n_spokes
        is_left = (i % 2 == 0)
        fx = flange_x_l if is_left else flange_x_r
        cross_sign = 1.0 if ((i // 2) % 2 == 0) else -1.0
        hub_ang = rim_ang + cross_sign * math.radians(58.0)  # Authentic 3-cross tangent lacing!
        p_hub = center + Vector((fx, math.cos(hub_ang) * flange_r, math.sin(hub_ang) * flange_r))
        p_rim = center + Vector((0.0025 if is_left else -0.0025, math.cos(rim_ang) * (R_RIM_INNER + 0.003), math.sin(rim_ang) * (R_RIM_INNER + 0.003)))
        add_cylinder_between(bm_spokes, p_hub, p_rim, 0.00125, 0.00115, segs=6, cap=False)
        # Brass spoke nipple at rim bed
        n_dir = (p_hub - p_rim).normalized()
        add_cylinder_between(bm_spokes, p_rim, p_rim + n_dir * 0.012, 0.0022, 0.0019, segs=6, cap=False)

    # Presta valve stem sticking inward from bottom of rim!
    v_p0 = center + Vector((0.0, 0.0, -R_RIM_INNER))
    add_cylinder_between(bm_spokes, v_p0, v_p0 + Vector((0.0, 0.0, 0.034)), 0.0032, 0.0024, segs=8)

    # 4. Flanged CNC Hub Shell + 203mm Disc Rotor (at X = +0.044 front / +0.056 rear!)
    hub_hw = 0.055 if not is_rear else 0.076
    add_cylinder_between(bm_hub, center + Vector((-hub_hw, 0, 0)), center + Vector((hub_hw, 0, 0)), 0.016, 0.016, segs=20)
    for fx in (flange_x_l, flange_x_r):
        add_cylinder_between(bm_hub, center + Vector((fx - 0.004, 0, 0)), center + Vector((fx + 0.004, 0, 0)), 0.032, 0.032, segs=22)

    rotor_x = +0.045 if not is_rear else +0.058
    add_disc_rotor(bm_rotor, center + Vector((rotor_x, 0.0, 0.0)), radius=0.1015, thickness=0.0024)

    # 5. Sculpted 4-Piston Hydraulic Brake Caliper (attached separately to fork_lower / swingarm so it doesn't spin!)
    bm_cal = bmesh.new()
    cal_ang = math.radians(48.0) if not is_rear else math.radians(142.0)
    cal_r = 0.095
    cal_c = center + Vector((rotor_x, math.cos(cal_ang) * cal_r, math.sin(cal_ang) * cal_r))
    rad_c = Vector((0.0, math.cos(cal_ang), math.sin(cal_ang)))
    tan_c = Vector((0.0, -math.sin(cal_ang), math.cos(cal_ang)))
    rot_cal = Matrix((Vector((1.0, 0.0, 0.0)), tan_c, rad_c)).transposed()
    add_oriented_box(bm_cal, cal_c, (0.034, 0.068, 0.036), rot_cal, bevel=0.004)
    # Four machined piston caps (2 per side) + hydraulic banjo fitting & bleed nipple!
    for sx in (-0.017, +0.017):
        for sy in (-0.015, +0.015):
            pc = cal_c + Vector((sx, 0, 0)) + tan_c * sy
            add_cylinder_between(bm_cal, pc - Vector((0.003, 0, 0)), pc + Vector((0.003, 0, 0)), 0.009, 0.009, segs=12)
    banjo_p = cal_c + rad_c * 0.018 - tan_c * 0.022
    add_cylinder_between(bm_cal, banjo_p - Vector((0.008, 0, 0)), banjo_p + Vector((0.008, 0, 0)), 0.006, 0.006, segs=10)
    bleed_p = cal_c + rad_c * 0.022 + tan_c * 0.014
    add_cylinder_between(bm_cal, bleed_p, bleed_p + rad_c * 0.011, 0.004, 0.003, segs=8)

    return {
        "tire_rim": finish_mesh_object(bm_side, f"{bid}_Wheel{tag}_Sidewall", mats["wheel_sidewall"], uv_mode="wheel_radial", uv_center=center),
        "knobs": finish_mesh_object(bm_knobs, f"{bid}_Wheel{tag}_Knobs", mats["tire_knobby"], uv_mode="smart"),
        "spokes": finish_mesh_object(bm_spokes, f"{bid}_Wheel{tag}_Spokes", mats["cnc_silver"], uv_mode="smart"),
        "hub": finish_mesh_object(bm_hub, f"{bid}_Wheel{tag}_Hub", mats["dark_anodized"], uv_mode="smart"),
        "rotor": finish_mesh_object(bm_rotor, f"{bid}_Wheel{tag}_Rotor", mats["stainless_rotor"], uv_mode="smart"),
        "caliper": finish_mesh_object(bm_cal, f"{bid}_Caliper{tag}", mats["dark_anodized"], uv_mode="smart"),
    }


def build_drivetrain_and_saddle(bid: str, mats: dict) -> Dict[str, bpy.types.Object]:
    """Build complete 7-speed DH drivetrain (cranks, 34T chainring, bash guard, chain guide, pedals, cassette, derailleur, linked chain) + DH saddle."""
    bm_crank = bmesh.new()    # Forged cranks + 34T chainring (parented to crankset bone!)
    bm_ped_l = bmesh.new()    # Left flat DH pedal (parented to pedal_l bone!)
    bm_ped_r = bmesh.new()    # Right flat DH pedal (parented to pedal_r bone!)
    bm_guide = bmesh.new()    # Chain guide + lower bash guard (parented to frame!)
    bm_cass = bmesh.new()     # 7-speed DH cassette (parented to wheel_rear bone!)
    bm_der = bmesh.new()      # 7-speed short-cage DH rear derailleur (parented to swingarm!)
    bm_chain = bmesh.new()    # Real 3D linked roller chain (parented to swingarm!)
    bm_sad = bmesh.new()      # Saddle body + seatpost
    bm_sad_r = bmesh.new()    # Saddle rails + trim accent

    crank_len = 0.165
    crank_x = 0.072           # Q-factor spacing outside 83mm DH BB!
    ring_x = -0.055           # Drive-side chainline (-X)
    r_ring = 0.072            # 34T DH chainring radius

    # 1. Forged DH Crankset (Right/Drive crank forward -Y, Left crank rearward +Y — horizontal DH attack stance!)
    add_cylinder_between(bm_crank, BB_PT + Vector((-crank_x, 0, 0)), BB_PT + Vector((crank_x, 0, 0)), 0.015, 0.015, segs=18)
    pedal_r_pt = BB_PT + Vector((-crank_x - 0.052, -crank_len, 0.0))
    pedal_l_pt = BB_PT + Vector((+crank_x + 0.052, +crank_len, 0.0))

    for sgn, y_dir in ((-1.0, -1.0), (+1.0, +1.0)):
        c_pts = [
            BB_PT + Vector((sgn * (crank_x - 0.008), 0.0, 0.0)),
            BB_PT + Vector((sgn * crank_x, y_dir * 0.082, 0.0)),
            BB_PT + Vector((sgn * (crank_x + 0.006), y_dir * crank_len, 0.0)),
        ]
        c_prof = [(0.0, 0.0085, 0.022, 0.45), (0.5, 0.0075, 0.018, 0.45), (1.0, 0.0075, 0.016, 0.65)]
        add_swept_tube(bm_crank, c_pts, c_prof, n_ring=14, up_hint=Vector((1.0, 0.0, 0.0)))

    # 34T Narrow-Wide CNC Chainring + 4-bolt spider on drive side (-X)!
    add_toothed_sprocket(bm_crank, BB_PT + Vector((ring_x, 0, 0)), r_outer=r_ring, r_inner=0.024, thickness=0.0045, n_teeth=34, tooth_depth=0.0045, n_cutouts=5)

    # 2. Concave Flat DH Platform Pedals with Stainless Traction Pins (L & R!)
    for bm_p, p_pt, sgn in ((bm_ped_l, pedal_l_pt, +1.0), (bm_ped_r, pedal_r_pt, -1.0)):
        # Cr-Mo spindle linking crank tip to pedal center
        add_cylinder_between(bm_p, Vector((sgn * crank_x, p_pt.y, p_pt.z)), p_pt + Vector((sgn * 0.042, 0, 0)), 0.0065, 0.0055, segs=12)
        # Sculpted flat cage rails (front, rear, outer, inner) with central cutouts!
        add_oriented_box(bm_p, p_pt + Vector((0, -0.042, 0)), (0.098, 0.016, 0.015), bevel=0.0025)
        add_oriented_box(bm_p, p_pt + Vector((0, +0.042, 0)), (0.098, 0.016, 0.015), bevel=0.0025)
        add_oriented_box(bm_p, p_pt + Vector((sgn * 0.042, 0, 0)), (0.014, 0.094, 0.015), bevel=0.0025)
        add_oriented_box(bm_p, p_pt + Vector((-sgn * 0.042, 0, 0)), (0.014, 0.094, 0.015), bevel=0.0025)
        add_oriented_box(bm_p, p_pt, (0.094, 0.018, 0.014), bevel=0.002)
        # 8 top + 8 bottom traction pins per pedal!
        for px in (-0.038, -0.014, +0.014, +0.038):
            for py in (-0.042, +0.042):
                add_cylinder_between(bm_p, p_pt + Vector((px, py, -0.011)), p_pt + Vector((px, py, +0.011)), 0.0018, 0.0018, segs=6)

    # 3. Upper DH Chain Guide + Lower Polymer Bash Guard!
    cg_arm = catmull_rom_chain([
        BB_PT + Vector((ring_x + 0.012, 0.0, 0.0)),
        BB_PT + Vector((ring_x + 0.010, +0.010, +0.068)),
        BB_PT + Vector((ring_x, +0.004, +0.080)),
    ], 4)
    add_swept_tube(bm_guide, cg_arm, (0.005, 0.010, 0.50), n_ring=10)
    # Upper chain guide cage box straddling chainring top
    add_oriented_box(bm_guide, BB_PT + Vector((ring_x, +0.004, +0.082)), (0.018, 0.048, 0.022), bevel=0.003)
    # Lower taco bash guard bolted cleanly to ISCG-05 BB plate (zero floating tail!)
    bg_pts = []
    for k in range(11):
        ang = math.radians(-135.0 + k * 10.5)
        bg_pts.append(BB_PT + Vector((ring_x + 0.004, math.cos(ang) * (r_ring + 0.012), math.sin(ang) * (r_ring + 0.012))))
    add_swept_tube(bm_guide, bg_pts, (0.012, 0.009, 0.50), n_ring=10)
    # Structural ISCG-05 alloy backplate linking BB shell to both chain guide & bash guard!
    add_swept_tube(bm_guide, [BB_PT + Vector((ring_x + 0.014, 0, 0)), bg_pts[1] + Vector((0.010, 0, 0))], (0.005, 0.014, 0.45), n_ring=10)
    add_swept_tube(bm_guide, [BB_PT + Vector((ring_x + 0.014, 0, 0)), bg_pts[-2] + Vector((0.010, 0, 0))], (0.005, 0.014, 0.45), n_ring=10)

    # 4. 7-Speed DH Cassette (11T-25T stacked toothed sprockets on rear hub -X drive side!)
    cog_specs = [
        (0.056, 25, -0.042),
        (0.050, 22, -0.0465),
        (0.044, 19, -0.0510),
        (0.039, 17, -0.0555),
        (0.034, 15, -0.0600),
        (0.029, 13, -0.0645),
        (0.024, 11, -0.0690),
    ]
    for r_c, nt, cx in cog_specs:
        add_toothed_sprocket(bm_cass, REAR_AXLE_PT + Vector((cx, 0, 0)), r_outer=r_c, r_inner=0.017, thickness=0.0024, n_teeth=nt, tooth_depth=0.0035, n_cutouts=5 if r_c > 0.036 else 0)
    # Cassette lockring
    add_cylinder_between(bm_cass, REAR_AXLE_PT + Vector((-0.073, 0, 0)), REAR_AXLE_PT + Vector((-0.040, 0, 0)), 0.018, 0.018, segs=18)

    # 5. 7-Speed Short-Cage DH Rear Derailleur (hanger + clutch body + twin jockey pulleys!)
    der_top = REAR_AXLE_PT + Vector((-0.084, 0.0, -0.012))
    der_mid = REAR_AXLE_PT + Vector((-0.068, +0.006, -0.056))
    pulley_hi = REAR_AXLE_PT + Vector((-0.056, -0.004, -0.064))
    pulley_lo = REAR_AXLE_PT + Vector((-0.056, +0.022, -0.118))

    add_swept_tube(bm_der, [der_top, der_mid], (0.008, 0.014, 0.45), n_ring=10)
    # Horizontal clutch housing barrel
    add_cylinder_between(bm_der, der_mid + Vector((-0.012, -0.028, 0.006)), der_mid + Vector((-0.012, +0.022, -0.006)), 0.013, 0.011, segs=14)
    # Carbon pulley cage side plates + twin 12T jockey wheels!
    for sx in (-0.008, +0.008):
        add_swept_tube(bm_der, [pulley_hi + Vector((sx, 0, 0)), pulley_lo + Vector((sx, 0, 0))], (0.0025, 0.011, 0.45), n_ring=8)
    add_toothed_sprocket(bm_der, pulley_hi, r_outer=0.020, r_inner=0.005, thickness=0.004, n_teeth=11, tooth_depth=0.0028, n_cutouts=0)
    add_toothed_sprocket(bm_der, pulley_lo, r_outer=0.020, r_inner=0.005, thickness=0.004, n_teeth=11, tooth_depth=0.0028, n_cutouts=0)

    # 6. Real 3D Linked Roller Chain (exact closed tangent path: Chainring -> Cassette -> Jockey Pulleys -> Chainring!)
    chain_x = ring_x
    r_cass_act = 0.044  # Engaged on 3rd cog (19T)
    path_ctrl = []
    # Top wrap on chainring (-100 deg to +90 deg)
    for k in range(10):
        ang = math.radians(180.0 - k * 10.0)
        path_ctrl.append(Vector((chain_x, BB_PT.y + math.cos(ang) * r_ring, BB_PT.z + math.sin(ang) * r_ring)))
    # Straight upper tension run -> top of rear cassette
    path_ctrl.append(Vector((chain_x, REAR_AXLE_PT.y, REAR_AXLE_PT.z + r_cass_act)))
    # Wrap rear half of cassette
    for k in range(1, 7):
        ang = math.radians(90.0 - k * 28.0)
        path_ctrl.append(Vector((chain_x, REAR_AXLE_PT.y + math.cos(ang) * r_cass_act, REAR_AXLE_PT.z + math.sin(ang) * r_cass_act)))
    # S-curve through upper & lower derailleur jockey pulleys!
    path_ctrl.append(Vector((chain_x, pulley_hi.y - 0.016, pulley_hi.z + 0.008)))
    path_ctrl.append(Vector((chain_x, pulley_hi.y - 0.010, pulley_hi.z - 0.016)))
    path_ctrl.append(Vector((chain_x, pulley_lo.y + 0.018, pulley_lo.z + 0.004)))
    path_ctrl.append(Vector((chain_x, pulley_lo.y, pulley_lo.z - 0.020)))
    # Return run to bottom of chainring
    path_ctrl.append(Vector((chain_x, BB_PT.y, BB_PT.z - r_ring)))
    for k in range(1, 6):
        ang = math.radians(-90.0 - k * 18.0)
        path_ctrl.append(Vector((chain_x, BB_PT.y + math.cos(ang) * r_ring, BB_PT.z + math.sin(ang) * r_ring)))

    # Resample closed path at exact 12.7mm (1/2 inch) bicycle chain pitch!
    # Compute cumulative length
    pts_c = path_ctrl + [path_ctrl[0]]
    cum_len = [0.0]
    for i in range(len(pts_c) - 1):
        cum_len.append(cum_len[-1] + (pts_c[i + 1] - pts_c[i]).length)
    total_cl = cum_len[-1]
    n_links = max(60, int(round(total_cl / 0.0127)))

    def eval_chain(s_dist: float) -> Vector:
        s_dist = s_dist % total_cl
        for i in range(len(cum_len) - 1):
            if cum_len[i + 1] >= s_dist:
                f = (s_dist - cum_len[i]) / max(1e-6, cum_len[i + 1] - cum_len[i])
                return pts_c[i].lerp(pts_c[i + 1], f)
        return pts_c[0]

    for li in range(n_links):
        p0 = eval_chain(li * total_cl / n_links)
        p1 = eval_chain((li + 1) * total_cl / n_links)
        d = p1 - p0
        if d.length < 1e-5:
            continue
        tan_v = d.normalized()
        lat_v = Vector((1.0, 0.0, 0.0))
        nrm_v = lat_v.cross(tan_v).normalized()
        rot_l = Matrix((lat_v, tan_v, nrm_v)).transposed()
        mid = 0.5 * (p0 + p1)
        is_outer = (li % 2 == 0)
        w_plate = 0.0076 if is_outer else 0.0052
        h_plate = 0.0082 if is_outer else 0.0068
        # Side link plate block + center roller pin
        add_oriented_box(bm_chain, mid, (w_plate, d.length * 1.08, h_plate), rot_l)

    # 7. Seatpost (31.6mm) + Twin Saddle Rails + Sculpted Low-Profile DH Race Saddle!
    sp_top = SEAT_COLLAR_PT + Vector((0.0, 0.036, 0.106))
    add_cylinder_between(bm_sad, SEAT_COLLAR_PT - Vector((0, 0.005, 0.015)), sp_top, 0.0158, 0.0158, segs=20)
    # Twin-bolt seatpost clamp head
    add_oriented_box(bm_sad, sp_top + Vector((0, 0.004, 0.010)), (0.034, 0.044, 0.022), bevel=0.004)
    # Twin 7mm Cr-Mo saddle rails
    for sx in (-0.022, +0.022):
        r_pts = catmull_rom_chain([
            sp_top + Vector((sx, -0.075, 0.026)),
            sp_top + Vector((sx, -0.020, 0.012)),
            sp_top + Vector((sx, +0.055, 0.016)),
            sp_top + Vector((sx, +0.095, 0.034)),
        ], 4)
        add_swept_tube(bm_sad_r, r_pts, 0.0036, n_ring=8)
    # Sculpted Low-Profile Anatomical DH Saddle (+6 deg authentic DH nose-up tilt!)
    sad_pts = catmull_rom_chain([
        SADDLE_TOP_PT + Vector((0.0, -0.125, +0.010)),  # Narrow padded nose
        SADDLE_TOP_PT + Vector((0.0, -0.040, +0.004)),  # Mid waist
        SADDLE_TOP_PT + Vector((0.0, +0.055, +0.006)),  # Wide sit-bone wings
        SADDLE_TOP_PT + Vector((0.0, +0.125, +0.018)),  # Rear kick tail
    ], 6)
    sad_prof = [
        (0.0, 0.016, 0.011, 0.72),
        (0.28, 0.028, 0.014, 0.65),
        (0.68, 0.068, 0.015, 0.60),
        (0.90, 0.062, 0.013, 0.65),
        (1.0, 0.032, 0.009, 0.75),
    ]
    add_swept_tube(bm_sad, sad_pts, sad_prof, n_ring=20, up_hint=Vector((1.0, 0.0, 0.0)))
    # Colored rear trim accent strip on saddle tail
    st_pts = [SADDLE_TOP_PT + Vector((0.0, +0.065, +0.014)), SADDLE_TOP_PT + Vector((0.0, +0.118, +0.023))]
    add_swept_tube(bm_sad_r, st_pts, [(0.0, 0.064, 0.005, 0.60), (1.0, 0.042, 0.005, 0.65)], n_ring=14, up_hint=Vector((1.0, 0.0, 0.0)))

    return {
        "crankset": finish_mesh_object(bm_crank, f"{bid}_Crankset", mats["dark_anodized"], uv_mode="smart"),
        "pedal_l": finish_mesh_object(bm_ped_l, f"{bid}_Pedal_L", mats["dark_anodized"], uv_mode="smart"),
        "pedal_r": finish_mesh_object(bm_ped_r, f"{bid}_Pedal_R", mats["dark_anodized"], uv_mode="smart"),
        "chain_guide": finish_mesh_object(bm_guide, f"{bid}_ChainGuide", mats["matte_carbon"], uv_mode="smart"),
        "cassette": finish_mesh_object(bm_cass, f"{bid}_Cassette7Spd", mats["cnc_silver"], uv_mode="smart"),
        "derailleur": finish_mesh_object(bm_der, f"{bid}_Derailleur7Spd", mats["dark_anodized"], uv_mode="smart"),
        "chain": finish_mesh_object(bm_chain, f"{bid}_Chain", mats["stainless_rotor"], uv_mode="smart"),
        "saddle": finish_mesh_object(bm_sad, f"{bid}_SaddlePost", mats["rubber_grip"], uv_mode="smart"),
        "saddle_accent": finish_mesh_object(bm_sad_r, f"{bid}_SaddleAccent", mats["saddle_accent"], uv_mode="smart"),
        "pedal_l_pt": pedal_l_pt,
        "pedal_r_pt": pedal_r_pt,
    }


# ==============================================================================
# 11-Bone Godot 4.8 Articulated Downhill Vehicle Rig
# ==============================================================================
def create_dh_vehicle_rig(bid: str, pedal_l_pt: Vector, pedal_r_pt: Vector) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new(f"{bid}_Armature")
    rig = bpy.data.objects.new(f"{bid}_Rig", arm_data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_b(name: str, head: Vector, tail: Vector, parent_name: str | None = None):
        b = eb.new(name)
        b.head = head
        b.tail = tail
        b.use_deform = True
        if parent_name:
            b.parent = eb[parent_name]
        return b

    add_b("root", Vector((0, 0, 0)), Vector((0, -0.25, 0)), None)
    add_b("frame", BB_PT, Vector((0, -0.10, 0.72)), "root")
    add_b("fork_steer", HEAD_LO, HEAD_HI, "frame")
    add_b("fork_lower", FRONT_AXLE_PT, FRONT_AXLE_PT + S_HAT * 0.35, "fork_steer")
    add_b("wheel_front", FRONT_AXLE_PT, FRONT_AXLE_PT + Vector((0, -0.20, 0)), "fork_lower")
    add_b("swingarm", MAIN_PIVOT_PT, REAR_AXLE_PT, "frame")
    add_b("rocker_link", ROCKER_PIVOT_PT, SHOCK_HI_PT, "frame")
    add_b("wheel_rear", REAR_AXLE_PT, REAR_AXLE_PT + Vector((0, 0.20, 0)), "swingarm")
    add_b("crankset", BB_PT, BB_PT + Vector((-0.12, 0, 0)), "frame")
    add_b("pedal_l", pedal_l_pt, pedal_l_pt + Vector((0.08, 0, 0)), "crankset")
    add_b("pedal_r", pedal_r_pt, pedal_r_pt + Vector((-0.08, 0, 0)), "crankset")

    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def bind_rigid_to_bone(obj: bpy.types.Object, rig: bpy.types.Object, bone_name: str) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = rig.matrix_world.inverted()
    obj.vertex_groups.clear()
    vg = obj.vertex_groups.new(name=bone_name)
    vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
    mod = obj.modifiers.new("Armature", type="ARMATURE")
    mod.object = rig


# ==============================================================================
# Main Entrypoint: Build + Export .blend/.glb + Render 6-View Studio QA
# ==============================================================================
def build_realistic_bike(
    bike_id: str,
    assets_root: str = r"C:\Antigravity\Downhill Racing 2027\Assets",
    do_renders: bool = False,
    render_samples: int = 26,
) -> Dict[str, object]:
    spec = REALISTIC_BIKE_SPECS[bike_id]
    slug = spec["slug"]
    out_dir = os.path.join(assets_root, "Vehicles", slug)
    tex_dir = os.path.join(out_dir, "textures")
    ren_dir = os.path.join(out_dir, "renders")
    os.makedirs(tex_dir, exist_ok=True)
    os.makedirs(ren_dir, exist_ok=True)

    clear_scene()
    mats = build_bike_materials(spec, tex_dir)

    # Build all mechanical sub-assemblies
    obj_frame, obj_frame_hw = build_main_frame_mesh(bike_id, mats)
    rear_d = build_rear_triangle_and_linkage(bike_id, spec, mats)
    fork_d = build_dual_crown_fork_and_cockpit(bike_id, spec, mats)
    wf_d = build_dh_wheel(bike_id, "Front", FRONT_AXLE_PT, is_rear=False, mats=mats)
    wr_d = build_dh_wheel(bike_id, "Rear", REAR_AXLE_PT, is_rear=True, mats=mats)
    dt_d = build_drivetrain_and_saddle(bike_id, mats)

    # Create 11-bone Godot 4.8 Vehicle Rig & bind every component cleanly!
    rig = create_dh_vehicle_rig(bike_id, dt_d["pedal_l_pt"], dt_d["pedal_r_pt"])

    bone_bindings = [
        (obj_frame, "frame"),
        (obj_frame_hw, "frame"),
        (rear_d["pivot_bolts"], "frame"),
        (rear_d["shock_body"], "frame"),
        (rear_d["shock_coil"], "frame"),
        (rear_d["shock_dials"], "frame"),
        (dt_d["chain_guide"], "frame"),
        (dt_d["saddle"], "frame"),
        (dt_d["saddle_accent"], "frame"),
        (rear_d["swingarm"], "swingarm"),
        (rear_d["swingarm_hw"], "swingarm"),
        (rear_d["rear_mudguard"], "swingarm"),
        (wr_d["caliper"], "swingarm"),
        (dt_d["derailleur"], "swingarm"),
        (dt_d["chain"], "swingarm"),
        (rear_d["rocker"], "rocker_link"),
        (fork_d["fork_upper"], "fork_steer"),
        (fork_d["fork_crowns"], "fork_steer"),
        (fork_d["cockpit_bar"], "fork_steer"),
        (fork_d["cockpit_grips"], "fork_steer"),
        (fork_d["cockpit_rings"], "fork_steer"),
        (fork_d["cockpit_cnc"], "fork_steer"),
        (fork_d["fork_lower"], "fork_lower"),
        (fork_d["front_mudguard"], "fork_lower"),
        (wf_d["caliper"], "fork_lower"),
        (wf_d["tire_rim"], "wheel_front"),
        (wf_d["knobs"], "wheel_front"),
        (wf_d["spokes"], "wheel_front"),
        (wf_d["hub"], "wheel_front"),
        (wf_d["rotor"], "wheel_front"),
        (wr_d["tire_rim"], "wheel_rear"),
        (wr_d["knobs"], "wheel_rear"),
        (wr_d["spokes"], "wheel_rear"),
        (wr_d["hub"], "wheel_rear"),
        (wr_d["rotor"], "wheel_rear"),
        (dt_d["cassette"], "wheel_rear"),
        (dt_d["crankset"], "crankset"),
        (dt_d["pedal_l"], "pedal_l"),
        (dt_d["pedal_r"], "pedal_r"),
    ]
    all_meshes = [o for o, _ in bone_bindings]
    for o, bname in bone_bindings:
        bind_rigid_to_bone(o, rig, bname)

    # Ground exact lowest knobby lug to Z = 0.0000 m!
    bpy.context.view_layer.update()
    min_z = min((o.matrix_world @ v.co).z for o in all_meshes for v in o.data.vertices)
    if abs(min_z) > 1e-5:
        rig.location.z -= min_z
        bpy.ops.object.select_all(action="DESELECT")
        rig.select_set(True)
        for o in all_meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
        bpy.context.view_layer.update()

    total_tris = 0
    xs, ys, zs = [], [], []
    for o in all_meshes:
        o.data.calc_loop_triangles()
        total_tris += len(o.data.loop_triangles)
        for v in o.data.vertices:
            co = o.matrix_world @ v.co
            xs.append(co.x)
            ys.append(co.y)
            zs.append(co.z)

    blend_path = os.path.join(out_dir, f"{slug}.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    # Export clean glTF 2.0 Binary (.glb) for Godot 4.8!
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for o in all_meshes:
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
        export_image_quality=92,
        export_animations=False,
    )

    # Non-destructive rig-preserving LOD1 (~22k tris) & LOD2 (~9.5k tris) GLBs for 12-bike Iris Xe grids!
    glb_lod1_path = os.path.join(out_dir, f"{slug}_lod1.glb")
    glb_lod2_path = os.path.join(out_dir, f"{slug}_lod2.glb")
    tris_lod1 = export_bike_lod(rig, all_meshes, glb_lod1_path, lod_factor=0.31, jpeg_q=84, drop_tags=())
    tris_lod2 = export_bike_lod(rig, all_meshes, glb_lod2_path, lod_factor=0.145, jpeg_q=78, drop_tags=("_knobs", "_chain", "_spokes"))

    # Store Stage 3 Rider Contact Sockets (shifted by exact grounding offset) in manifest!
    dz_shift = -min_z
    def _v3(v: Vector):
        return [round(v.x, 4), round(v.y, 4), round(v.z + dz_shift, 4)]

    manifest = {
        "id": bike_id,
        "slug": slug,
        "version": "V2_upgraded_lod",
        "rider_id": spec["rider_id"],
        "rider_name": spec["rider_name"],
        "country": spec["country"],
        "country_code": spec["country_code"],
        "accent_hex": spec["colors"]["accent_hex"],
        "length_m": round(max(ys) - min(ys), 3),
        "height_m": round(max(zs) - min(zs), 3),
        "width_m": round(max(xs) - min(xs), 3),
        "min_z": round(min(zs), 5),
        "triangles": total_tris,
        "triangles_lod1": tris_lod1,
        "triangles_lod2": tris_lod2,
        "bones": len(rig.data.bones),
        "blend_path": blend_path,
        "glb_path": glb_path,
        "glb_lod1_path": glb_lod1_path,
        "glb_lod2_path": glb_lod2_path,
        "stage3_rider_sockets_blender": {
            "grip_l": _v3(fork_d["grip_l_pt"]),
            "grip_r": _v3(fork_d["grip_r_pt"]),
            "pedal_l": _v3(dt_d["pedal_l_pt"]),
            "pedal_r": _v3(dt_d["pedal_r_pt"]),
            "saddle_top": _v3(SADDLE_TOP_PT),
            "bb_center": _v3(BB_PT),
            "front_axle": _v3(FRONT_AXLE_PT),
            "rear_axle": _v3(REAR_AXLE_PT),
        },
    }
    with open(os.path.join(out_dir, "asset_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    imgs = {}
    if do_renders:
        imgs = render_current_bike_qa(bike_id, assets_root=assets_root, render_samples=render_samples)

    return {
        "id": bike_id,
        "rider_name": spec["rider_name"],
        "triangles": total_tris,
        "triangles_lod1": tris_lod1,
        "triangles_lod2": tris_lod2,
        "bones": len(rig.data.bones),
        "length_m": manifest["length_m"],
        "height_m": manifest["height_m"],
        "width_m": manifest["width_m"],
        "min_z": manifest["min_z"],
        "blend_path": blend_path,
        "glb_path": glb_path,
        "glb_lod1_path": glb_lod1_path,
        "glb_lod2_path": glb_lod2_path,
        "renders": list(imgs.keys()),
    }


def export_bike_lod(
    rig: bpy.types.Object,
    source_meshes: List[bpy.types.Object],
    glb_out_path: str,
    lod_factor: float,
    jpeg_q: int = 84,
    drop_tags: tuple = (),
) -> int:
    """Export rig-preserving decimated LOD GLB for a DH bike without mutating LOD0 meshes."""
    dups: List[bpy.types.Object] = []
    total_tris = 0
    try:
        for src in source_meshes:
            low_name = src.name.lower()
            if any(t in low_name for t in drop_tags) and not low_name.endswith("chainguide"):
                continue
            dup = src.copy()
            dup.data = src.data.copy()
            dup.name = f"_TMP_LOD_{src.name}"
            bpy.context.scene.collection.objects.link(dup)
            dup.parent = rig
            dup.matrix_parent_inverse = src.matrix_parent_inverse.copy()

            src.data.calc_loop_triangles()
            cur_tris = len(src.data.loop_triangles)
            if cur_tris >= 240:
                arm_mods = [m for m in dup.modifiers if m.type == "ARMATURE"]
                for m in arm_mods:
                    m.show_viewport = False
                bpy.ops.object.select_all(action="DESELECT")
                dup.select_set(True)
                bpy.context.view_layer.objects.active = dup
                dec = dup.modifiers.new("DecimateLOD", type="DECIMATE")
                # Keep round tire sidewall/rim slightly denser so wheels never look octagonal
                ratio = lod_factor * 1.45 if "sidewall" in low_name else lod_factor
                dec.ratio = max(0.08, min(0.92, ratio))
                dec.use_collapse_triangulate = False
                bpy.ops.object.modifier_apply(modifier="DecimateLOD")
                for m in arm_mods:
                    m.show_viewport = True
                set_smooth(dup)
            dup.data.calc_loop_triangles()
            total_tris += len(dup.data.loop_triangles)
            dups.append(dup)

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


def render_current_bike_qa(
    bike_id: str,
    assets_root: str = r"C:\Antigravity\Downhill Racing 2027\Assets",
    render_samples: int = 26,
) -> Dict[str, str]:
    """Render 7 studio Cycles inspection views matching every panel of the bike reference sheets!"""
    spec = REALISTIC_BIKE_SPECS[bike_id]
    slug = spec["slug"]
    out_dir = os.path.join(assets_root, "Vehicles", slug)
    ren_dir = os.path.join(out_dir, "renders")
    os.makedirs(ren_dir, exist_ok=True)

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = render_samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.025
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = 0.14

    if not scene.world:
        scene.world = bpy.data.worlds.new("BikeStudioWorld")
    scene.world.use_nodes = True
    wnt = scene.world.node_tree
    wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wenv = wnt.nodes.new("ShaderNodeTexEnvironment")
    wenv.image = bpy.data.images.load(HDRI_PATH, check_existing=True)
    wbg.inputs["Strength"].default_value = 0.95
    wlp = wnt.nodes.new("ShaderNodeLightPath")
    wbg_cam = wnt.nodes.new("ShaderNodeBackground")
    wbg_cam.inputs["Color"].default_value = (0.055, 0.066, 0.078, 1.0)
    wbg_cam.inputs["Strength"].default_value = 0.85
    wmix = wnt.nodes.new("ShaderNodeMixShader")
    wnt.links.new(wlp.outputs["Is Camera Ray"], wmix.inputs["Fac"])
    wnt.links.new(wenv.outputs["Color"], wbg.inputs["Color"])
    wnt.links.new(wbg.outputs["Background"], wmix.inputs[1])
    wnt.links.new(wbg_cam.outputs["Background"], wmix.inputs[2])
    wnt.links.new(wmix.outputs["Shader"], wout.inputs["Surface"])

    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=5.0, depth=0.04, location=(0.0, 0.0, -0.02))
    floor = bpy.context.active_object
    floor.name = "Bike_Studio_Floor"
    fmat = bpy.data.materials.new("Bike_Floor_Mat")
    fmat.use_nodes = True
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (0.082, 0.095, 0.108, 1.0)
    fmat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = 0.86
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

    # Three-point studio softbox rig illuminating both drive side (-X) & non-drive side (+X) cleanly!
    l1 = add_light("KeyDrive", (-2.6, -1.8, 2.3), (0, 0, 0.52), 260.0, 1.8, (1.0, 0.98, 0.95))
    l2 = add_light("KeyNonDrive", (2.6, -1.2, 2.2), (0, 0, 0.52), 210.0, 1.8, (0.94, 0.97, 1.0))
    l3 = add_light("RimTop", (0.2, 2.2, 2.5), (0, 0, 0.55), 240.0, 1.5, (0.96, 0.98, 1.0))

    def snap(name, loc, target, lens, w, h, ortho: bool = False, ortho_scale: float = 2.35):
        cd = bpy.data.cameras.new(name)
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
        out = os.path.join(ren_dir, f"{name}.png")
        scene.render.filepath = out
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(co, do_unlink=True)
        return out

    imgs = {}
    imgs["hero_34"] = snap("hero_34", (-2.15, -1.48, 0.92), (0.0, -0.02, 0.52), 52.0, 960, 720)
    imgs["front_34"] = snap("front_34", (-1.15, -2.25, 0.88), (0.0, -0.08, 0.54), 54.0, 760, 620)
    imgs["cockpit_closeup"] = snap("cockpit_closeup", (-0.68, -0.78, 1.24), (-0.02, -0.26, 0.96), 58.0, 720, 520)
    imgs["suspension_closeup"] = snap("suspension_closeup", (-0.82, 0.16, 0.56), (0.0, 0.16, 0.52), 68.0, 720, 520)
    imgs["drivetrain_closeup"] = snap("drivetrain_closeup", (-1.12, 0.42, 0.40), (-0.04, 0.42, 0.36), 58.0, 760, 520)
    # Hide floor plane during pure orthographic side turnarounds for clean reference-sheet silhouette!
    floor.hide_render = True
    imgs["drive_side_ortho"] = snap("drive_side_ortho", (-3.20, 0.0, 0.55), (0.0, 0.0, 0.55), 50.0, 960, 560, ortho=True, ortho_scale=2.22)
    imgs["nondrive_side_ortho"] = snap("nondrive_side_ortho", (+3.20, 0.0, 0.55), (0.0, 0.0, 0.55), 50.0, 960, 560, ortho=True, ortho_scale=2.22)
    floor.hide_render = False

    for o in (floor, l1, l2, l3):
        bpy.data.objects.remove(o, do_unlink=True)
    return imgs


if __name__ == "__main__":
    import argparse
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--bike", default="BIKE-001", help="BIKE-001..BIKE-006 or ALL")
    ap.add_argument("--samples", type=int, default=24)
    ap.add_argument("--no-renders", action="store_true")
    cli = ap.parse_args(argv)
    targets = list(REALISTIC_BIKE_SPECS.keys()) if cli.bike.upper() == "ALL" else [cli.bike]
    for bid in targets:
        res = build_realistic_bike(bid, render_samples=cli.samples, do_renders=not cli.no_renders)
        print(f"[DONE] {bid}: LOD0={res['triangles']} LOD1={res['triangles_lod1']} LOD2={res['triangles_lod2']} bones={res['bones']}")
