<p align="center">
  <img src="marketing/github_banner_hero.png" alt="Downhill Racing 2027 — Release v1.0.0 Banner" width="100%" />
</p>

<p align="center">
  <img src="GodotProject/assets/ui_art/app_icon.png" alt="Downhill Racing 2027 Bike Emblem Icon" width="96" />
</p>

<h1 align="center">Downhill Racing 2027</h1>

<p align="center">
  <strong>Native Windows x64 3D Downhill Mountain-Bike Racing • Godot 4.8 • Jolt Physics 3D • 24/7 Online Multiplayer</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Release-v1.0.8-DFFF00?style=for-the-badge&logoColor=0C0F14" alt="Release v1.0.8" />
  <img src="https://img.shields.io/badge/Publisher-TASIN8787-00E5FF?style=for-the-badge" alt="Publisher TASIN8787" />
  <img src="https://img.shields.io/badge/Platform-Windows%2010%2F11%20x64-00E5FF?style=for-the-badge" alt="Windows x64" />
  <img src="https://img.shields.io/badge/Engine-Godot%204.8%20%2B%20Jolt%203D-1A222D?style=for-the-badge" alt="Godot 4.8" />
  <img src="https://img.shields.io/badge/Audit-493%2F494%20PASS-22C55E?style=for-the-badge" alt="493/494 Audit PASS" />
</p>

---

## Download & Install (Release v1.0.8 — Published by TASIN8787)

