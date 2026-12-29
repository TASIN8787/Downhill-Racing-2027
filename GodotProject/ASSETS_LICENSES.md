# Third-Party Assets & Licenses — Downhill Racing 2027

Every third-party base mesh, photographic skin, hairstyle, garment, PBR texture pack, and studio HDRI used in the **Downhill Racing 2027** 3D character production pipeline is licensed under **CC0 1.0 Universal (Public Domain Dedication)** or **AGPLv3 / CC0 output** (MPFB2). Zero paid external AI model credits or proprietary assets were used.

## 1. Character Framework & Base Anatomy

| Asset / Tool | Source | License | Usage in Project |
|---|---|---|---|
| **Blender 5.3.1** | Blender Foundation (`blender.org`) | GPLv3 (output assets owned by creator) | Primary 3D modeling, cloth simulation, Cycles PBR baking, and glTF 2.0 export |
| **MPFB2 (MakeHuman Plugin for Blender, Build 20261010)** | MakeHuman Community (`extensions.blender.org` / `makehumancommunity.org`) | AGPLv3 (plugin code); **CC0 1.0** for generated human meshes, targets & `game_engine` skeleton | Sculpted male/female human base anatomy (`CHAR-001`–`CHAR-006`) and shared 53-bone `game_engine` humanoid rig |

## 2. CC0 MakeHuman Community Asset Packs

