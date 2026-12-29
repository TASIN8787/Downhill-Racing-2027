# Tech Decisions — Downhill Racing 2027 (`GodotProject`)

## 1. Renderer Choice: `gl_compatibility` (OpenGL 3.3 Compatibility) with Automatic `forward_plus` Upgrade
- **Date:** 2026-12-26
- **Hardware Baseline:** Windows 11 x64, 8 cores, 31.4 GB RAM, **Intel(R) Iris(R) Xe Graphics** (integrated GPU).
- **Evidence:** Godot 4.8 `forward_plus` (`Vulkan 1.4.323`) consistently crashed with access violation `EXIT=-1073741819` (`0xC0000005`) during windowed live rendering on the local Intel Iris Xe Vulkan driver. Switching to `gl_compatibility` (`OpenGL API 3.3.0 - Build 32.0.101.7088`) eliminated the crash completely (`EXIT=0`, 0 errors, 0 warnings).
- **Decision:** Default `project.godot` to `gl_compatibility` (`renderer/rendering_method="gl_compatibility"`).
- **Volumetric Cloud & Valley Mist Strategy (Fixed Lighting — v1.0.6):**
  - Raymarched 3D volumetric cloud sky (`shaders/volumetric_cloud_sky.gdshader`) runs purely in the sky shader pass (**8 march steps + 2 sun self-shadow steps** with smooth directional phase offset for zero stippling and Beer-Powder lighting), working identically across GPUs.
  - Low-altitude valley clouds use procedural drifting FBM planes (`shaders/valley_cloud_mist.gdshader`).
  - **Fixed Lighting across ALL tiers** (`volumetric_fog_enabled = false`, `ssil_enabled = false`, `sdfgi_enabled = false`, crisp sun directional shadows + sky hemisphere ambient bounce + ACES tonemapping + 1D LUT color grade). The legacy `Launch_Ultra_RTX_ForwardPlus.bat` launcher and all `"RTX"` UI labels were removed for `v1.0.6` to hit locked 60 FPS @ 1080p Medium–High on GTX 1650-class GPUs.
  - All shaders enforce strict GLSL ES 3.00 / OpenGL 3.3 portability (zero Vulkan-only intrinsics, zero inverted `smoothstep(hi, lo, x)`, guarded `pow(max(x, 1e-4), ...)`).

## 2. Physics Engine: Jolt Physics 3D
- Configured via `physics/3d/physics_engine="Jolt Physics"` in `project.godot`.
- `MapLoader.gd` attaches static trimesh collision on `TrackRibbon` (`Layer 1 = Road`), `TerrainMesh` (`Layer 2 = Terrain`), regional bridges/ramps (`Layer 1`), and barriers/nearby rocks/buildings (`Layer 3 = Obstacles`).

## 3. Neutral Base Assets + Runtime Global Shader Weather
- All 6 V2 Characters, 6 V2 Bikes, 34 Environment/Prop assets, and 6 V4 Maps keep neutral diffuse PBR (`WEATHER = NULL`, `TIME_OF_DAY = NULL`).
- 7 `[shader_globals]` in `project.godot` (`weather_wetness`, `weather_puddle_level`, `weather_rain_intensity`, `weather_snow_cover`, `weather_cloud_coverage`, `weather_cloud_density`, `weather_wind_vec`) decouple dynamic weather from scene hierarchy.
- `road_wet_puddles.gdshader` uses organic domain-warped multi-scale FBM depressions with soft wet-edge blending and Fresnel sky reflections (animated raindrop ripples). `terrain_splat_v3.gdshader` adds a procedural damp shoreline pebble/rock band near `shoreline_y` (14 samplers unchanged).

## 4. World Continuity, Cycle-Free Architecture & Crowd Systems
- **Cycle-Free DAG:** Leaf `TrackGeoUtil.gd` (`blender_to_godot`, `get_waypoint_pose`, `find_nearest_waypoint_idx`, `find_nearest_waypoint_idx_hint`) breaks all cyclic dependencies between `MapLoader.gd`, `WorldContinuityBuilder.gd`, and `RaceAudienceSystem.gd`.
- **Full `placements` Loading & Rock Grounding:** `MapLoader.gd` atomically validates JSON & GLB before freeing the prior map, loads all `placements` categories (`tree`, `shrub`, `rock`, `wall`, `ramp`, `barrier`, `architecture`, `chairlift`, `start_gate`, `finish_arch`, `bridge`), caches sub-mesh extraction once per asset, raises `TrackRibbon` by **`+0.085 m`** (`road_terrain_delta_m = 0.1486 m`), clamps `Water` beneath lowest road vertices, and raycast-snaps **100% of rocks (`975/975`)** onto `Layer 2` terrain (`resnap_rocks_to_ground()`).
- **Start Chute, Continuous Horizon & Finish Arena (`WorldContinuityBuilder.gd`):**
  - 6 unique regional art/weather profiles (`ARG: clear`, `BGD: valley_fog`, `BRA: clear`, `IND: alpine_snow`, `ITA: clear`, `ENG: wet_mud`).
  - `StartChutePad`: textured PBR dirt/snow apron burying jagged start terrain + weathered-timber launch ramp sloping cleanly off `StartGate_12Rider` + illuminated `"SUMMIT START"` sign.
  - Continuous `64 × 8` outer foothill skirt + valley floor disk out to `r = 7400 m` paired with `camera.far = 10000.0`, invisible perimeter walls, and automatic void-proof OOB recovery in `DownhillBikePhysics` & `OffBikeCharacterController`.
  - `FinishArenaPlaza` anchored directly at `FinishArch_Arena` (`wp[-5]`): `56 m × 104 m` textured PBR deck + collision, illuminated `"FINISH"` gantry + non-shadowing fill light, batched `1.10 m` catch-barriers (`MultiMeshInstance3D`), 3-tier stepped wooden bleachers, paddock tents, backdrop pines, and branded `"DOWNHILL RACING 2027"` `1/2/3` podium with solid `#1` step collider.
