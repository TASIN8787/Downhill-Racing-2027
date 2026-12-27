---
name: open-asset-sourcing
description: Use when a game needs textures, PBR materials, HDRIs or 3D models and they can be sourced automatically from open-source CC0 libraries (Poly Haven, ambientCG) instead of generating or paying. Defines the `game-assets` CLI, license rules and Godot usage.
---

# Open-source asset sourcing (autonomous, CC0 only)

The agent can fetch assets itself with the global CLI `game-assets` (on PATH, no login, no cost):

```
game-assets search "mud" --type texture --limit 10        # sources: polyhaven, ambientcg (default both)
game-assets search "pine tree" --source polyhaven --type model
game-assets get polyhaven:rock_boulder_dry --res 2k --project "<GameDir>" --use "cliff rock on terrain"
game-assets get ambientcg:Asphalt031 --res 2K --project "<GameDir>"
game-assets list
```
- `--res`: polyhaven uses `1k|2k|4k` (lowercase), ambientCG `1K|2K|4K` (JPG). Default to 1K/2K for Intel Iris Xe.
- Files land in the global cache `C:\Antigravity\WindowsGames\_AssetLibrary\open_assets\<source>\<id>\` (reuse before re-downloading; check `game-assets list`). With `--project`, they are copied to `<GameDir>\assets\open_assets\...` and an entry (name, author, license, URL, path, date, use) is appended to `ASSETS_LICENSES.md`. Pass the Godot project dir (the one with `project.godot`).
- Every download is also recorded in `open_assets\manifest.jsonl`.

## Rules
- **Only CC0 sources** (Poly Haven, ambientCG) are built in. Do not add or scrape sources with unknown/NC/attribution-required licenses. Never use assets from random web pages, marketplaces or paid packs. BlenderKit stays free-only per `blenderkit-assets`.
- Do not bypass rate limits or terms; fetch only what the game needs.
- Prefer these over generating placeholder textures. Fall back to `game-gen texture` only when nothing suitable exists.

## Using in Godot
- ambientCG zips include `*_Color.jpg`, `*_NormalGL.jpg` (use GL for Godot), `*_Roughness.jpg`, `*_AmbientOcclusion.jpg`, `*_Displacement.jpg`, and a ready `.tres` material. Poly Haven textures give `_diff`, `_nor_gl`, `_rough`, `_ao`, `_disp`/`_arm` maps; models come as `.gltf` + `bin` + textures (import as scenes).
- Plug maps into the project's PBR shaders/`StandardMaterial3D` (normal map enabled, roughness texture, AO), triplanar for terrain. Follow `downhill-2026-visuals` for the Downhill game. Trees/rocks via `MultiMeshInstance3D`; HDRIs only as lighting, not replacing the volumetric sky.
- After copying, let Godot re-import (open editor or run `godot --headless --import --path <GameDir>`).