Stored locally in `C:\Antigravity\WindowsGames\_AssetLibrary\mpfb_packs\` and imported via MPFB2:

| Asset Pack | Source | License | Specific Assets Used |
|---|---|---|---|
| `makehuman_system_assets_cc0.zip` | MakeHuman Community (`files.makehumancommunity.org`) | **CC0 1.0** | `High-poly` anatomical eyes, `Eyebrow003`, `Eyebrow005`, `Eyebrow006`, `Eyebrow007`, `Eyelashes01`, `Short01`, `Short02`, `Short03`, `Young asian male` skin, `Young caucasian male` skin |
| `skins01_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Callharvey3d midtoned female` (`CHAR-001`), `Cutoff3d indian female enhanced` (`CHAR-004`) |
| `skins02_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Toigo light skin male bronze` (`CHAR-003`, `CHAR-005`) |
| `hair01_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Elvs french braid variation` (`CHAR-001`, `CHAR-004`), `Cortu short messy hair` (`CHAR-005`) |
| `shirts01_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Toigo fisherman sweater` (tailored & Blender Cloth-simulated into long-sleeve DH racing jerseys) |
| `pants01_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Cortu cargo pants` (level-3 subdivided & folded into DH racing trousers) |
| `gloves01_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Toigo gloves short` (full-finger downhill riding gloves) |
| `shoes01_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Shoes06` (laced athletic downhill sneakers; desaturated & re-tinted per character) |
| `hats02_cc0.zip` | MakeHuman Community | **CC0 1.0** | `Culturalibre motorcycle helmet` (front shield removed, 10 mm solidified, fitted with custom DH moto visor & MX goggles) |
| `equipment01_cc0.zip` | MakeHuman Community | **CC0 1.0** | Installed in local MPFB2 library for future Stage 2/3 racing accessories |

## 3. CC0 Photographic PBR Materials & Studio HDRI

Stored locally in `C:\Antigravity\WindowsGames\_AssetLibrary\pbr_cc0\` and `hdri_cc0\`:

| Pack | Source | License | Usage |
|---|---|---|---|
| **Fabric084 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Matte woven fabric normal micro-relief on jerseys, trousers, and armor straps |
| **Fabric004 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Woven carbon-fiber twill micro-normal map on shoulder, elbow, knee, and shin armor shells |
| **Leather037 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Grained leather normal map on riding gloves |
| **Rubber004 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Matte molded rubber normal map on MX goggle frames, knobby DH tires, and handlebar grips |
| **Ground037, Ground048, Ground033, Ground054 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Photographic forest soil, tropical red-brown laterite clay, compacted alpine trail dirt, and dry valley earth albedo/normal/roughness maps across all 6 maps |
| **Gravel021, Grass001, Grass004 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Alpine scree, gravel trail ribbons, mountain meadows, golden Brazilian campos grass, emerald jhum terraces, and russet Cumbrian bracken |
| **Rock020, Rock023, Rock035, Rock030, Rock028 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Granite boulders, sedimentary outcrops, pale stratified Dolomite limestone (`Rock023`), Lake District slate slabs, dry-stone walls, stone packhorse bridges, and distant horizon ridges |
| **Snow006 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Permanent high-altitude geographic snowfields & alpine summit peaks (`MAP-ARG-01`, `MAP-IND-04`, `MAP-ITA-05`) |
| **Wood051 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Timber MTB bridges, wooden drop ramps, start gate decks, and timber regional architecture |
| **Bark007, Bark012 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Tree trunks and branches across all 13 tree species (`LengaBeech` through `SilverBirch`) |
| **RoofingTiles010 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Regional pitched roofs (`ARCH_BrazilChaletSitio`, `ARCH_AlpineRefugio`, `ARCH_HimachaliKathKuni`, `ARCH_CumbrianSlateCottage`) |
| **Metal032 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Brushed stainless steel (`metal_steel`) — Bike V2 203 mm vented disc brake rotors & roller chains (`Color`, `NormalGL`, `Roughness`) |
| **Metal038 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Machined / anodized aluminum (`metal_alum`) — Bike V2 CNC hardware, spokes, cassette, lever blades & Character V2 helmet visor screws/clips |
| **Metal009 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Dark worn gunmetal / forged alloy (`metal_dark`) — Bike V2 dual crowns, stems, hubs, cranks, pedals, calipers & derailleurs |
| **Ground059 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Wet dark mud (`mud_wet`) — Dynamic wet mud blending, road puddles, and glossy terrain shoulder saturation |
| **Ground068 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Damp rutted trail dirt (`dirt_damp`) — Staged in `GodotProject/assets/textures/pbr/` for trail wetness variation |
| **Gravel023 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Coarse wet gravel / scree (`gravel_wet`) — Terrain signature scree & rocky trail shoulder transitions |
| **Rock037 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Mossy damp mountain cliff rock (`rock_mossy`) — Staged in `GodotProject/assets/textures/pbr/` for wet cliff variation |
| **Fabric051 (2K PNG)** | AmbientCG (`ambientcg.com`) | **CC0 1.0** | Technical ripstop weave (`fabric_ripstop`) — Character V2 jersey micro-weave & roughness breakup |
| **studio_small_09_1k.hdr** | Poly Haven (`polyhaven.com`) | **CC0 1.0** | Studio environment lighting for QA inspection renders (not embedded in game `.glb` exports) |

## 4. Custom Project-Owned Assets & Scripts

- **Stage 1 Characters (`realistic_char_builder.py`):** Sculpted downhill helmet sun visors, 3D MX goggle frames, level helmet-hugging goggle straps, conformal polar-ring smoked goggle lenses, surface-conforming beveled shoulder/elbow/knee/shin carbon armor & elastic straps, plus custom 1K Cycles-baked racing liveries (`CHAR-001`–`CHAR-006`).
- **Stage 2 Downhill Race Bicycles (`realistic_bike_builder.py` & `bike_texture_gen.py`):** 100% original Blender hard-surface geometry — hydroformed monocoque carbon frames, dual-crown 200 mm DH forks, 4-bar rear suspension linkages, 3D helical coil shocks & piggyback reservoirs, 3D knobby DH tires, 3-cross spoked wheels, 203 mm vented disc rotors & 4-piston calipers, 7-speed DH drivetrains with linked roller chains, 800 mm carbon riser cockpits, low-profile DH saddles, 11-bone Godot 4.8 vehicle rigs, and 2× supersampled isotropic 2K team livery & tire sidewall graphics (`BIKE-001`–`BIKE-006`). Uses only CC0 AmbientCG `Fabric004` (carbon twill) and `Rubber004` (knobby tire & grip rubber) normal maps listed in Section 3.
- **Stage 3 Environments, Props & 6 Full-Scale Downhill Maps (`env_texture_gen.py`, `env_vegetation_rocks_builder.py`, `env_props_arch_builder.py`, `realistic_map_specs.py`, `map_terrain_synth.py`, `realistic_map_builder.py`):** 16 original botanical alpha foliage cards & race graphic textures, 34 reusable GPU-instancing-ready 3D assets (13 tree species, 3 shrubs/flora, 4 geological rock families, 4 track structures, 3 regional bridges, 1 wooden drop ramp, 6 regional landmark buildings), and 6 full-scale `5.3–7.2 km` downhill mountain basins with sculpted heightfields, banked track ribbons, 16-bit heightmaps, RGBA biome splatmaps, 12-rider start grids, and `12,100` ecological/structural placement transforms (`MAP-ARG-01`–`MAP-ENG-06`).
- **Production Scripts in `Assets/_Scripts/`:** `realistic_char_specs.py`, `realistic_char_builder.py`, `verify_and_sheet.py`, `compose_roster_lineup.py`, `realistic_bike_specs.py`, `bike_texture_gen.py`, `realistic_bike_builder.py`, `verify_bike_and_sheet.py`, `compose_bike_lineup.py`, `env_texture_gen.py`, `env_vegetation_rocks_builder.py`, `env_props_arch_builder.py`, `verify_env_batch.py`, `realistic_map_specs.py`, `map_terrain_synth.py`, `realistic_map_builder.py`, `verify_map_and_sheet.py`, `compose_maps_showcase.py`.

- **Brown Mud 02** (polyhaven:brown_mud_02) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/brown_mud_02 — res://assets/open_assets/polyhaven/brown_mud_02 — 2026-12-27 — used for: Churned wet downhill track mud ruts

- **Brown Mud Rocks 01** (polyhaven:brown_mud_rocks_01) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/brown_mud_rocks_01 — res://assets/open_assets/polyhaven/brown_mud_rocks_01 — 2026-12-27 — used for: Rocky muddy downhill trail shoulders

- **Aerial Ground Rock** (polyhaven:aerial_ground_rock) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/aerial_ground_rock — res://assets/open_assets/polyhaven/aerial_ground_rock — 2026-12-27 — used for: Alpine crushed granite gravel trail

- **Forest Floor** (polyhaven:forest_floor) by eye-candy.xyz — CC0 https://polyhaven.com/license — https://polyhaven.com/a/forest_floor — res://assets/open_assets/polyhaven/forest_floor — 2026-12-27 — used for: Pine needle litter and forest floor

- **Cliff Side** (polyhaven:cliff_side) by James Ray Cock, Jenelle van Heerden, Dario Barresi — CC0 https://polyhaven.com/license — https://polyhaven.com/a/cliff_side — res://assets/open_assets/polyhaven/cliff_side — 2026-12-27 — used for: Craggy mountain rock cliff faces

- **Lichen Rock** (polyhaven:lichen_rock) by Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/lichen_rock — res://assets/open_assets/polyhaven/lichen_rock — 2026-12-27 — used for: Moss and lichen crusted alpine boulders

- **Bark Brown 02** (polyhaven:bark_brown_02) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/bark_brown_02 — res://assets/open_assets/polyhaven/bark_brown_02 — 2026-12-27 — used for: Furrowed conifer bark for trunks and logs

- **Dark Wooden Planks** (polyhaven:dark_wooden_planks) by Amal Kumar — CC0 https://polyhaven.com/license — https://polyhaven.com/a/dark_wooden_planks — res://assets/open_assets/polyhaven/dark_wooden_planks — 2026-12-27 — used for: Weathered timber ramps and hard guardrails

- **Aerial Grass Rock** (polyhaven:aerial_grass_rock) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/aerial_grass_rock — res://assets/open_assets/polyhaven/aerial_grass_rock — 2026-12-27 — used for: 2026 terrain & road PBR

- **Brown Mud Leaves 01** (polyhaven:brown_mud_leaves_01) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/brown_mud_leaves_01 — res://assets/open_assets/polyhaven/brown_mud_leaves_01 — 2026-12-27 — used for: 2026 terrain & road PBR

- **Snow 02** (polyhaven:snow_02) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/snow_02 — res://assets/open_assets/polyhaven/snow_02 — 2026-12-27 — used for: 2026 terrain & road PBR

- **Bicolour Gravel** (polyhaven:bicolour_gravel) by Dimitrios Savva — CC0 https://polyhaven.com/license — https://polyhaven.com/a/bicolour_gravel — res://assets/open_assets/polyhaven/bicolour_gravel — 2026-12-27 — used for: 2026 terrain & road PBR

- **Forest Ground 01** (polyhaven:forrest_ground_01) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/forrest_ground_01 — res://assets/open_assets/polyhaven/forrest_ground_01 — 2026-12-27 — used for: 2026 terrain & road PBR

- **Boulder 01** (polyhaven:boulder_01) by Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/boulder_01 — res://assets/open_assets/polyhaven/boulder_01 — 2026-12-27 — used for: 2026 photo-scanned prop/flora

- **Fern 02** (polyhaven:fern_02) by Rob Tuytel, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/fern_02 — res://assets/open_assets/polyhaven/fern_02 — 2026-12-27 — used for: 2026 photo-scanned prop/flora

- **Dead Tree Trunk** (polyhaven:dead_tree_trunk) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/dead_tree_trunk — res://assets/open_assets/polyhaven/dead_tree_trunk — 2026-12-27 — used for: 2026 photo-scanned prop/flora

- **Fir Sapling Medium** (polyhaven:fir_sapling_medium) by Rob Tuytel, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/fir_sapling_medium — res://assets/open_assets/polyhaven/fir_sapling_medium — 2026-12-27 — *(downloaded during dev; excluded from v1.0.0 runtime export)*

## 5. Engine, Audio, Branding Art & Third-Party Libraries (v1.0.0)

- **Godot Engine 4.8-stable (.NET / Mono):** MIT License (`https://godotengine.org/license/`). Bundles open-source third-party libraries including **Jolt Physics** (MIT), **ENet** (MIT), **FreeType** (FTL/GPLv2), **MbedTLS** (Apache 2.0), **libpng / zlib / libwebp**, and **OpenGL / ANGLE** headers. Complete Godot copyright text is accessible via `Engine.get_license_text()` inside the runtime.
- **Audio & Music Pack (Custom Mastered BGM, SFX & Voices + Complementary Foley):**
  - **4 User-Supplied BGM Tracks (MP3, 192 kbps stereo, `-14 LUFS`, random shuffled dual-deck rotation across Main Menu & In-Game):** `bgm_track_01.mp3` .. `bgm_track_04.mp3` (processed via `Assets/_Scripts/import_custom_audio.py` from user-supplied source folder).
  - **19 Mastered Custom SFX, Loops & Gender-Aware Voice Dialogues (44.1 kHz stereo WAV):** `sfx_punch_hit.wav`, `sfx_kick_hit.wav`, `sfx_bike_collision.wav`, `sfx_bike_bump.wav`, `sfx_bike_ride_loop.wav`, `sfx_bike_midair_launch.wav`, `sfx_bike_midair_loop.wav`, `sfx_rain_loop.wav`, `sfx_rain_thunder_loop.wav`, `sfx_thunder_crack.wav`, `sfx_voice_male_pass.wav`, `sfx_voice_female_pass.wav`, `sfx_voice_male_combat.wav`, `sfx_voice_female_combat.wav`, `sfx_voice_you_win.wav`, `sfx_voice_cd_3.wav`, `sfx_voice_cd_2.wav`, `sfx_voice_cd_1.wav`, `sfx_voice_cd_go.wav` (mastered from user-supplied recordings via `Assets/_Scripts/import_custom_audio.py`).
  - **Complementary Procedural Foley & UI Clips (22 original 44.1 kHz WAV clips):** Synthesized specifically for **Downhill Racing 2027** via `Assets/_Scripts/generate_game_audio.py` (tire roll loops, freewheel hub, wind rush, brake skid, crowd cheer, landing thud, suspension hiss, hop pop, stunts, UI clicks).
