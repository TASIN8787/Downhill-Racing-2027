# Asset Registry — Downhill Racing 2027

**Engine Target:** Godot 4.8 (`glTF 2.0 Binary / .glb`, `1 unit = 1.0 m`, `+Y` up, `-Z` forward, grounded at `Y = 0.000 m`, centered at `X = 0.000 m`)  
**3D Pipeline:** Blender 5.3.1 (MPFB2 sculpted human anatomy + CC0 MakeHuman assets + Blender Cloth Simulation + AmbientCG 2K PBR normals + 1K Cycles Albedo/AO texture baking + glTF-native `Principled BSDF`)  
**Rigging Contract:** Shared 53-bone MPFB2 `game_engine` humanoid skeleton, `<= 4` normalized bone weights per vertex, zero residual shape keys, exported in clean neutral A-pose (`export_animations=False`) ready for Stage 3 bike-mounted animation & Godot `SkeletonProfileHumanoid` retargeting.

---

## Stage 1 — Downhill Racers (6/6 Complete & Verified)

| ID | Name | Country | Gender | Height (+Y) | LOD0 Tris | Bones | Max Weights | PBR Mats / Maps | GLB Size | Godot 4.8 Headless Import | Status |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `CHAR-001` | **Pessi Penlassino** | Argentina | Female (Braid) | `1.719 m` | `66,316` | `53` | `4` | `15` / `16` | `10.47 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `CHAR-002` | **Shahi Padnan** | Bangladesh | Male | `1.791 m` | `61,332` | `53` | `4` | `15` / `16` | `9.93 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `CHAR-003` | **Tassi Junior** | Brazil | Male | `1.766 m` | `61,324` | `53` | `4` | `15` / `16` | `9.98 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `CHAR-004` | **Samira Samiri** | India | Female (Braid) | `1.699 m` | `66,312` | `53` | `4` | `15` / `16` | `10.59 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `CHAR-005` | **Anito Papareo** | Italy | Male | `1.801 m` | `61,320` | `53` | `4` | `14` / `15` | `9.42 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `CHAR-006` | **Rijlo Puff** | England | Male | `1.819 m` | `61,320` | `53` | `4` | `14` / `15` | `9.84 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |

**Total Roster Footprint:** `60.23 MB` across all 6 `.glb` files (average `62,987` tris/racer).  
**Combined Roster Showcase:** `Assets/Characters/ROSTER_ALL_6_LINEUP.png`

### Per-Character File Structure

Each character folder under `Assets/Characters/<slug>/` contains:
- `<slug>.blend` — Source Blender 5.3.1 project with packed textures and full 53-bone rig
- `<slug>.glb` — Godot 4.8 verified glTF 2.0 binary export (JPEG albedo + lossless alpha PNG maps)
- `textures/*.png` — Baked 1K jersey, trouser, and helmet Albedo+AO maps plus color-matched MPFB2 skin, eye, brow, lash, hair, and sneaker maps
- `renders/*.png` — 5 Cycles studio QA renders (`hero_34`, `side_34`, `rear_34`, `helmet_closeup`, `riding_pose_check`)
- `review_sheet.png` — Composed single-character QA contact sheet with automated verification readout
- `asset_manifest.json` & `verification_report.json` — Machine-readable dimensions, triangle/bone counts, and Godot import check logs

### Stage 3 Animation & Retargeting Preparation Notes
- All 6 riders share the exact same 53-bone `game_engine` bone hierarchy (`root`, `pelvis`, `spine_01`–`spine_03`, `neck_01`, `head`, `clavicle_l/r`, `upperarm_l/r`, `lowerarm_l/r`, `hand_l/r` + 15 finger bones/hand, `thigh_l/r`, `calf_l/r`, `foot_l/r`, `ball_l/r`).
- In Godot 4.8, configure `BoneMap` -> `SkeletonProfileHumanoid` once and save as a reusable `.tres` profile so a single animation library (pedaling, attack crouch, braking, leaning, jumping, landing, crashing) drives all 6 racers cleanly.
- Every character's crouch deformation was verified in `renders/riding_pose_check.png` with zero armor detachment or shoulder/knee tearing.
- For Intel Iris Xe integrated GPU performance in 12-racer races, optional LOD1 (`~18k` tris) and LOD2 (`~7k` tris) meshes can be generated directly from the preserved `.blend` source files when integrating into the Godot scene.

---

## Stage 2 — Downhill Mountain Bicycles (6/6 Complete & Verified)

