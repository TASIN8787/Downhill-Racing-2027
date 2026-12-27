# Downhill Racing 2027 — Unified Godot 4.8 Game Package

Self-contained, audit-verified **Godot 4.8** (`gl_compatibility` OpenGL 3.3 + Jolt Physics 3D) starter package bundling all 6 V2 riders, 6 V2 downhill race bikes, 34 reusable environment/prop GLBs, all 6 distinct V4 global downhill tracks, continuous horizons, Start Gate launch ramps, World Cup Finish Arena stadiums with branded podiums, GPU-animated cheering crowds, dynamic volumetric clouds/weather/puddles, 2026-standard animations, and an interactive mouse-clickable Weather & Map Quick Menu.

## Quick Start

1. Open Godot 4.8 and import `C:\Antigravity\Downhill Racing 2027\GodotProject\project.godot` (or run from shell):
   ```powershell
   godot --path "C:\Antigravity\Downhill Racing 2027\GodotProject"
   ```
2. Default scene: `res://scenes/RiderBikeInteractionTest.tscn` (playable downhill riding, off-bike traversal, push-bike, 11-body ragdoll crash/recovery, interactive Weather & Map Quick Menu, and all 6 tracks).

### Playable Controls
- **`Tab`** — Show / hide the clickable **Weather, Map & Jump Quick Menu** (`1–6` weather presets, `Auto Weather per Map`, `ARG..ENG`, `Start / Bridge / Finish` jumps, `Racer`, `Cam`, `Reset`)
- **`WASD` / `Arrow Keys`** — Ride / steer downhill (or walk/run on foot)
- **`Shift`** — Sprint / aero tuck (or run on foot)
- **`Space`** — Bunny-hop preload/release (on bike) / Jump (on foot) / Recover (when crashed)
- **`B`** — Front hydraulic brake
- **`E`** — Mid-air tail-whip trick / grounded manual wheelie (with throttle)
- **`F`** — Mount / dismount bike (when slow & grounded) / Recover from crash
- **`G`** — Push bike alongside rider (while on foot)
- **`X`** — Bailout / 11-body Jolt 3D ragdoll crash
- **`V`** — Podium victory celebration (while on foot)
- **`R`** — Respawn on road
- **`C`** — Cycle camera (`CHASE`, `SIDE_ORTHO`, `COCKPIT_GRIP`, `CORNER_34`, `OFF_BIKE_FOLLOW`)
- **`N`** — Cycle paired rider + bike (`CHAR-001..006` + `BIKE-001..006`)
- **`M`** — Cycle all 6 global downhill maps (`ARG`, `BGD`, `BRA`, `IND`, `ITA`, `ENG`)
- **`1–6`** — Switch weather live (`Clear`, `Overcast`, `Wet Mud`, `Heavy Rain`, `Snow`, `Fog`)

### Automated Verification Capture
```powershell
godot-console --path "C:\Antigravity\Downhill Racing 2027\GodotProject" --windowed --resolution 1280x720 res://scenes/RiderBikeInteractionTest.tscn -- --verify-interaction "C:\Antigravity\Downhill Racing 2027\GodotProject\qa_interaction"
python "C:\Antigravity\Downhill Racing 2027\Assets\_Scripts\audit_interaction_physics.py"
```

## Key Directories
- `systems/world/` — `TrackGeoUtil.gd`, `WorldContinuityBuilder.gd`, `RaceAudienceSystem.gd`, `MapLoader.gd`, `RacerActorLOD.gd`
- `systems/weather/` — `WeatherPreset.gd`, `WeatherSystem.gd`, `WeatherSystem.tscn`
- `systems/racer/` — `BikeRigDriver.gd`, `TwoBoneIK.gd`, `RiderAnimationController.gd` (22 states + pose cross-fade), `RacerRigController.gd`, `RacerCameraRig.gd`
- `systems/physics/` — `DownhillBikePhysics.gd`, `OffBikeCharacterController.gd`, `CrashPhysicsController.gd` (11-body Jolt ragdoll), `WheelSurfaceVFX.gd`
- `scenes/` — `RiderBikeInteractionTest.tscn/.gd`, `RaceQuickMenuUI.gd`, `WeatherPackageShowcase.tscn`
- `shaders/` — `volumetric_cloud_sky.gdshader`, `valley_cloud_mist.gdshader`, `road_wet_puddles.gdshader`, `terrain_splat_v3.gdshader`, `water_ripples.gdshader`, `crowd_cheer.gdshader`, `race_flag_wind.gdshader`
- `qa_interaction/` — Live GPU renders + `INTERACTION_PHYSICS_SHOWCASE.png`, `WORLD_BIOMES_AUDIENCE_SHOWCASE.png`, `MIDTRACK_BIOMES_SHOWCASE.png`, `interaction_telemetry.json`
- `INTERACTION_AUDIT_REPORT.md` / `.json` — Automated 197-test suite (`197/197 PASS`)
- `PACKAGE_AUDIT_REPORT.md` / `.json` — Automated 83-test package suite (`83/83 PASS`)
- `TECH_DECISIONS.md` — Architecture, shader, physics, contact, and Intel Iris Xe decisions
- `ASSETS_LICENSES.md` — Complete CC0 / open-source license inventory