- **UI Art, Bike Emblem Icon, Logo & Marketing Key Art (`assets/ui_art/*`, `marketing/*`):** Original project branding assets created specifically for **Downhill Racing 2027** (`logo_downhill_2027.png`, `emblem_world_tour.png`, `app_icon.png`, `keyart_hero_banner.png`, `promo_poster_vertical.png`, `github_banner_hero.png`, and showcase composites).
- **Blendkit Add-on (`addons/blendkit/`):** Editor-only plugin; excluded from the Windows runtime `.pck` export. Zero `res://bk_assets/` files shipped.
- **Note on `Fern 02`:** Excluded from the v1.0.0 runtime export alongside `Fir Sapling Medium` to eliminate decimated foliage artifacts.

- **Pine Roots** (polyhaven:pine_roots) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/pine_roots — res://assets/open_assets/polyhaven/pine_roots — 2026-12-29 — used for: rounded forest root clusters along mountain trails

- **Asphalt 02** (polyhaven:asphalt_02) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/asphalt_02 — res://assets/open_assets/polyhaven/asphalt_02 — 2026-12-29 — used for: High-res 2K road micro-grain PBR

- **Forest Ground 03** (polyhaven:forrest_ground_03) by Rob Tuytel — CC0 https://polyhaven.com/license — https://polyhaven.com/a/forrest_ground_03 — res://assets/open_assets/polyhaven/forrest_ground_03 — 2026-12-29 — used for: High-res 2K lush mossy forest terrain