1. Download **`TASIN8787-DownhillRacing2027-Setup-1.0.8-win64.exe`** (**741.54 MiB / 777.6 MB**, SHA-256: `4f6e18e4e5c88fea9a7aa8194215c78f5685c259d69ee326218106b02f6355b3`) from [GitHub Releases v1.0.8](https://github.com/TASIN8787/Downhill-Racing-2027/releases/tag/v1.0.8).
2. Double-click **`TASIN8787-DownhillRacing2027-Setup-1.0.8-win64.exe`** (per-user install, no administrator privileges required, **3.5× faster** non-solid `zip/1` extraction) and launch **Downhill Racing 2027** from the Start Menu or Desktop shortcut.
   - **Publisher Metadata:** `TASIN8787` embedded in both the game executable and installer PE version info (`1.0.8.0`).
   - **Fixed Lighting (`GL Compatibility`) + Constant 60 FPS Cap:** Default **60 FPS lock** with `VSYNC_ENABLED` and **15 FPS background throttle** for smooth Alt-Tab multitasking. Measured **58.2 avg FPS** (`1% low 34.7`, `362` draw calls, `669.0 MB` VRAM) at native `1080p High` even on integrated Intel Iris Xe (targeting **100+ FPS uncapped headroom / locked 60 FPS** on RTX 3060-class GPUs).
   - **Save Data Isolation:** Settings and saves remain safely in `%APPDATA%\Godot\app_userdata\Downhill Racing 2027\` across upgrades and uninstalls.

> **Windows Security & SmartScreen Note:** Both `DownhillRacing2027.exe` and `TASIN8787-DownhillRacing2027-Setup-1.0.8-win64.exe` passed **Windows Defender** (`MpCmdRun.exe -Scan -ScanType 3`) with **0 threats detected**. Because this community release is **not signed with a commercial Authenticode certificate** (`codesign/enable=false`), Windows SmartScreen may still show an *Unknown publisher* prompt on first download until reputation builds or it is signed/submitted to Microsoft WDSI. Always verify the SHA-256 hash in `SHA256SUMS_v1.0.8.txt` before clicking *More info → Run anyway*.

---

## What's New in v1.0.8

- **Massive FPS & VRAM Optimization (+27% FPS, −544 MB `.pck`, −463 MB Installer):**
  - Merged multi-submesh GLB MultiMeshes in `PropLibraryBuilder.gd` (collapsing 103-part utility poles from ~412 draw calls down to 2–4 draw calls).
  - VRAM-compressed 123 uncompressed 3D textures (S3TC/BPTC + mipmaps), excluded 24 unused raw Poly Haven folders (`403+ MiB`), optimized all 4 major PBR/sky shaders (`terrain_splat_v3`, `ext_canyon_pbr`, `road_wet_puddles`, `volumetric_cloud_sky`), tightened shadow cascades (`78 m` 2-split) & AI IK LOD distances, and defaulted `QualityTier.HIGH` to lean locked-60 settings (`VSYNC_ENABLED` + **60 FPS cap**, configurable in Settings).
  - Switched `DisplayMode` to true Borderless Fullscreen with **15 FPS background throttling**, auto audio mute, haptic cutoff, and solo auto-pause so Alt-Tab & Windows multitasking stay instant and responsive.
- **Zero Guardrail, Bridge, Tunnel & Start-Zone Clipping Across All 6 Maps:**
  - Eliminated **736** guardrail feature-overlap clips, **24** hillside burials, and **8** floating segments (`4,307` segments audited → **0** clips).
  - Fixed the start-of-race jump & surprise respawn glitch across all 6 tracks (reset cached progress before countdown, tapered start apron below road before spawn, carved base terrain flush against actual `TrackRibbon` vertex heights: `RoadFlush max_d = 0.1419 m`).
  - Added a smooth 5-segment arched deck collider for `MAP-ENG-06` `StonePackhorse` (**18/18 bridges PASS**, `0.00 m` false air), unified continuous shared-vertex `AvalancheGallery` rock/roof meshes with portal end-caps & uphill cliff auto-orientation (**12/12 galleries PASS** across all 6 maps), and unified `_reserved_feature_wps` clearance (**0 overlaps** across 191 features & 80 checkpoints).
- **Pure MTB HUD (`STAMINA` / `SPRINTING!`) & Fair Water/Pothole Hopping:**
  - Removed speedometer (`KM/H`), wattage (`W`), cadence (`RPM`), and heart rate (`BPM`); replaced with a Burnout Paradise-inspired slanted 16-cell **`STAMINA`** bar (`SPRINTING!`, `SPRINT READY [SHIFT]`).
  - Fixed mid-air water drag (`0` drag while jumping), constrained river/pothole vertical surface checks, shortened rivers to `7.2 m` with velocity-scaled bunny-hops (`18.98 m` jump distance verified), and applied fair water/pothole drag to AI racers.
- **Lowest-Latency Multiplayer Overhaul (Zero AI, Clean 2-Stage Lobby, Fixed Voting):**
  - Strictly human-vs-human multiplayer (zero AI fill), clean 2-stage Online/LAN Lobby UI with 90 s stale-room filtering, and CSPRNG host tokens.
  - Fixed post-race map voting with a bounded results scroll list, visible **`15s REMAINING`** countdown pill + draining progress bar, single-click 4-state `✓` confirmation, and 1 Hz updates.
  - Optimized cross-region netcode: compact 12-float flat state packets (~50% smaller), 60 Hz WebSocket polling + immediate outbound flush, threaded REST requests, event-driven burst sends on sharp maneuvers, dedicated ENet channel `1` at 30 Hz for LAN, and removed the artificial `+ rtt * 0.35` lag buffer penalty (**cutting 60–120 ms of end-to-end visual delay**).
- **Faster Slimmed Installer (`v1.0.8`):** Switched to non-solid `zip/1` (`777.6 MB` vs `1,240.3 MB` in `v1.0.7`; silent install `18.3 s` warm / `38.9 s` cold vs `64.6 s`), `0` Windows Defender threats.
- **Automated Audit Status:** `full_map_audit.json` scores **0/10** across every geometry/clipping total with 6/6 clean full-course autodrives (`0` crashes, `0` OOB); `INTERACTION_AUDIT_REPORT.md` scores **493/494 PASS** (sole remaining fail is the obsolete `140–155 km/h` speed-cap check against uncapped gravity speed `166.2 km/h`).

---


## Previous Release (v1.0.6)

- **Incomplete-Map Root Causes Fixed Across All 6 Maps:**
  - Anchored `MAP-*-HorizonMountains` (28.3 km shell) outside the 22 km track footprint below `finish_y - 18.0 m` (eliminates the giant dark sky ceiling at ~45% progress).
  - Filtered `MAP-*-Water` (2.47 km plane) strictly to the upper alpine lake bowl (`< 760 m`, clear of all roads; eliminates roads diving into a floating ocean sheet).
  - Replaced unshared canyon wing strips with a seamless shared-vertex indexed `ExtTerrain` mesh (`3.2 m` shoulder ring, 2 smoothing passes, baked vertex AO, triplanar `ext_canyon_pbr.gdshader`) and fixed the `LoopCanyonFloor` radius bug (was reading altitude in `.z` and spawning 5+ km slabs per loop).
- **Rich 22 km Downhill Choreography, Dense Forests & Rounded PBR Geometry:** Non-linear up/down downhill elevation rhythm, 5 regional bridges, 3 cliffside avalanche galleries, 3 shallow `0.22 m` creek splash fords, 5 regional outposts + chairlift pylons, narrow `7.4 m` Danger Ledges, 5× denser ring-grounded MultiMesh forests/shrubs/verge grass/boulders, rounded 5-point matte curbs + sculpted outer berms, smooth 24-segment ramps, and 10-segment rounded guardrail posts.
- **Real Hydrodynamic Water Physics:** Shallow creek fords apply realistic drag, splash shake & haptics; deep water (`> 0.92 m` bike / `> 1.05 m` on-foot) triggers immediate wipeout & trail recovery with complete trick/angle state reset.
- **Strictly Separated Driving vs Grouped Stunt vs Combat Controls:** `WASD` / Arrows / `Left Stick` are strictly for driving (zero mid-air stunt spin!). Grouped Stunt Cluster (`I/K/J/L/U/O` + `Numpad 8/5/4/6/7/9` + `Right Stick` / `X`/`Y` Air); Combat moved to `Q/E/Z/V`.
- **Faster Competitive AI, Speed Camera Lag & Fixed Lighting:** Upgraded AI pace (`avg 25.35 m/s`, `min 24.56 m/s`, 3-point curve lookahead), elastic speed/cornering camera lag & trauma shakes, steeper downhill attack crouch, fixed multiplayer `linear_velocity` broadcast + real-time `dt_ui` race/cadence/finish timers, and removed `Launch_Ultra_RTX_ForwardPlus.bat` & all `"RTX"` labels.

---

## What's New in v1.0.5

- **20.8–23.4 km Continuous Mountain Courses with Non-Linear Gradual Descent:** Every single map now runs continuously as one defined road with raised shoulder curbs from summit (~1,850 m) down to the valley Finish Arena (~42 m) using unique per-map non-linear elevation signatures, choreographed **C-turns, U-turns, S-chicanes**, **3 banked 360° downhill road loops** (with elevated viaduct walls, LED rails, canyon piers & rocky floor basins), and **5 cliff-drop chutes**.
- **Bigger Ramps, Cliff Launches & Zero Misplaced Artifacts:** Upgraded obstacle deck with `MEGA_KICKER` (`16.5 m × 3.85 m`), `SKY_CANYON_KICKER` (`20.5 m × 5.10 m`), `CLIFF_DROP_LAUNCH` (`18.0 m × 4.65 m`), `BIG_TABLETOP` (`23.0 m`), and `NORTH_SHORE_ARCH_BRIDGE` (33–36 big features/map). Fixed all rotated rail/chevron/wall basis scaling (`scaled_local`), removed duplicate legacy barrier fences, cleared guardrails `23 m` around every obstacle, and guaranteed **0 road intrusions** across all 6 tracks.
- **Velocity-Based Jump Height & Ramp Airtime:** Replaced overly floaty jumps with physics-driven velocity & ramp-angle launch (`GRAVITY_AIR_RISE = 15.2`, `GRAVITY_AIR_FALL = 21.5`, launch clamped `2.2–10.2 m/s`) so slow approaches give modest hops while fast full-send ramp launches deliver crisp, exhilarating hang-time.
- **NPCs Jump Off Ramps & Cliffs Like the Player:** All 5 AI racers now raycast obstacles (`LAYER_ROAD | LAYER_TERRAIN | LAYER_OBSTACLES`) with `+3.8 m` overpass ceiling protection and launch off kickers and cliff drops with matching parabolic physics.
- **Camera Height Slider in Settings:** Added a live **Camera Height** slider (`-0.30 m` to `+0.85 m`, default `+0.18 m`) in both **Main Menu → Options** and **Pause Menu → Settings**, saved persistently in `settings.cfg`.
- **Fixed Handlebar Finger Pose:** Re-anchored wrist IK targets behind the grip center and curled all four fingers and thumb cleanly downward around the rubber grips with zero bar-end poke-through.

---

## Previous Release Highlights (v1.0.4)

- **Restored In-Race Player Controls:** Players can now always use **Reset (`R` / View / Share)** after a crash or anytime on-course, **Mount / Dismount (`F` / D-Pad Down)** cleanly during races, and **Camera Change (`C` / D-Pad Up)** with live HUD confirmation toasts (while admin/practice shortcuts `M`, `N`, `X`, and `1–6` remain locked behind Main Menu → Options).
- **Zero Main Menu Controller/Key Leaks:** Locked all gameplay/jump/dismount/camera inputs while in the Main Menu or Pause Menu so pressing `A` / `✕` or D-Pad in menus never makes the background rider jump or walk.
- **Twist-Free Anatomical Arm IK & Full-Skeleton Animations:** Fixed distorted arms, elbows & wrists in the 3D Garage preview and live gameplay using true rest-plane 2-bone arm IK; added natural athletic bent-elbow riding motion, full-skeleton off-bike idle/walk/run arm swing, and a 4-phase velocity-driven off-bike jump animation (takeoff → apex → descent reach → landing absorb).
- **Lighter Stunt-Ready Bike Jumping Physics:** Tuned lighter parabolic rise gravity (`10.6 m/s²`), crisp drop (`18.8 m/s²`), stronger ramp/bunny-hop pop, and snappier mid-air spin/flip speed for generous trick airtime with clean grounded landings.
- **Balanced Player-Matched AI & Trademark-Safe Camera Labels:** Tuned all 6 AI archetypes (`20.8–21.6 m/s` base pace + symmetric fair rubber-banding) to match player speed & smarts, and renamed camera presets cleanly to **Pro Chase / Close Chase / Handlebar POV / Cinematic**.

- **60 FPS Graphics & Terrain Overhaul:** Replaced the monolithic `Terrain_Mesh` with 4×4 (16-cell) frustum-culled terrain chunks, switched all 5 AI NPCs to `_lod2.glb` with microscopic sub-mesh culling, stripped player micro-bolt directional shadows, and tightened `MultiMeshInstance3D` spatial chunking (`-41%` to `-57%` draw calls, finish-line stutter eliminated).
- **Parabolic Big-Air Ramp Physics, Leaning & Combat:** Asymmetric parabolic jump gravity (exciting ramp hang-time with crisp realistic drop, zero infinite flying), true-direction left/right corner leaning, reliable high-speed punch/kick collisions with NPC knockdowns, and 6 tightly-paced AI archetypes.
- **Guided Solo & Multiplayer Game Flow:**
  - **Solo (`SOLO RACE VS AI`):** Step 1 Combined Rider + Bike 3D Garage Preview → Step 2 World Tour Track & Weather Preview → Race.
  - **Multiplayer (`CREATE / JOIN LOBBY`):** Host-only Track, Weather, AI Fill, Max Riders (`2/4/6`), Start & `END LOBBY`; every player picks their Rider & Bike with live 3D Garage & Track preview; REST-validated `DH-XXXX` room codes (`COPY CODE`); cross-country dead-reckoning, out-of-order sequence dropping, quantized packets & live RTT ping display.
- **Locked In-Race Controls & Post-Race Finish Flow:** Mid-race bike/map switching (`M`, `N`), instant bailout (`X`), respawn (`R`), weather hotkeys (`1–6`), and Pause Menu map/bike/teleport controls are locked **OFF** during normal races (unlockable in **Main Menu → Options → Practice / Admin Shortcuts** for Solo practice). Post-finish screen provides **Restart / Next Race / Exit to Main Menu** (Solo) and live **6-Track Next-Map Voting** with 15s countdown + **Exit to Main Menu** (Multiplayer).
- **Full-Bike Chase Camera & Clean Translucent HUD:** Zero-cutoff Need-for-Speed-style chase camera, zoomed auto-rotating player minimap, translucent HUD panels, and thin black text strokes for snow/bright-sky legibility.

---

## Feature Highlights

- **6 Distinct Global Endurance Tracks (20.8 – 23.4 km):** Continuous mountain-top-to-valley worlds with raised-curb defined roads, C-turns/U-turns/S-chicanes, 360° banked downhill loops, cliff drops, mega ramps, zero voids, soft & hard guardrails, Start Gate launch chutes, and World Cup Finish Arena stadiums with cheering crowds.
- **Physics-Driven Riding & Biomechanics:** Coupled drivetrain pedaling vs freewheel coasting, standing sprint & stamina system, dynamic braking fork dive, wheelie/manual, stoppie/endo, handbrake drift, mid-air whip/superman/360° spins, punch & kick combat, analytical **2-bone IK** (≤ 0.08 m contact error across all 6 rider/bike pairs), and an **11-body Jolt 3D crash ragdoll**.
- **24/7 Free Worldwide Online Multiplayer + LAN:** Powered by **Supabase Cloud** (zero port forwarding!) with REST-validated **`DH-XXXX` room codes**, Host-only Track/Weather/AI/Max-Riders controls, live **Public Lobby Browser**, quantized velocity dead-reckoning + RTT ping telemetry, post-race **Next-Map Voting**, plus direct **LAN ENet** fallback.
- **Next-Gen UI/UX & Branding:** Carbon Dark / Neon Cyan / Volt Yellow design system featuring the **Downhill Racing 2027** logo & bike emblem, zoomed auto-rotating minimap + translucent elevation profile, radial speedometer + stamina arc, cadence/heart-rate/power telemetry, locked race Pause Menu, 3D Orbit Garage, and per-map cinematic color grading + Kelvin white balance.
- **Full Display, Graphics & Audio Control:** Resolution presets (`1280×720` – `2560×1440`), Display Modes (`Windowed` / `Borderless` / `Fullscreen`), Anisotropic Filtering (`Off`–`16x`), Anti-Aliasing (`Off`/`FXAA`/`MSAA 2x`/`MSAA 4x`), 25-clip procedural audio engine (3 stereo BGM + loops + one-shots), and controller haptics.
- **Full Controller Support:** Native **Xbox** & **PlayStation** gamepad bindings across gameplay **and** every menu screen.

---

## World Tour Tracks

<p align="center">
  <img src="marketing/feature_showcase_tracks.png" alt="6 Global Tracks Showcase" width="100%" />
</p>

| # | Track | Country | Length | Vertical Drop | Difficulty | Biome |
|---|-------|---------|--------|---------------|------------|-------|
| 01 | **Condor Ridge Descent** | Argentina | 22.1 km | -1,810 m | Medium | Alpine Ridge, C-Turns, 360° Loops & Lake Bowl |
| 02 | **Sangu Ridge Run** | Bangladesh | 20.8 km | -1,690 m | Hard | Red Laterite Switchbacks, Cliff Drops & Mist |
| 03 | **Araucaria Rush** | Brazil | 22.6 km | -1,760 m | Medium | High-Speed Flow Park, 360° Loops & Mega Air |
| 04 | **Deodar Descent** | India | 23.4 km | -1,880 m | Expert | Himalayan Endurance, Glacial Chasms & Scree |
| 05 | **Pale Spire Downhill** | Italy | 21.8 km | -1,820 m | Hard | Dolomite Limestone Chutes & Banked Loops |
| 06 | **Slate & Fell** | England | 21.3 km | -1,710 m | Hard | Undulating Fell Waves, Wet Slate & Moorland |

---

## Showcases

<p align="center">
  <img src="marketing/feature_showcase_ui_hud.png" alt="UI/UX, Online Multiplayer & Garage Showcase" width="100%" />
</p>

<p align="center">
  <img src="marketing/feature_showcase_physics_action.png" alt="Physics, Stunts & Combat Showcase" width="100%" />
</p>

<p align="center">
  <img src="marketing/interaction_physics_showcase.png" alt="Character & Bike Interaction Matrix" width="100%" />
</p>

<p align="center">
  <img src="marketing/promo_poster_vertical.png" alt="Downhill Racing 2027 Promo Poster" width="380" />
</p>

---

## Controls (Keyboard • Xbox • PlayStation)

| Action | Keyboard | Xbox | PlayStation |
|--------|----------|------|-------------|
| Pedal / Accelerate | `W` / `↑` | `RT` | `R2` |
| Rear Brake | `S` / `↓` | `LT` | `L2` |
| Front Brake | `B` | `LB` | `L1` |
| Steer (Driving Only — Zero Air Stunts) | `A` / `D` / `←` / `→` | `L-Stick` | `L-Stick` |
| Standing Sprint | `Shift` | `B` / `L3` | `○` / `L3` |
| Handbrake Drift | `Ctrl` / `Alt` | `RB` | `R1` |
| Bunny Hop / Jump | `Space` | `A` | `✕` |
| Stoppie / Frontflip | `I` / `Numpad 8` | `R-Stick Up` | `R-Stick Up` |
| Wheelie / Backflip | `K` / `Numpad 5` | `R-Stick Down` | `R-Stick Down` |
| Air Spin Left / Right | `J` / `L` (`Numpad 4` / `6`) | `R-Stick Left/Right` | `R-Stick Left/Right` |
| Tail Whip / Special Stunt | `U` / `O` (`Numpad 7` / `9`) | `X` / `Y` (Air) | `□` / `△` (Air) |
| Left / Right Punch | `Q` / `E` (or Mouse L/R) | `X` / `Y` | `□` / `△` |
| Left / Right Kick | `Z` / `V` | `D-Pad Left/Right` | `D-Pad Left/Right` |
| Victory Emote | `Y` | — | — |
| Camera / Dismount | `C` / `F` | `D-Pad Up/Down` | `D-Pad Up/Down` |
| Respawn / Pause | `R` / `ESC` | `View` / `Menu` | `Share` / `Options` |

---

## Online Multiplayer (24/7 Free Cloud)

- Select **MULTIPLAYER** from the Main Menu.
- Click **CREATE ONLINE LOBBY** to generate a shareable **`DH-XXXX` room code** and list your room in the live public browser — no port forwarding or dedicated PC required.
- Friends anywhere in the world enter the code (or click your room in **Public Lobbies**) and join immediately!
- Switch to the **LAN / DIRECT IP** tab anytime for zero-internet local Wi-Fi racing.

---

## Verified Quality & System Requirements

- **OS:** Windows 10 / 11 (64-bit)
- **Fixed Lighting (`GL Compatibility`, Default for All GPUs):** Intel Iris Xe measured **57.1 avg FPS** (`1% low 34.7`) @ `1280×720 Low (iGPU)`, **34.3 avg FPS** (`1% low 24.0`, `224` draw calls) @ `1920×1080 Medium`, and **28.8 avg FPS** (`231` draw calls) @ `1920×1080 High` in live 6-rider races.
- **1080p Target (`GTX 1650/1660`):** Projected locked **60+ FPS @ 1920×1080 Medium–High** (`RTX` / `Forward+` launcher removed).
- **RAM:** 8 GB minimum (16 GB recommended)
- **Automated Audit:** **`443/443 PASS`** — see [INTERACTION_AUDIT_REPORT.md](GodotProject/INTERACTION_AUDIT_REPORT.md)
- **Save Location:** `%APPDATA%\Godot\app_userdata\Downhill Racing 2027\` (preserved automatically across updates and uninstalls)
- **Repository Note:** Source code, shaders, installer scripts, documentation, and marketing art are tracked in Git. Large raw binary game assets (`.glb`/`.wav`/textures) are packaged directly inside the Windows installer.

## Credits & Licenses

Third-party CC0 assets (Poly Haven / ambientCG) and engine attribution are documented in [ASSETS_LICENSES.md](GodotProject/ASSETS_LICENSES.md).