**Vehicle Rigging Contract:** Shared 11-bone articulated DH vehicle armature (`root`, `frame`, `fork_steer`, `fork_lower`, `wheel_front`, `swingarm`, `rocker_link`, `wheel_rear`, `crankset`, `pedal_l`, `pedal_r`), exact `63.0°` slack DH steering axis, `1.280 m` wheelbase (`1.999 m` overall length × `1.086 m` height × `0.814 m` 800 mm carbon bar width), grounded at `Y = +0.0000 m`, exported in glTF 2.0 Binary (`.glb`) with exact Stage 3 rider contact sockets (`grip_l`, `grip_r`, `pedal_l`, `pedal_r`, `saddle_top`, `bb_center`, `front_axle`, `rear_axle`) saved in each bike's `asset_manifest.json`.

| ID | Paired Rider | Country / Code | Signature Spec | Dimensions (`L × H × W`) | LOD0 Tris | Bones / Max Wts | PBR Mats / Maps | GLB Size | Godot 4.8 Headless Import | Status |
|---|---|---|---|---|---:|---:|---:|---:|---|---|
| `BIKE-001` | **Pessi Penlassino** (`CHAR-001`) | Argentina (`ARG 01`) | Gloss White Carbon · Sky Blue Coil & Stripes | `1.999 × 1.086 × 0.814 m` | `72,492` | `11` / `1` | `13` / `7` | `10.27 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `BIKE-002` | **Shahi Padnan** (`CHAR-002`) | Bangladesh (`BGD 02`) | Deep Satin Green · Crimson Red Coil & Carbon Rear | `1.999 × 1.086 × 0.814 m` | `72,492` | `11` / `1` | `13` / `7` | `10.24 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `BIKE-003` | **Tassi Junior** (`CHAR-003`) | Brazil (`BRA 03`) | Deep Gloss Blue & Painted Fork · Solar Yellow Coil | `1.999 × 1.086 × 0.814 m` | `72,492` | `11` / `1` | `13` / `7` | `10.27 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `BIKE-004` | **Samira Samiri** (`CHAR-004`) | India (`IND 04`) | Gloss Pearl White & Fork · Saffron Orange Coil & Green Trim | `1.999 × 1.086 × 0.814 m` | `72,492` | `11` / `1` | `13` / `7` | `10.29 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `BIKE-005` | **Anito Papareo** (`CHAR-005`) | Italy (`ITA 05`) | Matte Raw Carbon · CNC Silver Rocker · Matte Black Coil & Green Dials | `1.999 × 1.086 × 0.814 m` | `72,492` | `11` / `1` | `13` / `7` | `10.23 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |
| `BIKE-006` | **Rijlo Puff** (`CHAR-006`) | England (`ENG 06`) | High-Gloss White Carbon · Crimson Red Lower Fork & Coil | `1.999 × 1.086 × 0.814 m` | `72,492` | `11` / `1` | `13` / `7` | `10.27 MB` | `rc=0, errs=0` (**10/10 PASS**) | Ready |

**Total Bike Fleet Footprint:** `61.57 MB` across all 6 `.glb` files (`72,492` tris/bike).  
**Combined Fleet Showcase:** `Assets/Vehicles/BIKE_ROSTER_ALL_6_LINEUP.png`

### Per-Bike File Structure

Each bike folder under `Assets/Vehicles/<slug>/` contains:
- `<slug>.blend` — Source Blender 5.3.1 project with packed 2K textures and 11-bone vehicle rig
- `<slug>.glb` — Godot 4.8 verified glTF 2.0 binary export
- `textures/*.png` — 2× supersampled isotropic `2048×2048` dual-sided frame/fork/stay livery map + `1024×1024` radial `"DOWNHILL DH"` tire & rim decal map
- `renders/*.png` — 7 studio Cycles QA views (`hero_34`, `drive_side_ortho`, `nondrive_side_ortho`, `front_34`, `cockpit_closeup`, `suspension_closeup`, `drivetrain_closeup`)
- `review_sheet.png` — Composed multi-view QA contact sheet with automated verification readout
- `asset_manifest.json` & `verification_report.json` — Exact dimensions, Stage 3 rider contact sockets, and Godot 4.8 import logs

---

## Stage 3 — Reusable 3D Environment Assets & 6 Full-Scale Downhill Maps (Complete & Verified)

**World Environment Contract:** Neutral daytime diffuse PBR (`WEATHER = NULL`, `TIME_OF_DAY = NULL`, zero baked rain/snow/night lighting) engineered for Godot 4.8 (`glTF 2.0 Binary / .glb`, `1 unit = 1.0 m`, `+Y` up, `-Z` forward) and Intel Iris Xe integrated GPU budgets (`MultiMeshInstance3D` vegetation/rock/prop scattering + lightweight `~5.7 MB` terrain/track/horizon `.glb` + 16-bit heightmap + RGBA biome splatmap + `track_data.json` waypoint spline & 12-rider staggered start grid).

### 3A. Reusable 3D Environment, Vegetation, Rock, Bridge, Prop & Architecture Library (34/34 Verified)

**Combined Catalog Showcases:**
- `Assets/Environment/VEGETATION_ROCKS_CATALOG.png` (20 vegetation & rock assets)
- `Assets/Props/PROPS_ARCH_CATALOG.png` (14 race props, bridges & regional buildings)

**Total 34-Asset Library Footprint:** `91.07 MB` across 34 `.glb` files, verified in Godot 4.8 headless import (`34/34`, `rc=0, errs=0`).

| Category | Folder | Count | Assets | GLB Footprint | Godot 4.8 Import |
|---|---|---:|---|---:|---|
| **Trees (13 species)** | `Assets/Environment/Vegetation/` | `13` | `ENV_Tree_LengaBeech`, `CoihueConifer`, `TropicalBroadleaf`, `BambooGrove`, `TreeFern`, `BananaPlant`, `AraucariaPine`, `DeodarCedar`, `BluePine`, `AlpineLarch`, `NorwaySpruce`, `SessileOak`, `SilverBirch` | `36.65 MB` | `13/13` (`rc=0, errs=0`) |
| **Shrubs & Ground Flora** | `Assets/Environment/Vegetation/` | `3` | `ENV_Flora_Rhododendron`, `ENV_Flora_HeatherBracken`, `ENV_Flora_TussockGrass` | `0.46 MB` | `3/3` (`rc=0, errs=0`) |
| **Geological Rock Families** | `Assets/Environment/Rocks/` | `4` | `ENV_Rock_GraniteBoulder`, `ENV_Rock_SedimentaryOutcrop`, `ENV_Rock_DolomiteLimestone`, `ENV_Rock_LakeSlateSlab` | `11.89 MB` | `4/4` (`rc=0, errs=0`) |
| **Track Structures & Props** | `Assets/Props/TrackObjects/` | `4` | `PROP_StartGate_12Rider` (`12×12 m` 4-lane start deck), `PROP_FinishArch_Arena`, `PROP_TrackBarrier_SafetyFence`, `PROP_DryStoneWall` | `4.84 MB` | `4/4` (`rc=0, errs=0`) |
| **Bridges & River Crossings** | `Assets/Props/Bridges/` | `3` | `PROP_Bridge_TimberMTB`, `PROP_Bridge_BambooSuspension`, `PROP_Bridge_StonePackhorse` | `11.47 MB` | `3/3` (`rc=0, errs=0`) |
| **Track Obstacles & Jumps** | `Assets/Props/Obstacles/` | `1` | `PROP_Ramp_WoodenDropRoll` | `1.10 MB` | `1/1` (`rc=0, errs=0`) |
| **Regional Landmark Buildings** | `Assets/Environment/Architecture/` | `6` | `ARCH_ChairliftPylon`, `ARCH_AlpineRefugio`, `ARCH_HillsideStiltHouse`, `ARCH_BrazilChaletSitio`, `ARCH_HimachaliKathKuni`, `ARCH_CumbrianSlateCottage` | `24.50 MB` | `6/6` (`rc=0, errs=0`) |

### 3B. Full-Scale Downhill Maps & Racetracks — V4 "Downhill Domination" Master (6/6 Complete & Verified)

**Inspiration Bible:** *Downhill Domination* (Incognito, PS2 2003) — unclipped razor-peaked summit-to-valley expeditions (`460–620 m` drops, `766.2–1,394.0 m` in-basin peaks, up to `49.8%` rideable steep chutes, zero uphill climbs, wide `5.4–13.8 m` banked gritty dual-rut tracks, slope-masked boulder scatter with zero cliff polka-dots, `4,100–4,800` trees/map, pitched ramps with earthen aprons, oriented spawn/checkpoint `Transform3D` yaw in `.tscn`, forward-slash `track_data.json` paths, `33–44` safety fences/map).  
**Shared Godot 4.8 Terrain Shader:** `Assets/Maps/terrain_splat_v2.gdshader` (dual splatmaps `splatmap_rgba.png` + `splatmap2_rgba.png`, pure tangent-space detail normals only, `WEATHER = NULL`, `TIME_OF_DAY = NULL`, runtime `snow_override` & `wetness` uniforms).  
**Combined 6-Map Master Showcase:** `Assets/Maps/MAPS_ALL_6_SHOWCASE.png`  
**84-Test Audit Suite:** `Assets/Maps/AUDIT_84_REPORT.md` / `Assets/Maps/AUDIT_84_REPORT.json` (`84/84 PASS`)

| Map / Track ID | Name | Version | Track (3D) | Drop / Peaks | Max Chute | Tris | World Instances (`track_data.json`) | GLB Size | Godot 4.8 & Audit |
|---|---|---|---:|---:|---:|---:|---|---:|---|
| `MAP-ARG-01` / `TRK-ARG-01` | **Condor Ridge Descent** (Patagonia, Argentina) | `V4_downhill_domination` | `2,281.8 m` | `560 m` / `1,394.0 m` | `48.5%` | `155,552` | `5,129` (`4,400` trees, `155` rocks, `509` shrubs, `65` struct, `44` fences, `6` ramps) | `7.25 MB` | `rc=0, errs=0` (**12/12 PASS**) |
| `MAP-BGD-02` / `TRK-BGD-02` | **Sangu Ridge Run** (Bandarban, Bangladesh) | `V4_downhill_domination` | `2,171.8 m` | `460 m` / `766.2 m` | `47.9%` | `155,552` | `5,493` (`4,800` trees, `145` rocks, `495` shrubs, `53` struct, `38` fences, `6` ramps) | `7.17 MB` | `rc=0, errs=0` (**12/12 PASS**) |
| `MAP-BRA-03` / `TRK-BRA-03` | **Araucaria Rush** (Campos do Jordão, Brazil) | `V4_downhill_domination` | `2,227.4 m` | `500 m` / `938.1 m` | `48.1%` | `155,552` | `5,321` (`4,600` trees, `165` rocks, `503` shrubs, `53` struct, `37` fences, `6` ramps) | `7.41 MB` | `rc=0, errs=0` (**12/12 PASS**) |
| `MAP-IND-04` / `TRK-IND-04` | **Deodar Descent** (Manali, Kullu Valley, India) | `V4_downhill_domination` | `2,290.5 m` | `620 m` / `1,350.8 m` | `49.8%` | `155,552` | `5,161` (`4,500` trees, `150` rocks, `462` shrubs, `49` struct, `33` fences, `6` ramps) | `7.94 MB` | `rc=0, errs=0` (**12/12 PASS**) |
| `MAP-ITA-05` / `TRK-ITA-05` | **Pale Spire Downhill** (Dolomites, Val di Sole, Italy) | `V4_downhill_domination` | `2,235.4 m` | `590 m` / `1,384.5 m` | `48.4%` | `155,552` | `5,044` (`4,300` trees, `185` rocks, `499` shrubs, `60` struct, `38` fences, `6` ramps) | `7.35 MB` | `rc=0, errs=0` (**12/12 PASS**) |
| `MAP-ENG-06` / `TRK-ENG-06` | **Slate & Fell** (Grizedale, Lake District, England) | `V4_downhill_domination` | `2,224.4 m` | `470 m` / `809.4 m` | `48.1%` | `155,552` | `4,929` (`4,100` trees, `175` rocks, `518` shrubs, `136` struct, `36` fences, `6` ramps) | `8.03 MB` | `rc=0, errs=0` (**12/12 PASS**) |

**Total 6-Map Terrain+Track Footprint:** `45.15 MB` across 6 `.glb` files (`31,077` total ecological/structural placements across all 6 maps, `440` spline waypoints + `12`-rider staggered start grid + `7` checkpoints `CP_S1..CP_S6` + `FinishLine` per track).

### Per-Map File Structure

Each map folder under `Assets/Maps/<slug>/` contains:
- `<slug>.blend` — Complete populated Blender 5.3.1 scene (4K anti-tiled albedo, pure tangent-space `NormalGL`, wind-rippled water, procedural center tire-rut racing line, craggy snow-crowned 5.9 km horizon ring, and `3,700–4,200+` linked instances)
- `<slug>_terrain_and_track.glb` — Lightweight Godot 4.8 binary export (`7.17–8.40 MB`, `149,792` tris: `256×256` terrain + banked track ribbon + valley water plane + horizon mountain ring)
- `<slug>.tscn` — Ready-to-open Godot 4.8 scene with neutral `ProceduralSkyMaterial` (`WEATHER = NULL`, `TIME_OF_DAY = NULL`), sunlit `DirectionalLight3D`, `StartGridSpawns_12`, and `SectionCheckpoints` (`CP_S1..CP_S6` + `FinishLine`)
- `track_data.json` — Machine-readable `440`-point 3D spline (position, width, banking, grade %, surface type), 12-rider staggered start grid, 7 checkpoints, and exact transforms for all `3,700–4,200+` `MultiMeshInstance3D` / prop spawns
- `heightfield.npy` + `textures/` (`heightmap_16bit.png`, `splatmap_rgba.png`, `splatmap2_rgba.png`, `map_albedo_4k.png`, `map_albedo_2k.png`, `map_normal_1k.png`)
- `renders/` (`hero_overview.png`, `topdown_map.png`, `ground_level_rider_cam.png`, `summit_drop_view.png`) + `review_sheet.png` + `asset_manifest.json` + `verification_report.json`

---

## V2 Upgrade & Unified Godot 4.8 Game Package (Complete & Verified — 83/83 Audit PASS)

**Unified Package Root:** `C:\Antigravity\Downhill Racing 2027\GodotProject\` (OpenGL 3.3 Compatibility + Jolt Physics 3D + automatic Forward+ `FogVolume` upgrade)  
**Audit Report:** `GodotProject/PACKAGE_AUDIT_REPORT.md` (`83/83 PASS`)  
**Live GPU Showcase:** `GodotProject/qa_renders/GODOT_PACKAGE_SHOWCASE.png`

### V2 Characters (`CHAR-001`–`CHAR-006`, 12/12 PASS Each — 2K Liveries, Brushed Metal Hardware, Iridescent Goggles, Real Roughness Maps + LOD1/LOD2)

| ID | Name | Height | LOD0 Tris | LOD1 Tris | LOD2 Tris | Bones | LOD0 GLB | Verify |
|---|---|---:|---:|---:|---:|---:|---:|---|
| `CHAR-001` | Pessi Penlassino | `1.719 m` | `66,816` | `20,835` | `7,587` | `53` | `19.05 MB` | **12/12 PASS** |
| `CHAR-002` | Shahi Padnan | `1.791 m` | `61,832` | `19,298` | `7,074` | `53` | `18.43 MB` | **12/12 PASS** |
| `CHAR-003` | Tassi Junior | `1.766 m` | `61,824` | `19,288` | `7,091` | `53` | `18.62 MB` | **12/12 PASS** |
| `CHAR-004` | Samira Samiri | `1.699 m` | `66,810` | `20,831` | `7,585` | `53` | `19.45 MB` | **12/12 PASS** |
| `CHAR-005` | Anito Papareo | `1.801 m` | `61,820` | `19,283` | `7,051` | `53` | `17.84 MB` | **12/12 PASS** |
| `CHAR-006` | Rijlo Puff | `1.819 m` | `61,820` | `19,285` | `7,011` | `53` | `18.67 MB` | **12/12 PASS** |

### V2 Pro DH Race Bikes (`BIKE-001`–`BIKE-006`, 12/12 PASS Each — Twill Carbon, Brushed Metals, Carbon Mud Guards, Caliper Hardware + LOD1/LOD2)

| ID | Rider | LOD0 Tris | LOD1 Tris | LOD2 Tris | Bones | Mats / Maps | LOD0 / LOD1 / LOD2 MB | Verify |
|---|---|---:|---:|---:|---:|---:|---:|---|
| `BIKE-001` | Pessi Penlassino (`ARG 01`) | `73,500` | `23,256` | `5,474` | `11` | `13 / 24` | `15.87 / 8.49 / 5.13` | **12/12 PASS** |
| `BIKE-002` | Shahi Padnan (`BGD 02`) | `73,500` | `23,256` | `5,474` | `11` | `13 / 24` | `16.33 / 8.81 / 5.38` | **12/12 PASS** |
| `BIKE-003` | Tassi Junior (`BRA 03`) | `73,500` | `23,256` | `5,474` | `11` | `13 / 24` | `16.37 / 8.84 / 5.40` | **12/12 PASS** |
| `BIKE-004` | Samira Samiri (`IND 04`) | `73,500` | `23,256` | `5,474` | `11` | `13 / 24` | `15.78 / 8.43 / 5.08` | **12/12 PASS** |
| `BIKE-005` | Anito Papareo (`ITA 05`) | `73,500` | `23,256` | `5,474` | `11` | `13 / 24` | `16.33 / 8.82 / 5.39` | **12/12 PASS** |
| `BIKE-006` | Rijlo Puff (`ENG 06`) | `73,500` | `23,256` | `5,474` | `11` | `13 / 24` | `15.75 / 8.41 / 5.07` | **12/12 PASS** |

---

## Stage 4 — Riding Animations & Rider-Bike Integration (Pending)

- Reference folder: `Assets/Character and bike interaction sheet/`
- Shared humanoid animation set retargeted across all 6 riders and paired with the 6 rigged bikes via the exact contact sockets in each bike's `asset_manifest.json`.
