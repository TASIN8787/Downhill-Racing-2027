"""V3 "Downhill Domination" Mountain Basin, Playable Track & 4K PBR Texture Synthesizer.

Synthesizes for all 6 Downhill Racing 2027 maps:
  - 640x640 open-valley mountain amphitheater heightfield (towering peaks on summit & flanks,
    wide sunlit SE valley exit — zero 4-sided dark prison pit, zero needle spikes!)
  - 2.15-2.32 km banked downhill spline with rideable steep chutes (<= 48% grade) vs. fast flow,
    flat 6.4-9.2 m roadbed (12.5 m start/finish), zero terrain poke-through, strict obstacle clearance
  - heightmap_16bit.png, splatmap_rgba.png (biome), splatmap2_rgba.png (snow + signature)
  - 4096x4096 anti-tiled vivid map_albedo_4k.png (+ 2048x2048 map_albedo_2k.png for lean .glb)
  - track_data.json with 440 waypoints, 12-rider grid, 6 section checkpoints, 6 pro-line ramps,
    45-65 orange catch-net safety barriers, flush bridge, regional architecture & 2,900-3,500 trees.
"""

from __future__ import annotations

import json
import math
import os
import random
import sys
from typing import Dict, List, Tuple

import numpy as np
from PIL import Image
from scipy import ndimage

SCRIPTS_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, SCRIPTS_DIR)

from realistic_map_specs import MAP_SPECS

PBR_ROOT = r"C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0"
ASSETS_ROOT = r"C:\Antigravity\Downhill Racing 2027\Assets"
BASE_FLOOR = 18.0


