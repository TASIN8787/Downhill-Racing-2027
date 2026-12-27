---
name: blenderkit-assets
description: Use when the Downhill Racing 2027 game needs textures, PBR materials, HDRIs, models, or props from BlenderKit (via the Blendkit Godot addon or the BlenderKit Blender add-on). Covers where assets land, how to use them, licensing, and what the agent cannot do itself.
---

# BlenderKit in this project

## What is installed
- **Blendkit (Godot addon v0.7.3)**: `GodotProject/addons/blendkit`, enabled in `project.godot`. Adds a gallery dock in the Godot editor. Downloads go to `res://bk_assets/` (setting `blendkit/downloads/directory`). Blender-format models are converted via Blender 5.3 (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`).
- **BlenderKit (Blender add-on v3.21.14)**: `%APPDATA%\Blender Foundation\Blender\5.3\scripts\addons\blenderkit`. Must be enabled in Blender preferences and logged in.
- Both need the **user to be logged in to BlenderKit** (login is a browser flow stored in the editor/Blender profile). The agent cannot log in, and must never request or store the user's credentials/tokens. Anonymous search works but free-asset downloads/premium need login.

## Workflow
1. **Check first**: list `GodotProject/bk_assets/` and `assets/` for existing assets before asking for new ones. Reuse them.
2. **Need an asset the agent can't fetch?** Tell the user exactly what to download in the Blendkit dock (search keywords, e.g. "wet asphalt PBR", "mud ground", "pine tree", "gravel", "fabric", "carbon fibre", "HDRI mountain sky", resolution 2K for terrain/road, 1K for props). Then continue once files appear in `res://bk_assets/`.
3. **Use downloaded assets** following `downhill-2026-visuals` standards: PBR (albedo/normal/roughness/AO) textures go into the existing shaders (`terrain_splat_v3`, `road_wet_puddles`, `rider_fabric_pbr`, `foliage_3d_canopy`) or `StandardMaterial3D`/`ORMMaterial3D`; trees/rocks/shrubs via `MultiMeshInstance3D`; HDRIs as sky only if they don't replace the volumetric cloud sky.
4. **Blender-side work**: with the Blender MCP (`blender_blender`), assets from the BlenderKit Blender add-on can be post-processed (apply transforms, +Y up, 1 m units, LOD, decimate) and exported `.glb` into `assets/` or the global library `C:\Antigravity\WindowsGames\_AssetLibrary\`.
5. **Performance**: Intel Iris Xe baseline. Prefer 1K–2K textures, ORM packing, LODs; reject assets above ~100k tris for scatter props.

## Licensing (mandatory)
BlenderKit assets are **Royalty Free** or **CC0** (per asset; plan-limited ones need a paid plan; some require attribution). For every asset used, append to `GodotProject/ASSETS_LICENSES.md` and `Downhill Racing 2027/ASSET_REGISTRY.md`: asset name, author, BlenderKit URL/ID, license (RF/CC0), local path, date. Never use an asset whose license is unknown. Don't commit tokens; keep `bk_assets/` free of secrets.

## FREE-ONLY RULE (mandatory, overrides everything above)
- Use **only free BlenderKit assets** (BlenderKit "Free" tier: `is_free: true`, shown with the free badge, no "Full plan" lock). **Never** use, download, or recommend assets marked Full Plan/paid/premium, and never trigger a purchase, subscription, upgrade or credit spend.
- Prefer CC0 free assets; otherwise Royalty Free free assets, recording any attribution requirement.
- When telling the user what to download, only suggest items that appear as free in search (in the Blendkit dock use the "Free" filter; in Blender's BlenderKit search set Free Only). If only paid results exist, say so and fall back to procedural/CC0 sources (`game-gen texture`, AmbientCG, Poly Haven).
- If a downloaded asset's `.bk` manifest/metadata or license is not clearly free, delete it and don't use it.

## How the agent gets access
- **Godot side**: the agent uses whatever the user downloaded into `res://bk_assets/`. It cannot operate the Blendkit dock UI; ask the user to download from the dock.
- **Blender side**: if Blender is running with the Blender MCP (`blender_blender`) and the BlenderKit add-on is enabled and logged in, the agent MAY drive the add-on through `execute_blender_code` (search with free-only filter, download free assets, apply them) using the user's existing session. Never read, print, copy, or store the BlenderKit API key/tokens (preferences `api_key`, `global_dir` auth files); never log in on the user's behalf.
- Check first: `'blenderkit' in bpy.context.preferences.addons`. If absent/not logged in, ask the user to enable it/log in rather than working around it.
- Downloaded free assets are exported (`.glb`, textures) into `GodotProject/assets/` or `res://bk_assets/` and logged per the Licensing section.