- **GPU-Animated Multi-Pose Audience (`RaceAudienceSystem.gd`):**
  - 9 lean `MultiMeshInstance3D` draw calls with `visibility_range_end = 0.0` + `extra_cull_margin = 16.0` (eliminating AABB-center culling across the 2 km track).
  - `crowd_cheer.gdshader` uses rest-pose `VERTEX` segmentation (immune to GL 3.3 `COLOR` sRGB quirks) and **4 distinct human pose archetypes** (one-arm fist pump, overhead cheer, relaxed rail watcher, left-arm wave) with organic varied counts per country (`250..360` fans).
  - `race_flag_wind.gdshader` drives wind-rippled feather flags with continuous start-chute and finish-arena course tape.

## 5. Character + Bike Interaction, 2026 Animation & Jolt 3D Physics
- **Shared Local Space:** V2 bikes (11-bone rig) and V2 riders (53-bone MPFB2 `game_engine` rig) share `+X` Left, `-X` Right, `+Y` Up, `+Z` Forward inside `VisualPivot (rot.y = PI)`.
- **Exact Ground & Tire Contact:** `RacerRigController.gd` applies zero-feedback local-socket suspension drop/pitch compensation (`compressed_tire_gap_m = 0.0027 m` under `85mm/65mm` compression). `RiderAnimationController.gd` reads per-character `_rest_ankle_y` and raycasted slope deltas (`boot_sole_err_m = 0.0031 m`).
- **2026 Animation Overhaul (22 States):** Full-skeleton smoothstep pose cross-fade blender, live suspension compliance, heels-dropped DH brace, 360° crank-phase ankle flexion, corner apex head-look, big-air tail-whip (`max_airtime_s = 0.717 s`, `36°` yaw / `30°` roll), 18° athletic push-bike lean, 55/45 stance-swing multi-harmonic walk/run gait, contrapposto idle, natural parked-bike lean (`16°`), and asymmetric podium champion victory pose.
- **11-Body Jolt 3D Ragdoll (`CrashPhysicsController.gd`):** Forward-pitch over-the-bars tumble with asymmetric limb spread & tightened hip joint limits (`1.05 rad`), live `TwoBoneIK` skin driving (`ragdoll_bodies_count = 11`, `ragdoll_nan_count = 0`, `ragdoll_disp_m = 3.409 m`), and seamless cross-fade into `OFF_GET_UP`.
- **Interactive UI (`RaceQuickMenuUI.gd`):** Cached StyleBox translucent dark-glass HUD & collapsible `Tab` quick bar (`1–6` weather presets, `Auto Weather per Map` toggle, `ARG..ENG` map switcher with async `set_world_loading()` lock, jump buttons, racer/cam/reset, `FOCUS_NONE` on all buttons).
- **Verified Renderer & Audit (v1.0.6):** `gl_compatibility` OpenGL 3.3 Fixed Lighting on Intel Iris Xe; `443/443 PASS` (`INTERACTION_AUDIT_REPORT.md`); `export_presets.cfg`, `project.godot`, and `GameInstaller.iss` aligned to `1.0.6`.
- **v1.0.6 World, Controls & P0/P1 Architecture Fixes:**
  - `MapLoader.gd`: Anchored `MAP-*-HorizonMountains` below `finish_y - 18.0 m` outside the 22 km track footprint; filtered `MAP-*-Water` triangles strictly to the upper lake bowl (`< 760 m`); mirrored road/obstacle pruning to `ExtTreesImpostorMM` & `ExtTreeCols`; extended `apply_vegetation_density()` / `apply_lod_scale()` to `Extended22kmCanyon`.
  - `ExtendedTrackBuilder.gd`: Continuous shared-vertex indexed `ExtTerrain` with `3.2 m` shoulder ring, baked vertex AO, ring-sampled grounded MultiMesh foliage, `ext_canyon_pbr.gdshader` triplanar PBR, non-linear up/down downhill elevation rhythm, 4 extra bridges, 3 avalanche galleries, 3 shallow creek fords, and fixed `LoopCanyonFloor` pad radius (`38 m`, fixing the altitude-as-radius slab bug).
  - Strict Input Separation: `WASD`/Arrows/`Left Stick` driving only; grouped Stunt Cluster `I/K/J/L/U/O` (`Numpad 8/5/4/6/7/9` & `Right Stick` + `X/Y` Air); Combat `Q/E/Z/V`.
  - `DownhillBikePhysics.gd` & `RiderBikeInteractionTest.gd`: Hydrodynamic water drag + deep-water recovery with full trick/angle reset, `linear_velocity` multiplayer broadcast fix, and real-time `dt_ui` race/cadence/finish timers.

## BlenderKit assets
Blendkit Godot addon enabled; downloads in res://bk_assets/. See .agents/skills/blenderkit-assets. Each asset must be logged in ASSETS_LICENSES.md.
