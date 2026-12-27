---
name: downhill-2026-visuals
description: Enforces 2026-grade AAA downhill mountain biking visuals (volumetric fog/clouds, PBR terrain/mud/road, towering dense forests, interior/structure lighting, and realistic rider/bike materials) in Godot 4.
---

# Downhill 2026 Visual Standards

When creating or modifying any 3D scene, terrain, shader, lighting setup, or character/bike material in this project, strictly enforce these standards:

## 1. Atmosphere & Lighting
- **Renderer:** Target Godot 4 Forward+.
- **Tonemapping:** Always use `ACES` Filmic with `SSAO`, `SSIL`, and `SDFGI` enabled. Never leave shadows pitch black.
- **Volumetric Fog:** Always enable `volumetric_fog_enabled = true` with sun anisotropy (`0.6–0.7`) for mountain depth.
- **Clouds:** Never use a flat solid-color sky. Use a procedural volumetric cloud sky shader with wind movement and sun scattering.
- **Interior & Structure Lighting:** Every start gate, tunnel, shed, or podium must have local `SpotLight3D`/`OmniLight3D` fixtures and emissive accents so structures are readable and atmospheric.

## 2. Terrain & Surface Materials (PBR)
- Never use single-color or flat albedo-only materials.
- **Roads/Trails:** Must include normal maps, roughness variation (dry asphalt 0.8+, wet puddles 0.2), and blended gravel/dirt edges.
- **Mud:** Must combine high-contrast roughness (wet sheen in grooves, matte dry edges) with bump/normal ruts.
- **Grass & Cliffs:** Use slope-based triplanar blending (grass on flat ground, dirt/scree on mid-slopes, rock on steep >35° cliffs).

## 3. Vegetation & Scale
- **Tree Height:** Forest trees must be realistically scaled (15m–35m tall relative to a ~1.8m rider) with randomized scale/rotation.
- **Density:** Always populate track borders using `MultiMeshInstance3D` with 3 layers: canopy trees, mid-level shrubs/ferns, and ground clutter (rocks, grass tufts, logs).
- **Foliage Shader:** Include wind sway and backlight subsurface scattering on all leaves/needles.

## 4. Rider & Bike Skins
- **Clothing:** Matte fabric PBR (roughness `0.75–0.90`) with micro-weave normals and lower-body mud/dust wear.
- **Hardware:** Distinct material separation—glossy/clearcoat helmet & visor, metallic fork stanchions/rotors, matte rubber tires, and painted/carbon frame.