- **Wooden Crate 01** (polyhaven:wooden_crate_01) by James Ray Cock — CC0 https://polyhaven.com/license — https://polyhaven.com/a/wooden_crate_01 — res://assets/open_assets/polyhaven/wooden_crate_01 — 2026-12-29 — used for: Roadside & outpost race supply crates

- **Barrel_01** (polyhaven:Barrel_01) by Jorge Camacho — CC0 https://polyhaven.com/license — https://polyhaven.com/a/Barrel_01 — res://assets/open_assets/polyhaven/Barrel_01 — 2026-12-29 — used for: Reflective metallic trailside marker drums

- **Coast Land Rocks 02** (polyhaven:coast_land_rocks_02) by Rob Tuytel, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/coast_land_rocks_02 — res://assets/open_assets/polyhaven/coast_land_rocks_02 — 2026-12-29 — used for: Layered riverbank & roadside boulders

- **Concrete Road Barrier** (polyhaven:concrete_road_barrier) by Amal Kumar — CC0 https://polyhaven.com/license — https://polyhaven.com/a/concrete_road_barrier — res://assets/open_assets/polyhaven/concrete_road_barrier — 2026-12-30 — used for: concrete crash barrier along sharp turns and finish arena

- **Modular Chainlink Fence** (polyhaven:modular_chainlink_fence) by James Ray Cock, Amal Kumar — CC0 https://polyhaven.com/license — https://polyhaven.com/a/modular_chainlink_fence — res://assets/open_assets/polyhaven/modular_chainlink_fence — 2026-12-30 — used for: metal perimeter fencing around resort and finish zones

