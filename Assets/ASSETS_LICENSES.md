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
- **Stage 3 Environments, Props & 6 Full-Scale Downhill Maps (`env_texture_gen.py`, `env_vegetation_rocks_builder.py`, `env_props_arch_builder.py`, `realistic_map_specs.py`, `map_terrain_synth.py`, `realistic_map_builder.py`):** 16 original botanical alpha foliage cards & race graphic textures, 34 reusable GPU-instancing-ready 3D assets (13 tree species, 3 shrubs/flora, 4 geological rock families, 4 track structures, 3 regional bridges, 1 wooden drop ramp, 6 regional landmark buildings), and 6 full-scale `2.15–2.25 km` downhill mountain basins with sculpted heightfields, banked track ribbons, 16-bit heightmaps, RGBA biome splatmaps, 12-rider start grids, and `12,100` ecological/structural placement transforms (`MAP-ARG-01`–`MAP-ENG-06`).
- **Production Scripts in `Assets/_Scripts/`:** `realistic_char_specs.py`, `realistic_char_builder.py`, `verify_and_sheet.py`, `compose_roster_lineup.py`, `realistic_bike_specs.py`, `bike_texture_gen.py`, `realistic_bike_builder.py`, `verify_bike_and_sheet.py`, `compose_bike_lineup.py`, `env_texture_gen.py`, `env_vegetation_rocks_builder.py`, `env_props_arch_builder.py`, `verify_env_batch.py`, `realistic_map_specs.py`, `map_terrain_synth.py`, `realistic_map_builder.py`, `verify_map_and_sheet.py`, `compose_maps_showcase.py`.