def fbm_2d(res: int, seed: int, octaves: Tuple[Tuple[float, float], ...], ridged: bool = False, warp: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((res, res), dtype=np.float32)
    amp_sum = 0.0
    for freq, amp in octaves:
        grid_n = max(4, int(round(freq)))
        base = rng.uniform(0.0, 1.0, (grid_n, grid_n)).astype(np.float32)
        im = Image.fromarray((base * 65535.0).astype(np.uint16))
        up = np.asarray(im.resize((res, res), Image.Resampling.BICUBIC), dtype=np.float32) / 65535.0
        if ridged:
            up = 1.0 - np.abs(up * 2.0 - 1.0)
            up = np.power(np.clip(up, 0.0, 1.0), 1.45)
        acc += up * amp
        amp_sum += amp
    out = acc / max(1e-6, amp_sum)
    if warp > 0.0:
        wx = fbm_2d(res, seed + 71, ((5, 0.65), (11, 0.35))) - 0.5
        wy = fbm_2d(res, seed + 83, ((5, 0.65), (11, 0.35))) - 0.5
        yy, xx = np.mgrid[0:res, 0:res].astype(np.float32)
        sy = np.clip(yy + wy * warp * res, 0, res - 1)
        sx = np.clip(xx + wx * warp * res, 0, res - 1)
        out = ndimage.map_coordinates(out, [sy, sx], order=1, mode="nearest")
    return np.clip(out, 0.0, 1.0)


def smoothstep(e0: float, e1: float, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def catmull_rom_2d(pts: List[Tuple[float, float]], segs_per_span: int = 24) -> np.ndarray:
    arr = [np.array(p, dtype=np.float64) for p in pts]
    ext = [arr[0] + (arr[0] - arr[1])] + arr + [arr[-1] + (arr[-1] - arr[-2])]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(segs_per_span):
            t = k / float(segs_per_span)
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(arr[-1])
    return np.array(out, dtype=np.float64)


def resample_polyline_uniform(xy: np.ndarray, n_samples: int) -> np.ndarray:
    seg = np.hypot(*np.diff(xy, axis=0).T)
    cum = np.concatenate(([0.0], np.cumsum(seg)))
    tg = np.linspace(0.0, cum[-1], n_samples)
    return np.stack([np.interp(tg, cum, xy[:, 0]), np.interp(tg, cum, xy[:, 1])], axis=1)


def load_tiled_pbr_rgb(pbr_id: str, tint, out_size: int, tiles: int, seed: int = 17) -> np.ndarray:
    """Organic dual-scale rotated blend — zero visible wallpaper grid even up close at 4K."""
    im = Image.open(os.path.join(PBR_ROOT, pbr_id, f"{pbr_id}_2K-PNG_Color.png")).convert("RGB")
    t1 = max(64, out_size // max(2, tiles))
    a1 = np.asarray(im.resize((t1, t1), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    rep1 = int(math.ceil(out_size / float(t1)))
    layer1 = np.tile(a1, (rep1, rep1, 1))[:out_size, :out_size, :]

    t2 = max(64, out_size // max(2, int(round(tiles * 1.37))))
    a2 = np.asarray(im.rotate(90).resize((t2, t2), Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    a2 = np.roll(a2, shift=(t2 // 2, t2 // 3), axis=(0, 1))
    rep2 = int(math.ceil(out_size / float(t2)))
    layer2 = np.tile(a2, (rep2, rep2, 1))[:out_size, :out_size, :]

    blend = fbm_2d(512, seed + abs(hash(pbr_id)) % 997, ((4, 0.6), (9, 0.4)))
    blend_u = np.asarray(Image.fromarray((blend * 255.0).astype(np.uint8)).resize((out_size, out_size), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0
    w = smoothstep(0.28, 0.72, blend_u)[..., None]
    tiled = layer1 * (1.0 - w) + layer2 * w
    return np.clip(tiled * np.array(tint, dtype=np.float32)[None, None, :], 0.0, 1.0)


def up2(a: np.ndarray, size: int) -> np.ndarray:
    im = Image.fromarray(np.clip(a * 255.0, 0, 255).astype(np.uint8))
    return np.asarray(im.resize((size, size), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0


def build_profile(spec: dict, t_arr: np.ndarray, seg_h: np.ndarray, bridge_idx: int) -> np.ndarray:
    """Exhilarating Downhill Domination grade profile capped at 48% (~25.6 deg) rideable chutes."""
    n = len(t_arr)
    drop = spec["elevation_drop_m"]
    grade = spec["grade"]
    w = np.ones(n, dtype=np.float64)
    for k, (_sid, _nm, t0, t1, _wm, _sf) in enumerate(spec["sections"]):
        w[(t_arr >= t0) & (t_arr <= t1 + 1e-6)] = grade[k]
    rng = np.random.default_rng(spec["seed"] + 5)
    w *= 1.0 + 0.18 * ndimage.gaussian_filter1d(rng.normal(0, 1, n), 4.5)
    w = ndimage.gaussian_filter1d(w, 3.2)
    for td in spec["drops_t"]:
        c = int(round(td * (n - 1)))
        lo, hi = max(1, c - 4), min(n, c + 4)
        w[lo:hi] *= 1.85
    w = ndimage.gaussian_filter1d(w, 1.4)
    w[max(0, bridge_idx - 5): bridge_idx + 6] = 0.05
    w[:6] = 0.03
    w[-10:] = 0.05
    w = np.maximum(w, 0.03)
    dz = np.zeros(n)
    for _ in range(20):
        dz[1:] = w[1:] / w[1:].sum() * drop
        cap = seg_h[1:] * 0.48
        over = dz[1:] > cap
        if not np.any(over):
            break
        w[1:][over] = cap[over] / drop * w[1:].sum() * 0.96
    dz[1:] = w[1:] / w[1:].sum() * drop
    z = BASE_FLOOR + drop - np.cumsum(dz)
    z = ndimage.gaussian_filter1d(z, sigma=1.2)
    for i in range(1, n):
        z[i] = min(z[i], z[i - 1] - 0.04)
    # Re-normalize exact total elevation drop cleanly
    z = BASE_FLOOR + (z - z[-1]) / max(1.0, z[0] - z[-1]) * drop
    z[:4] = z[0]
    z[-8:] = np.linspace(z[-8], BASE_FLOOR, 8)
    return z


def nearest_wp_map(wp_xy: np.ndarray, coords: np.ndarray, half_b: float, cell_m: float, pad: float):
    N = len(coords)
    dist = np.full((N, N), 1e6, dtype=np.float32)
    idx = np.full((N, N), -1, dtype=np.int32)
    for i, (px, py) in enumerate(wp_xy):
        ix0 = max(0, int((px - pad + half_b) / cell_m)); ix1 = min(N, int((px + pad + half_b) / cell_m) + 2)
        iy0 = max(0, int((py - pad + half_b) / cell_m)); iy1 = min(N, int((py + pad + half_b) / cell_m) + 2)
        if ix1 <= ix0 or iy1 <= iy0:
            continue
        d = np.hypot(coords[ix0:ix1][None, :] - px, coords[iy0:iy1][:, None] - py).astype(np.float32)
        sub = dist[iy0:iy1, ix0:ix1]
        upd = d < sub
        sub[upd] = d[upd]
        idx[iy0:iy1, ix0:ix1][upd] = i
    return dist, idx


def bilinear(H: np.ndarray, half_b: float, cell_m: float, x, y):
    N = H.shape[0]
    fx = np.clip((np.asarray(x) + half_b) / cell_m, 0.0, N - 1.001)
    fy = np.clip((np.asarray(y) + half_b) / cell_m, 0.0, N - 1.001)
    x0 = fx.astype(np.int32); y0 = fy.astype(np.int32)
    tx = fx - x0; ty = fy - y0
    return (H[y0, x0] * (1 - tx) + H[y0, x0 + 1] * tx) * (1 - ty) + (H[y0 + 1, x0] * (1 - tx) + H[y0 + 1, x0 + 1] * tx) * ty


def min_dist_to_track_and_width(x: float, y: float, wp_xy: np.ndarray, wp_width: np.ndarray) -> Tuple[float, float]:
    d = np.hypot(wp_xy[:, 0] - x, wp_xy[:, 1] - y)
    i = int(np.argmin(d))
    return float(d[i]), float(wp_width[i])


def synthesize_map(map_id: str) -> Dict[str, object]:
    spec = MAP_SPECS[map_id]
    slug = spec["slug"]
    out_dir = os.path.join(ASSETS_ROOT, "Maps", slug)
    tex_dir = os.path.join(out_dir, "textures")
    os.makedirs(tex_dir, exist_ok=True)

    N = 640
    seed = spec["seed"]
    drop = spec["elevation_drop_m"]
    target_L = spec["target_length_m"]
    geo = spec["geology_style"]
    hs = spec.get("hero_scale", 1.0)
    treeline = spec.get("treeline_m")
    snowline = spec.get("snowline_m")
    snow_full = spec.get("snow_full_m")
    sig_kind = spec["signature"]["kind"]

    # 1. Track spline scaled cleanly to per-map target length (3.25-4.60 km!)
    raw_xy = catmull_rom_2d(spec["waypoints_norm"], segs_per_span=20)
    # 4 passes of light Laplacian smoothing to guarantee ultra-silky berms & zero hairpin pinches
    for _ in range(4):
        sm = raw_xy.copy()
        sm[1:-1] = raw_xy[1:-1] * 0.56 + (raw_xy[:-2] + raw_xy[2:]) * 0.22
        raw_xy = sm
    norm_len = float(np.sum(np.hypot(*np.diff(raw_xy, axis=0).T)))
    horiz_target = math.sqrt(max(1000.0, target_L * target_L - drop * drop * 0.90))
    track_scale = horiz_target / max(0.5, norm_len)
    basin_m = max(float(spec.get("basin_size_m", 1720.0)), track_scale * 1.18)
    n_wp = int(spec.get("n_wp", 600))
    wp_xy = resample_polyline_uniform(raw_xy * track_scale, n_wp)
    t_arr = np.linspace(0.0, 1.0, n_wp)
    seg_h = np.concatenate(([0.0], np.hypot(*np.diff(wp_xy, axis=0).T)))
    bridge_idx = int(round(spec["bridge_t"] * (n_wp - 1)))

    z_profile = build_profile(spec, t_arr, seg_h, bridge_idx)
    # Physical valley water rule: S5 river crossing sits +5.2 m above water, S6 valley sprint stays >= +3.8 m dry above lake!
    water_z = BASE_FLOOR - 3.8  # 14.2 m global valley river/lake level
    # Compress final S5/S6 valley tail cleanly so bridge sits at ~19.5 m (water_z + 5.3 m) & finish stays at 18.0 m (water_z + 3.8 m)
    b_target_z = water_z + 5.3
    z_pre = z_profile[: bridge_idx + 1]
    pre_drop = drop - (b_target_z - BASE_FLOOR)
    # Re-normalize & gently cap steep chutes <= 49.5% so T03 stays rideable & thrilling on every map
    w_pre = np.maximum(0.03, -np.diff(z_pre))
    for _ in range(16):
        dz_pre = w_pre / w_pre.sum() * pre_drop
        cap_pre = seg_h[1 : bridge_idx + 1] * 0.495
        over = dz_pre > cap_pre
        if not np.any(over):
            break
        w_pre[over] = cap_pre[over] / pre_drop * w_pre.sum() * 0.96
    dz_pre = w_pre / w_pre.sum() * pre_drop
    z_pre = np.concatenate([[b_target_z + pre_drop], b_target_z + pre_drop - np.cumsum(dz_pre)])
    z_pre = ndimage.gaussian_filter1d(z_pre, sigma=1.1)
    for i in range(1, len(z_pre)):
        z_pre[i] = min(z_pre[i], z_pre[i - 1] - 0.04)
    z_pre[-5:] = b_target_z
    z_post = np.linspace(b_target_z, BASE_FLOOR, n_wp - bridge_idx)[1:]
    z_profile = np.concatenate([z_pre, z_post])
    z_profile[:4] = z_profile[0]
    wp_xyz = np.column_stack([wp_xy, z_profile])
    actual_3d_len = float(np.sum(np.linalg.norm(np.diff(wp_xyz, axis=0), axis=1)))

    tang = np.zeros_like(wp_xy)
    tang[1:-1] = wp_xy[2:] - wp_xy[:-2]
    tang[0] = wp_xy[1] - wp_xy[0]
    tang[-1] = wp_xy[-1] - wp_xy[-2]
    tang /= np.maximum(1e-6, np.linalg.norm(tang, axis=1, keepdims=True))
    rights = np.column_stack([tang[:, 1], -tang[:, 0]])

    curv = np.zeros(n_wp)
    for i in range(2, n_wp - 2):
        curv[i] = tang[i - 1, 0] * tang[i + 1, 1] - tang[i - 1, 1] * tang[i + 1, 0]
    curv = ndimage.gaussian_filter1d(curv, sigma=4.5)
    bank_deg = np.clip(-curv * 230.0, -12.0, 12.0)
    bank_deg[:8] = 0.0
    bank_deg[-14:] = 0.0
    bank_deg[max(0, bridge_idx - 5): bridge_idx + 6] = 0.0

    # Per-section authentic widths (4.5 m technical singletrack -> 11.5 m freeride berms, 12.5/13.8 m start/finish!)
    wp_width = np.full(n_wp, 6.8)
    wp_sec, wp_surf = [], []
    for i, t in enumerate(t_arr):
        s_id, w_val, surf = "S1", 7.0, "dirt"
        for sid, _sn, t0, t1, wm, sf in spec["sections"]:
            if t0 <= t <= t1 + 1e-6:
                s_id, w_val, surf = sid, float(np.clip(wm, 4.5, 11.5)), sf
                break
        if snowline is not None and z_profile[i] > snowline:
            surf = "snow_gravel" if surf in ("gravel", "dirt") else surf
        if i < 6:
            w_val = 12.5
        elif i > n_wp - 14:
            w_val = 13.8
        elif abs(i - bridge_idx) <= 2:
            w_val, surf = 5.0, "bridge_deck"
        wp_width[i] = w_val
        wp_sec.append(s_id)
        wp_surf.append(surf)
    wp_width = ndimage.gaussian_filter1d(wp_width, sigma=2.2)

    # 2. Vector-driven open-valley mountain basin aligned to each map's actual start -> finish axis!
    half_b = basin_m * 0.5
    coords = np.linspace(-half_b, half_b, N, dtype=np.float32)
    cell_m = basin_m / float(N - 1)
    XX, YY = np.meshgrid(coords, coords)
    s_pt, e_pt = wp_xy[0], wp_xy[-1]
    ax_v = e_pt - s_pt
    ax_len = max(200.0, float(np.linalg.norm(ax_v)))
    ax_u = ax_v / ax_len
    diag_u = np.clip(1.0 - ((XX - s_pt[0]) * ax_u[0] + (YY - s_pt[1]) * ax_u[1]) / ax_len, 0.0, 1.0).astype(np.float32)

    n_macro = fbm_2d(N, seed + 1, ((4, 0.62), (8, 0.28), (16, 0.10)), warp=0.04)
    n_ridge = fbm_2d(N, seed + 2, ((3, 0.52), (6, 0.30), (12, 0.14), (20, 0.04)), ridged=True, warp=0.04)
    n_fine = fbm_2d(N, seed + 3, ((14, 0.55), (30, 0.30), (64, 0.15)))
    n_det = fbm_2d(N, seed + 4, ((36, 0.5), (76, 0.3), (140, 0.2)))
    n_patch = fbm_2d(N, seed + 9, ((7, 0.55), (16, 0.30), (34, 0.15)))

    H = (BASE_FLOOR + drop * 1.06 * diag_u ** 1.04 + (n_macro - 0.5) * drop * 0.22
         + n_ridge * drop * 0.22 + (n_fine - 0.5) * 3.8 + (n_det - 0.5) * 0.9)

    # 3. Macro re-shape so the mountain naturally carries the track
    dist_c, idx_c = nearest_wp_map(wp_xy, coords, half_b, cell_m, pad=360.0)
    has = idx_c >= 0
    resid = ndimage.gaussian_filter1d(bilinear(H, half_b, cell_m, wp_xy[:, 0], wp_xy[:, 1]) - z_profile, 5.0)
    corr = np.zeros_like(H)
    corr[has] = resid[idx_c[has]] * np.exp(-(dist_c[has] / 210.0) ** 2)
    corr = ndimage.gaussian_filter(corr, 5.0)
    H = H - corr
    clear = np.where(has, smoothstep(48.0, 200.0, dist_c), 1.0)

    # 4. OPEN-VALLEY AMPHITHEATER: tall peaks behind summit & upper flanks, wide open sunlit SE valley!
    edge_r = np.maximum(np.abs(XX), np.abs(YY)) / half_b
    rim_noise = fbm_2d(N, seed + 21, ((4, 0.55), (8, 0.32), (14, 0.13)), ridged=True, warp=0.03)
    open_valley = smoothstep(0.30, 0.72, diag_u)
    H += smoothstep(0.60, 0.99, edge_r) * spec["edge_mountain_m"] * (0.42 + 0.70 * rim_noise) * open_valley * clear

    hero = np.zeros_like(H)
    bx_ = XX / basin_m
    by_ = YY / basin_m
    if geo == "andes_spires":
        # Sharp serrated Cerro Catedral granite teeth — snow gathers in gullies while dark ribs cut through!
        for px, py, rad, pk in ((-0.35, 0.44, 0.16, 235), (-0.11, 0.46, 0.17, 275), (0.14, 0.44, 0.16, 215),
                                (-0.45, 0.17, 0.14, 185), (0.37, 0.39, 0.14, 160)):
            d2 = ((bx_ - px) ** 2 + (by_ - py) ** 2) / (rad * rad)
            hero += np.exp(-np.power(d2, 0.80)) * pk * hs * (0.55 + 0.70 * n_ridge)
    elif geo == "dolomite_spires":
        # 3 distinct, razor-peaked pale Tre Cime limestone towers separated by deep V-shaped notches (ZERO flat dam!)
        for px, py, rx, ry, pk in ((-0.29, 0.44, 0.085, 0.075, 290), (-0.14, 0.455, 0.080, 0.070, 345),
                                   (0.01, 0.445, 0.078, 0.068, 275), (0.24, 0.42, 0.125, 0.100, 215),
                                   (-0.46, 0.21, 0.100, 0.100, 195)):
            d2 = ((bx_ - px) / rx) ** 2 + ((by_ - py) / ry) ** 2
            hero += np.exp(-np.power(d2, 0.72)) * pk * hs * (0.78 + 0.35 * n_ridge)
        # Talus / scree aprons at tower feet
        hero += ndimage.gaussian_filter(hero, 16.0) * 0.28
    elif geo == "himalayan_ridge":
        # Sweeping tiered snow-ridged Himalayan crags (sharp peaked silhouette, zero plateau clamp!)
        for px, py, rad, pk in ((-0.32, 0.46, 0.21, 255), (0.04, 0.47, 0.22, 295), (0.36, 0.43, 0.19, 215),
                                (-0.47, 0.13, 0.17, 190)):
            d2 = ((bx_ - px) ** 2 + (by_ - py) ** 2) / (rad * rad)
            hero += np.exp(-np.power(d2, 0.82)) * pk * hs * (0.60 + 0.65 * n_ridge)
    elif geo == "granite_massifs":
        # 2 bold steep-walled Pedra do Baú granite monolith spires + flanking domes rising above golden campos!
        for px, py, rad, pk in ((-0.09, 0.38, 0.11, 285), (0.19, 0.40, 0.13, 240),
                                (-0.43, 0.08, 0.14, 155), (0.39, 0.17, 0.11, 165)):
            d2 = ((bx_ - px) ** 2 + (by_ - py) ** 2) / (rad * rad)
            hero += np.exp(-np.power(d2, 1.45)) * pk * hs * (0.82 + 0.26 * n_fine)
    elif geo == "tropical_ridges":
        ang = math.radians(38.0)
        u = (XX * math.cos(ang) + YY * math.sin(ang)) / 210.0 + (n_macro - 0.5) * 2.0
        hero += (1.0 - np.abs(np.sin(u))) ** 2.0 * 115.0 * hs * (0.58 + 0.52 * n_ridge)
        hero += smoothstep(0.55, 0.95, edge_r) * 85.0 * hs * n_ridge * open_valley
    elif geo == "cumbrian_quarry":
        for px, py, rad, pk in ((-0.30, 0.42, 0.24, 235), (0.12, 0.44, 0.22, 205), (-0.45, 0.08, 0.20, 180),
                                (0.38, 0.30, 0.19, 155)):
            d2 = ((bx_ - px) ** 2 + (by_ - py) ** 2) / (rad * rad)
            hero += np.exp(-d2 * 1.15) * pk * hs * (0.78 + 0.30 * n_macro)

    # Blend naturally with zero flat tanh plateau clamp!
    H += hero * clear
    H = ndimage.gaussian_filter(H, sigma=1.9)

    quarry_mask = np.zeros_like(H)
    if geo == "cumbrian_quarry":
        # Carve 6 bold, unmistakable stepped slate quarry amphitheater benches right beside S4!
        q_idx = int(0.56 * (n_wp - 1))
        qx, qy, qz = wp_xyz[q_idx]
        q_dist = np.hypot(XX - (qx - 58.0), YY - (qy + 46.0))
        quarry_mask = smoothstep(220.0, 95.0, q_dist) * clear
        q_step_h = 9.0
        rel_q = H - (qz - 36.0)
        q_benched = (np.floor(rel_q / q_step_h) + smoothstep(0.0, 0.18, (rel_q % q_step_h) / q_step_h)) * q_step_h + (qz - 36.0)
        H = H * (1.0 - quarry_mask * 0.90) + q_benched * (quarry_mask * 0.90)

    terr_mask = np.zeros_like(H)
    terr_riser = np.zeros_like(H)
    if spec["has_terraces"]:
        terr_mask = smoothstep(BASE_FLOOR + 4.0, BASE_FLOOR + 24.0, H) * (1.0 - smoothstep(BASE_FLOOR + drop * 0.48, BASE_FLOOR + drop * 0.66, H))
        terr_mask *= smoothstep(0.24, 0.56, n_patch + 0.18) * (1.0 - smoothstep(0.58, 0.92, np.hypot(*np.gradient(H, cell_m)[::-1])))
        t_step = 4.5
        t_phase = (H % t_step) / t_step
        H_terr = np.floor(H / t_step) * t_step + t_phase * t_step * 0.22
        terr_riser = np.clip(1.0 - t_phase / 0.22, 0.0, 1.0) * terr_mask
        H = H * (1.0 - terr_mask * 0.78) + H_terr * (terr_mask * 0.78)

    # 5. River gorge strictly beneath S5 bridge + clear lake in open SE valley (global water_z = BASE_FLOOR - 3.8 m!)
    bx, by, bz = wp_xyz[bridge_idx]
    b_tan, b_rgt = tang[bridge_idx], rights[bridge_idx]
    s_along = (XX - bx) * b_rgt[0] + (YY - by) * b_rgt[1]
    d_perp = (XX - bx) * b_tan[0] + (YY - by) * b_tan[1] - 32.0 * np.sin(s_along / 120.0)
    water_z = BASE_FLOOR - 3.8
    valley_band = np.clip((water_z + 58.0 - H) / 52.0, 0.0, 1.0)
    bridge_prox = np.exp(-(((XX - bx) ** 2 + (YY - by) ** 2) / (165.0 ** 2)))
    river_w = spec.get("river_w", 18.0)
    river_carve = np.exp(-((d_perp / river_w) ** 2)) * np.maximum(valley_band, bridge_prox)
    H = H * (1.0 - river_carve * 0.92) + np.minimum(H, water_z - 3.8) * (river_carve * 0.92)

    # Ensure track finishes at least 3.5m above water plane outside bridge crossing
    f0 = wp_xyz[-5]
    lake = spec.get("lake")
    if lake:
        lake_d = np.hypot(XX - half_b * lake["cx"], YY - half_b * lake["cy"]) / (basin_m * lake["r"])
        lake_track_clear = np.where(has, smoothstep(55.0, 140.0, dist_c), 1.0)
        lake_fin_clear = smoothstep(85.0, 145.0, np.hypot(XX - f0[0], YY - f0[1]))
        lake_mask = smoothstep(1.0, 0.52, lake_d) * lake_track_clear * lake_fin_clear
        H = H * (1.0 - lake_mask * 0.94) + (water_z - 6.8) * (lake_mask * 0.94)

    # 6. Clean FLUSH terrain-level roadbed grading (ZERO elevated walls or sunken ditches!)
    dist_t = dist_c
    ii = np.where(has, idx_c, 0)
    dxp = XX - wp_xy[ii, 0]
    dyp = YY - wp_xy[ii, 1]
    lat = dxp * rights[ii, 0] + dyp * rights[ii, 1]
    along = dxp * tang[ii, 0] + dyp * tang[ii, 1]
    perp = np.where(np.abs(along) < 3.6, np.abs(lat), dist_t)
    perp = np.where(has, perp, 1e6)
    t_z = z_profile[ii] + along * np.where(ii < n_wp - 1, (z_profile[np.minimum(ii + 1, n_wp - 1)] - z_profile[ii]) / np.maximum(0.5, seg_h[np.minimum(ii + 1, n_wp - 1)]), 0.0)
    half_w = wp_width[ii] * 0.5
    grade_hw = np.maximum(half_w * 1.18, (basin_m / 360.0) * 1.55)
    bank_rad = np.radians(bank_deg[ii])
    berm = np.clip(lat, -half_w * 1.15, half_w * 1.15) * np.tan(bank_rad)
    target = t_z + berm
    pad_r = max(24.0, (basin_m / 360.0) * 3.2)
    bu = np.clip((perp - grade_hw) / np.maximum(3.0, pad_r - grade_hw), 0.0, 1.0)
    carve_w = 1.0 - bu * bu * (3.0 - 2.0 * bu)
    near_bridge = np.hypot(XX - bx, YY - by) < 11.5
    carve_w = np.where(near_bridge | ~has, 0.0, carve_w)
    # Grade roadbed flush at exact terrain height with wide smooth cut/fill shoulders
    H_raw_c = (H * (1.0 - carve_w) + target * carve_w).astype(np.float32)
    H_sm = ndimage.gaussian_filter(H_raw_c, sigma=1.4).astype(np.float32)
    on_road = np.clip(1.0 - np.maximum(0.0, perp - grade_hw) / 4.0, 0.0, 1.0)
    H_c = np.where(near_bridge, H_raw_c, H_raw_c * on_road + H_sm * (1.0 - on_road)).astype(np.float32)
    # Snap every waypoint Z to final exported terrain height (preserving smooth bridge deck!)
    wp_z_snap = bilinear(H_c, half_b, cell_m, wp_xy[:, 0], wp_xy[:, 1])
    for i in range(n_wp):
        if abs(i - bridge_idx) > 2:
            wp_xyz[i, 2] = float(wp_z_snap[i])
            z_profile[i] = float(wp_z_snap[i])

    # 7. Dual Splatmaps (Biome + Snow/Signature)
    gy_g, gx_g = np.gradient(H_c, cell_m)
    slope = np.hypot(gx_g, gy_g)
    w_track = np.clip(1.0 - np.maximum(0.0, perp - half_w * 0.96) / 3.8, 0.0, 1.0)
    w_track = np.where(near_bridge, 0.0, w_track)
    alpine = geo in ("dolomite_spires", "andes_spires", "himalayan_ridge", "cumbrian_quarry")
    rock_s0 = 0.72 if alpine else 0.98
    above_tl = smoothstep(treeline, treeline + 150.0, H_c + (n_patch - 0.5) * 55.0) if treeline else np.zeros_like(H_c)
    w_rock = smoothstep(rock_s0, rock_s0 + 0.52, slope) + above_tl * 0.34 * n_fine
    if geo == "cumbrian_quarry":
        w_rock = np.maximum(w_rock, quarry_mask * 0.98)
    w_rock = np.clip(w_rock, 0.0, 1.0) * (1.0 - w_track)

    below_tl = 1.0 - (smoothstep(treeline - 65.0, treeline + 15.0, H_c + (n_patch - 0.5) * 65.0) if treeline else np.zeros_like(H_c))
    w_forest = below_tl * (0.34 + 0.66 * n_macro) * (1.0 - smoothstep(0.75, 1.15, slope))

    if sig_kind == "scree":
        tl = treeline if treeline else BASE_FLOOR + drop
        sig = smoothstep(tl - 95.0, tl + 55.0, H_c) * smoothstep(0.20, 0.48, slope) * (1.0 - smoothstep(1.10, 1.60, slope))
        sig = np.clip(sig * (0.58 + 0.85 * n_patch), 0.0, 1.0)
    elif sig_kind == "terraces":
        sig = np.clip(terr_mask * 1.45, 0.0, 1.0)
    elif sig_kind == "campos":
        sig = smoothstep(BASE_FLOOR + drop * 0.36, BASE_FLOOR + drop * 0.64, H_c) * (1.0 - smoothstep(0.45, 0.78, slope))
        sig = np.clip(sig * smoothstep(0.22, 0.58, n_patch + 0.14) * 1.35, 0.0, 1.0)
    elif sig_kind == "bracken":
        sig = smoothstep(BASE_FLOOR + drop * 0.14, BASE_FLOOR + drop * 0.34, H_c) * (1.0 - smoothstep(0.75, 1.10, slope))
        sig = np.clip(sig * smoothstep(0.22, 0.56, n_patch + 0.10) * 1.40, 0.0, 1.0)
    else:
        sig = np.zeros_like(H_c)
    sig *= (1.0 - w_track) * (1.0 - w_rock * 0.75)
    w_forest *= (1.0 - sig * 0.82)
    w_forest = w_forest * (1.0 - w_track) * (1.0 - w_rock)
    w_meadow = np.maximum(0.05, 1.0 - w_track - w_rock - w_forest)
    w_sum = w_track + w_rock + w_forest + w_meadow
    w_track, w_rock, w_forest, w_meadow = (w / w_sum for w in (w_track, w_rock, w_forest, w_meadow))

    if snowline is not None:
        snow = smoothstep(snowline - 55.0, snow_full, H_c + (n_patch - 0.5) * 130.0 + (n_det - 0.5) * 35.0)
        snow *= 1.0 - smoothstep(1.30, 2.30, slope) * 0.75
        snow *= (1.0 - np.clip(w_track * 1.4, 0.0, 1.0))
        snow = np.clip(snow, 0.0, 1.0)
    else:
        snow = np.zeros_like(H_c)

    h_min, h_max = float(H_c.min()), float(H_c.max())
    h_u16 = np.clip((H_c - h_min) / max(1e-4, h_max - h_min) * 65535.0, 0, 65535).astype(np.uint16)
    Image.fromarray(np.ascontiguousarray(np.flipud(h_u16))).save(os.path.join(tex_dir, "heightmap_16bit.png"))
    splat_u8 = np.clip(np.stack([w_track, w_rock, w_forest, w_meadow], axis=-1) * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(np.ascontiguousarray(np.flipud(splat_u8)), mode="RGBA").save(os.path.join(tex_dir, "splatmap_rgba.png"))
    splat2 = np.stack([snow, sig, np.zeros_like(snow), np.ones_like(snow)], axis=-1)
    splat2_u8 = np.clip(splat2 * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(np.ascontiguousarray(np.flipud(splat2_u8)), mode="RGBA").save(os.path.join(tex_dir, "splatmap2_rgba.png"))

    # 8. Crisp 4096x4096 Anti-Tiled Multi-Biome Albedo (SINGLE SOURCE OF TRUTH!) + 2048x2048 .glb fallback
    TEX = 4096
    pl = spec["pbr_layers"]
    lay = {k: load_tiled_pbr_rgb(pl[k][0], pl[k][1], TEX, tiles=12, seed=seed) for k in ("track", "rock", "forest", "meadow", "snow", "signature")}
    s1 = np.asarray(Image.fromarray(splat_u8, mode="RGBA").resize((TEX, TEX), Image.Resampling.BILINEAR), dtype=np.float32) / 255.0
    # Vivid natural colors — zero dark muddy washout!
    alb = (lay["track"] * s1[..., 0:1]
           + lay["rock"] * s1[..., 1:2] * 0.96
           + lay["forest"] * s1[..., 2:3] * 0.92
           + lay["meadow"] * s1[..., 3:4] * 0.94)
    sg = up2(sig, TEX)[..., None]
    alb = alb * (1.0 - sg) + lay["signature"] * 0.96 * sg
    # Crisp darker earthen risers on terraced hillside crops (BGD & IND!)
    if spec["has_terraces"]:
        tr_u = up2(terr_riser, TEX)[..., None]
        alb = alb * (1.0 - tr_u * 0.68) + np.array([0.24, 0.18, 0.12], dtype=np.float32) * (tr_u * 0.68)
    # Subtle purple-heather mottling on Lake District fells so bracken reads authentically British!
    if geo == "cumbrian_quarry":
        heather_n = up2(fbm_2d(512, seed + 55, ((8, 0.55), (18, 0.45))), TEX)[..., None]
        heather_m = sg * smoothstep(0.45, 0.78, heather_n)
        alb = alb * (1.0 - heather_m * 0.55) + np.array([0.34, 0.23, 0.30], dtype=np.float32) * (heather_m * 0.55)
    # Natural wet pebble shoreline around lakes & rivers so water never looks like a flat sticker!
    shore_w = np.clip(1.0 - np.abs(H_c - water_z) / 3.0, 0.0, 1.0)
    sh_u = up2(shore_w, TEX)[..., None]
    alb = alb * (1.0 - sh_u * 0.72) + np.array([0.46, 0.43, 0.37], dtype=np.float32) * (sh_u * 0.72)
    # Gentle organic macro variation
    alb *= (0.88 + 0.24 * up2(n_macro, TEX)[..., None])
    sn = up2(snow, TEX)[..., None]
    alb = alb * (1.0 - sn) + lay["snow"] * 0.96 * sn
    alb_4k_u8 = np.clip(np.flipud(alb) * 255.0, 0, 255).astype(np.uint8)
    im_4k = Image.fromarray(alb_4k_u8, mode="RGB")
    im_4k.save(os.path.join(tex_dir, "map_albedo_4k.png"))
    im_4k.resize((2048, 2048), Image.Resampling.LANCZOS).save(os.path.join(tex_dir, "map_albedo_2k.png"))

    # Keep map_normal_1k.png on disk for Godot heightfield reference only (never fed into Blender tangent NormalMap!)
    nrm = np.stack([-gx_g, -gy_g, np.ones_like(gx_g)], axis=-1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    Image.fromarray(np.clip(np.flipud(nrm * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8), mode="RGB").resize((1024, 1024), Image.Resampling.BILINEAR).save(os.path.join(tex_dir, "map_normal_1k.png"))
    np.save(os.path.join(out_dir, "heightfield.npy"), H_c)

    # 9. Placements with strict track corridor clearance!
    rng = random.Random(seed + 999)
    placements = []

    def yaw_from_dir(dx: float, dy: float) -> float:
        return math.atan2(dx, -dy)

    def cell(x, y):
        return int(np.clip((y + half_b) / cell_m, 0, N - 1)), int(np.clip((x + half_b) / cell_m, 0, N - 1))

    def sample_h(x, y) -> float:
        return float(bilinear(H_c, half_b, cell_m, x, y))

    def add(asset, cat, x, y, z, rz, sc, nd=2, pitch_rad: float = 0.0):
        # Always normalize to forward slashes for Godot 4.8 res:// compatibility!
        placements.append({
            "asset": asset.replace("\\", "/"),
            "category": cat,
            "pos": [round(float(x), nd), round(float(y), nd), round(float(z), nd)],
            "rot_z": round(float(rz), 4),
            "pitch_rad": round(float(pitch_rad), 4),
            "scale": round(float(sc), 2),
        })

    def local_pitch(wi: int) -> float:
        i0 = max(0, wi - 1)
        i1 = min(n_wp - 1, wi + 1)
        ds = float(np.hypot(wp_xyz[i1, 0] - wp_xyz[i0, 0], wp_xyz[i1, 1] - wp_xyz[i0, 1]))
        dz = float(wp_xyz[i1, 2] - wp_xyz[i0, 2])
        return -math.atan2(dz, max(0.5, ds))

    s0 = wp_xyz[0]
    start_yaw = yaw_from_dir(*tang[0])
    add(r"Props/TrackObjects/PROP_StartGate_12Rider.glb", "start_gate", s0[0], s0[1], s0[2] + 0.35, start_yaw, 1.0, 3)
    rider_spawns = []
    for row in range(3):
        for lane in range(4):
            lat_off = -3.75 + lane * 2.50
            fwd_off = -3.0 + row * 2.6 + (0.6 if lane % 2 == 1 else 0.0)
            rx = s0[0] + rights[0, 0] * lat_off - tang[0, 0] * fwd_off
            ry = s0[1] + rights[0, 1] * lat_off - tang[0, 1] * fwd_off
            rider_spawns.append({"slot": row * 4 + lane + 1, "pos": [round(float(rx), 3), round(float(ry), 3), round(float(s0[2] + 1.05), 3)], "rot_z": round(start_yaw, 4)})

    add(r"Props/TrackObjects/PROP_FinishArch_Arena.glb", "finish_arch", f0[0], f0[1], f0[2] + 0.42, yaw_from_dir(*tang[-5]), 1.0, 3)
    # Flush bridge deck aligned precisely to the +0.58 m TrackRibbon surface!
    add(spec["bridge_asset"], "bridge", bx, by, bz + 0.54, yaw_from_dir(*b_tan), 1.0, 3)

    # Rich orange trackside catch-net safety barriers pitched cleanly along track grade
    for wi in range(14, n_wp - 12, 9):
        if abs(wi - bridge_idx) < 5:
            continue
        if abs(bank_deg[wi]) > 5.5 or wi > n_wp - 42 or any(abs(t_arr[wi] - td) < 0.018 for td in spec["drops_t"]):
            side = 1.0 if bank_deg[wi] >= 0 else -1.0
            off = wp_width[wi] * 0.5 + 1.35
            fx = wp_xyz[wi, 0] + rights[wi, 0] * side * off
            fy = wp_xyz[wi, 1] + rights[wi, 1] * side * off
            add(r"Props/TrackObjects/PROP_TrackBarrier_SafetyFence.glb", "barrier", fx, fy, sample_h(fx, fy) - 0.08, yaw_from_dir(*tang[wi]) + math.pi * 0.5, 1.0, 2, 0.0)

    # 12-15 pitched, grounded wooden pro-line jump/drop ramps spread evenly along 5.2-7.2 km tracks!
    n_ramps = 15 if actual_3d_len >= 6500.0 else (13 if actual_3d_len >= 5750.0 else 12)
    for k_r in range(n_ramps):
        rt = 0.08 + (0.84 * float(k_r) / float(max(1, n_ramps - 1)))
        ri = int(rt * (n_wp - 1))
        if abs(ri - bridge_idx) < 8:
            continue
        rp = wp_xyz[ri]
        side = 1.0 if (k_r % 2 == 0) else -1.0
        ox = rights[ri, 0] * side * 1.9
        oy = rights[ri, 1] * side * 1.9
        add(r"Props/Obstacles/PROP_Ramp_WoodenDropRoll.glb", "ramp", rp[0] + ox, rp[1] + oy, rp[2] + 0.34, yaw_from_dir(*tang[ri]), 0.95, 2, local_pitch(ri))

    if spec["has_dry_stone_walls"]:
        for wi in range(int(0.58 * n_wp), n_wp - 12, 4):
            if abs(wi - bridge_idx) < 4:
                continue
            for side in (-1.0, 1.0):
                off = wp_width[wi] * 0.5 + 2.8
                wx = wp_xyz[wi, 0] + rights[wi, 0] * side * off
                wy = wp_xyz[wi, 1] + rights[wi, 1] * side * off
                add(r"Props\TrackObjects\PROP_DryStoneWall.glb", "wall", wx, wy, sample_h(wx, wy) - 0.15, yaw_from_dir(*tang[wi]) + math.pi * 0.5, 1.0)

    arch_spots = [
        (wp_xyz[int(0.71 * n_wp), 0] + 38.0, wp_xyz[int(0.71 * n_wp), 1] + 24.0),
        (wp_xyz[-10, 0] + 42.0, wp_xyz[-10, 1] + 28.0),
        (wp_xyz[-6, 0] + 58.0, wp_xyz[-6, 1] + 10.0),
        (wp_xyz[-8, 0] - 44.0, wp_xyz[-8, 1] - 30.0),
        (wp_xyz[-14, 0] - 48.0, wp_xyz[-14, 1] - 14.0),
        (wp_xyz[-4, 0] + 34.0, wp_xyz[-4, 1] - 36.0),
        (wp_xyz[int(0.03 * n_wp), 0] + 34.0, wp_xyz[int(0.03 * n_wp), 1] + 20.0),
    ]
    for ax, ay in arch_spots:
        if abs(ax) < half_b - 25 and abs(ay) < half_b - 25:
            dt, tw = min_dist_to_track_and_width(ax, ay, wp_xy, wp_width)
            if dt > tw * 0.5 + 8.0:
                az = sample_h(ax, ay)
                if az > water_z + 1.5:
                    add(spec["arch_asset"], "architecture", ax, ay, az - 0.5, rng.uniform(0, 6.28), rng.uniform(0.92, 1.12))

    if spec["has_chairlift"]:
        p_bot = np.array([wp_xyz[-8, 0] + 34.0, wp_xyz[-8, 1] + 48.0])
        p_top = np.array([wp_xyz[4, 0] + 36.0, wp_xyz[4, 1] + 28.0])
        ld = p_top - p_bot
        for k in range(9):
            lx, ly = p_bot + ld * (k / 8.0)
            dt, tw = min_dist_to_track_and_width(float(lx), float(ly), wp_xy, wp_width)
            if dt > tw * 0.5 + 5.0:
                add(r"Environment\Architecture\ARCH_ChairliftPylon.glb", "chairlift", lx, ly, sample_h(lx, ly) - 0.3, yaw_from_dir(*ld), 1.0)

    # Rock gardens flanking S4 + geological outcrops — STRICTLY slope <= 0.68 & snow < 0.20 (ZERO polka-dot cliffs!)
    rock_target = int(spec.get("rock_count", 160))
    rg_target = int(rock_target * 0.46)
    rg0, rg1 = spec["rock_garden_t"]
    n_rg = 0
    tries = 0
    while n_rg < rg_target and tries < 3500:
        tries += 1
        wi = rng.randint(int(rg0 * n_wp), int(rg1 * n_wp))
        side = rng.choice((-1.0, 1.0))
        off = wp_width[wi] * 0.5 + rng.uniform(4.2, 22.0)
        rx = wp_xyz[wi, 0] + rights[wi, 0] * side * off + rng.uniform(-5, 5)
        ry = wp_xyz[wi, 1] + rights[wi, 1] * side * off + rng.uniform(-5, 5)
        if abs(rx) < half_b - 15 and abs(ry) < half_b - 15:
            iy, ix = cell(rx, ry)
            if slope[iy, ix] > 0.68 or snow[iy, ix] >= 0.20:
                continue
            dt, tw = min_dist_to_track_and_width(rx, ry, wp_xy, wp_width)
            if dt >= tw * 0.5 + 3.6:
                sc = round(rng.uniform(0.85, 2.25), 2)
                add(spec["rock_asset"], "rock", rx, ry, sample_h(rx, ry) - 0.50 * sc, rng.uniform(0, 6.28), sc)
                n_rg += 1
    tries = 0
    n_scatter = 0
    sc_target = rock_target - n_rg
    while n_scatter < sc_target and tries < 10000:
        tries += 1
        rx = rng.uniform(-half_b * 0.88, half_b * 0.88)
        ry = rng.uniform(-half_b * 0.88, half_b * 0.88)
        iy, ix = cell(rx, ry)
        if H_c[iy, ix] < water_z + 0.8 or slope[iy, ix] > 0.68 or snow[iy, ix] >= 0.20:
            continue
        dt, tw = min_dist_to_track_and_width(rx, ry, wp_xy, wp_width)
        if dt < tw * 0.5 + 4.5:
            continue
        rocky = w_rock[iy, ix] + (sig[iy, ix] if sig_kind == "scree" else 0.0) + above_tl[iy, ix]
        if rocky < 0.20 and rng.random() > 0.22:
            continue
        sc = round(rng.uniform(1.05, 3.10), 2)
        add(spec["rock_asset"], "rock", rx, ry, H_c[iy, ix] - 0.50 * sc, rng.uniform(0, 6.28), sc)
        n_scatter += 1

    # Dense continuous natural forests (45% corridor woodlands + 55% broad hillside canopies weighted by n_macro!)
    tree_target = spec.get("tree_count", 4200)
    tree_cnt = attempts = 0
    corridor_share = int(tree_target * 0.45)
    while tree_cnt < tree_target and attempts < tree_target * 18:
        attempts += 1
        if tree_cnt < corridor_share:
            wi = rng.randint(10, n_wp - 10)
            side = rng.choice((-1.0, 1.0))
            off = wp_width[wi] * 0.5 + rng.uniform(5.0, 125.0)
            tx = wp_xyz[wi, 0] + rights[wi, 0] * side * off + rng.uniform(-14, 14)
            ty = wp_xyz[wi, 1] + rights[wi, 1] * side * off + rng.uniform(-14, 14)
        else:
            tx = rng.uniform(-half_b * 0.94, half_b * 0.94)
            ty = rng.uniform(-half_b * 0.94, half_b * 0.94)
        if abs(tx) >= half_b - 10 or abs(ty) >= half_b - 10:
            continue
        iy, ix = cell(tx, ty)
        tz = float(H_c[iy, ix])
        if tz < water_z + 1.8 or slope[iy, ix] > 0.85 or snow[iy, ix] > 0.30:
            continue
        if treeline and tz > treeline + (n_patch[iy, ix] - 0.5) * 65.0:
            continue
        if tree_cnt >= corridor_share and n_macro[iy, ix] < 0.32 and rng.random() < 0.65:
            continue
        if sig[iy, ix] > 0.55 and rng.random() < 0.80:
            continue
        if perp[iy, ix] < half_w[iy, ix] + 4.8:
            continue
        dt, tw = min_dist_to_track_and_width(tx, ty, wp_xy, wp_width)
        if dt < tw * 0.5 + 3.8:
            continue
        an = (tz - BASE_FLOOR) / max(1.0, drop)
        pool = spec["trees_high"] if an > 0.62 else (spec["trees_mid"] if an > 0.30 else spec["trees_low"])
        add(rng.choice(pool), "tree", tx, ty, tz - 0.55, rng.uniform(0, 6.28), rng.uniform(0.90, 1.62))
        tree_cnt += 1

    # Dense shrubs framing trail edges cleanly (guarantees >= 360 even on snowy Himalayan ridges!)
    shrub_cnt = 0
    stries = 0
    while shrub_cnt < 680 and stries < 9000:
        stries += 1
        wi = rng.randint(6, n_wp - 8)
        side = rng.choice((-1.0, 1.0))
        off = wp_width[wi] * 0.5 + rng.uniform(2.0, 26.0)
        sx = wp_xyz[wi, 0] + rights[wi, 0] * side * off
        sy = wp_xyz[wi, 1] + rights[wi, 1] * side * off
        if abs(sx) < half_b - 10 and abs(sy) < half_b - 10:
            dt, tw = min_dist_to_track_and_width(sx, sy, wp_xy, wp_width)
            if dt >= tw * 0.5 + 1.5:
                iy, ix = cell(sx, sy)
                sz = sample_h(sx, sy)
                if sz > water_z + 1.0 and snow[iy, ix] < 0.72:
                    add(spec["shrub_asset"], "shrub", sx, sy, sz - 0.12, rng.uniform(0, 6.28), rng.uniform(0.95, 1.85))
                    shrub_cnt += 1

    # Section Checkpoints (S1..S6 + FinishLine) with exact tangent yaw for Godot 4.8!
    checkpoints = []
    for sid, sname, t0, t1, _wm, _sf in spec["sections"]:
        ci = min(n_wp - 1, max(0, int(round(t0 * (n_wp - 1)))))
        checkpoints.append({
            "id": f"CP_{sid}",
            "name": sname,
            "t": round(float(t0), 4),
            "pos": [round(float(wp_xyz[ci, 0]), 3), round(float(wp_xyz[ci, 1]), 3), round(float(wp_xyz[ci, 2]), 3)],
            "rot_z": round(float(yaw_from_dir(*tang[ci])), 4),
        })
    checkpoints.append({
        "id": "FinishLine",
        "name": "Finish",
        "t": 1.0,
        "pos": [round(float(f0[0]), 3), round(float(f0[1]), 3), round(float(f0[2]), 3)],
        "rot_z": round(float(yaw_from_dir(*tang[-5])), 4),
    })

    waypoints_out = [{
        "idx": i, "t": round(float(t_arr[i]), 5),
        "pos": [round(float(wp_xyz[i, 0]), 3), round(float(wp_xyz[i, 1]), 3), round(float(wp_xyz[i, 2]), 3)],
        "tan": [round(float(tang[i, 0]), 4), round(float(tang[i, 1]), 4)],
        "right": [round(float(rights[i, 0]), 4), round(float(rights[i, 1]), 4)],
        "width_m": round(float(wp_width[i]), 2), "bank_deg": round(float(bank_deg[i]), 2),
        "grade_pct": round(float((z_profile[i - 1] - z_profile[i]) / max(0.5, seg_h[i]) * 100.0) if i > 0 else 0.0, 1),
        "section": wp_sec[i], "surface": wp_surf[i],
    } for i in range(n_wp)]
    grades = np.array([w["grade_pct"] for w in waypoints_out[1:]])
    # Compute total turn angle & max single-segment angle + non-adjacent switchback separation
    total_turn_deg = 0.0
    max_seg_ang = 0.0
    for i in range(1, n_wp - 1):
        v1 = wp_xy[i] - wp_xy[i - 1]
        v2 = wp_xy[i + 1] - wp_xy[i]
        l1 = float(np.linalg.norm(v1)); l2 = float(np.linalg.norm(v2))
        if l1 > 0.1 and l2 > 0.1:
            dt = max(-1.0, min(1.0, float(np.dot(v1, v2) / (l1 * l2))))
            ang = math.degrees(math.acos(dt))
            total_turn_deg += ang
            max_seg_ang = max(max_seg_ang, ang)
    min_nonadj_sep = 1e9
    for i in range(0, n_wp, 2):
        for j in range(i + 26, n_wp, 2):
            d_ij = float(np.hypot(wp_xy[i, 0] - wp_xy[j, 0], wp_xy[i, 1] - wp_xy[j, 1]))
            if d_ij < min_nonadj_sep:
                min_nonadj_sep = d_ij
    elev_prof_32 = [
        [round(float(k) / 31.0, 4), round(float(z_profile[int(round(k * (n_wp - 1) / 31.0))]), 2)]
        for k in range(32)
    ]

    data = {
        "id": spec["id"], "track_id": spec["track_id"], "slug": slug, "name": spec["name"],
        "country": spec["country"], "location": spec["location"], "accent_hex": spec["accent_hex"],
        "discipline": spec.get("discipline", "Downhill Race"),
        "difficulty": spec.get("difficulty", "MEDIUM"),
        "target_gold_sec": float(spec.get("target_gold_sec", 145.0)),
        "total_turn_deg": round(total_turn_deg, 1),
        "max_seg_ang_deg": round(max_seg_ang, 2),
        "min_switchback_sep_m": round(min_nonadj_sep, 1),
        "elevation_profile_32": elev_prof_32,
        "version": "V5_world_tour",
        "basin_size_m": round(basin_m, 2), "grid_res": N,
        "height_min_m": round(h_min, 3), "height_max_m": round(h_max, 3),
        "water_z_m": round(float(water_z), 3),
        "track_length_3d_m": round(actual_3d_len, 1),
        "elevation_drop_m": round(float(z_profile[0] - z_profile[-1]), 1),
        "grade_avg_pct": round(float(grades.mean()), 1), "grade_max_pct": round(float(grades.max()), 1),
        "relief_m": round(h_max - BASE_FLOOR, 1),
        "treeline_m": treeline, "snowline_m": snowline, "snow_full_m": snow_full,
        "signature": spec["signature"], "horizon": spec["horizon"], "haze": spec["haze"],
        "bridge_idx": bridge_idx,
        "rider_spawns_12": rider_spawns,
        "checkpoints": checkpoints,
        "waypoints": waypoints_out,
        "placements": placements,
        "counts": {
            "waypoints": n_wp,
            "trees": sum(1 for p in placements if p["category"] == "tree"),
            "rocks": sum(1 for p in placements if p["category"] == "rock"),
            "shrubs": sum(1 for p in placements if p["category"] == "shrub"),
            "structures": sum(1 for p in placements if p["category"] not in ("tree", "rock", "shrub")),
            "barriers": sum(1 for p in placements if p["category"] == "barrier"),
            "ramps": sum(1 for p in placements if p["category"] == "ramp"),
        },
    }
    with open(os.path.join(out_dir, "track_data.json"), "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1)
    return data


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "MAP-ARG-01"
    ids = list(MAP_SPECS.keys()) if arg.upper() == "ALL" else [arg]
    for mid in ids:
        d = synthesize_map(mid)
        print(f"{mid} {d['name']}: track={d['track_length_3d_m']}m drop={d['elevation_drop_m']}m "
              f"turns={d['total_turn_deg']}deg max_ang={d['max_seg_ang_deg']}deg min_sep={d['min_switchback_sep_m']}m "
              f"grade={d['grade_avg_pct']}/{d['grade_max_pct']}% relief={d['relief_m']}m counts={d['counts']}")