- **Modular Electricity Poles** (polyhaven:modular_electricity_poles) by James Ray Cock — CC0 https://polyhaven.com/license — https://polyhaven.com/a/modular_electricity_poles — res://assets/open_assets/polyhaven/modular_electricity_poles — 2026-12-30 — used for: roadside mountain utility poles

- **Coast Rocks 01** (polyhaven:coast_rocks_01) by Rob Tuytel, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/coast_rocks_01 — res://assets/open_assets/polyhaven/coast_rocks_01 — 2026-12-30 — used for: compact craggy trailside rock clusters

- **Dead Tree Trunk 02** (polyhaven:dead_tree_trunk_02) by Jenelle van Heerden, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/dead_tree_trunk_02 — res://assets/open_assets/polyhaven/dead_tree_trunk_02 — 2026-12-30 — used for: broken tree trunks and forest stumps

- **Dry Branches Medium 01** (polyhaven:dry_branches_medium_01) by Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/dry_branches_medium_01 — res://assets/open_assets/polyhaven/dry_branches_medium_01 — 2026-12-30 — used for: fallen storm branches and trailside twigs

- **Bark Debris 01** (polyhaven:bark_debris_01) by Greg Zaal, Jenelle van Heerden — CC0 https://polyhaven.com/license — https://polyhaven.com/a/bark_debris_01 — res://assets/open_assets/polyhaven/bark_debris_01 — 2026-12-30 — used for: forest floor bark pieces and debris

- **Dandelion 01** (polyhaven:dandelion_01) by Rob Tuytel, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/dandelion_01 — res://assets/open_assets/polyhaven/dandelion_01 — 2026-12-30 — used for: wildflowers and mountain flower ground cover

- **Fir Tree 01** (polyhaven:fir_tree_01) by Rob Tuytel, Rico Cilliers — CC0 https://polyhaven.com/license — https://polyhaven.com/a/fir_tree_01 — res://assets/open_assets/polyhaven/fir_tree_01 — 2026-12-30 — used for: high-detail alpine fir tree accent
