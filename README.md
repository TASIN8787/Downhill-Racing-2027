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
  <img src="https://img.shields.io/badge/Release-v1.0.7-DFFF00?style=for-the-badge&logoColor=0C0F14" alt="Release v1.0.7" />
  <img src="https://img.shields.io/badge/Publisher-TASIN8787-00E5FF?style=for-the-badge" alt="Publisher TASIN8787" />
  <img src="https://img.shields.io/badge/Platform-Windows%2010%2F11%20x64-00E5FF?style=for-the-badge" alt="Windows x64" />
  <img src="https://img.shields.io/badge/Engine-Godot%204.8%20%2B%20Jolt%203D-1A222D?style=for-the-badge" alt="Godot 4.8" />
  <img src="https://img.shields.io/badge/Audit-492%2F494%20PASS-22C55E?style=for-the-badge" alt="492/494 Audit PASS" />
</p>

---

## Download & Install (Release v1.0.7 — Published by TASIN8787)

1. Download **`TASIN8787-DownhillRacing2027-Setup-1.0.7-win64.exe`** (**1,182.86 MB**, SHA-256: `deb4b624bb1ee6a8a756ce0e9cab6cd136741af8b653f2ddcfa45610b3d9c43c`) from [GitHub Releases v1.0.7](https://github.com/TASIN8787/Downhill-Racing-2027/releases/tag/v1.0.7).
2. Double-click **`TASIN8787-DownhillRacing2027-Setup-1.0.7-win64.exe`** (per-user install, no administrator privileges required) and launch **Downhill Racing 2027** from the Start Menu or Desktop shortcut.
   - **Publisher Metadata:** `TASIN8787` embedded in both the game executable and installer PE version info (`1.0.7.0`).
   - **Fixed Lighting (`GL Compatibility`):** Runs consistently across GPUs without RTX/Forward+ clutter (measured **48.7 avg FPS**, `1% low 30.3`, `530` draw calls at `1080p Medium` on integrated Intel Iris Xe; targeting locked **60 FPS @ 1080p Medium–High** on GTX 1650-class GPUs).
   - **Save Data Isolation:** Settings and saves remain safely in `%APPDATA%\Godot\app_userdata\Downhill Racing 2027\` across upgrades and uninstalls.

> **Windows Security & SmartScreen Note:** Both the exported game payload and `TASIN8787-DownhillRacing2027-Setup-1.0.7-win64.exe` passed **Windows Defender** (`MpCmdRun.exe -Scan -ScanType 3`) with **0 threats detected**. Because this community release is **not signed with a commercial Authenticode certificate** (`codesign/enable=false`), Windows SmartScreen may still show an *Unknown publisher* prompt on first download until reputation builds or it is signed/submitted to Microsoft WDSI. Always verify the SHA-256 hash in `SHA256SUMS_v1.0.7.txt` before clicking *More info → Run anyway*.

---

## What's New in v1.0.7

- **All 18 Bridges Fixed (Height, Gorge Span & Guardrail Ground-Ray Launch Bug):**
  - Removed full-mesh `LAYER_ROAD` trimesh collision on bridge portals and replaced with deck-only colliders (`BridgeDeckRoadCol` / `RegBridgeDeckRoadCol`) + lengthened `4.2 m` beveled entry/exit wedges (`0.030 rad`).
  - Switched flat ground-level `ExtBridge_00/01` away from sagging `BambooSuspension` to flat-deck `PROP_Bridge_TimberMTB.glb`, keeping towering `5.34 m` `BambooSuspension` strictly on `RegionalBridge` over the real river gorge with dynamic bank-to-bank span fitting (`scaled_local()`).
  - Fixed wheel ground rays (`_ray_f`, `_ray_r`, `_ray_guard` in `DownhillBikePhysics.gd`, `_ray_g` in `NPCRacer.gd`) to mask `LAYER_ROAD | LAYER_TERRAIN` (`1 | 2`) instead of `LAYER_OBSTACLES` (`4`), eliminating sudden sky-launches when brushing bridge guardrails. Verified **18/18 bridges PASS** (`oh=false`, `air=0`, `nog=0`, `max_dy 0.007–0.238 m`) and **`abrupt_steps = 0`** across all 6 maps.
- **Unique Balanced Bikes (`OVR 87` / 435 pts each) & Uncapped Gravity Speed:** Distinct per-bike acceleration, flat top speed (`99–118 km/h`), braking, grip, suspension, aero, and wet/snow resistance; speed now responds continuously to uphill/downhill gravity and terrain without an artificial speed cap (reaching `164.5 km/h` on `MAP-ARG-01`).
- **Dynamic Weather Tire Physics & Pre-Race-Only Selection:** Added continuous rain intensity, heavy-rain speed-dependent hydroplaning, and snow drag physics. Weather and map switching are now locked pre-race (Auto or Custom before launch; read-only in Pause).
- **Restored Game Audio & Seamless Loops:** Switched all 11 looping ambient/tire/crowd WAVs to proper seamless loop import settings, explicitly unmuted the `Master` bus, tuned menu/pause/race BGM ducking, and restored startup menu music.
- **Tighter ~3-Minute Courses, Checkpoints & 12-Rider Multiplayer Lobbies:** Tuned course lengths to `5.3–7.2 km` (all 6 full autodrive races finish cleanly with `oob=0`), 12–15 checkpoints per track with missed-checkpoint respawn timer, expanded online lobbies up to 12 riders with registered player names, and fixed MultiMesh stale-readback ghost colliders (`ghost=0`).
- **Automated Audit Status (Honest Results):** `full_map_audit.json` totals **0** across all 10 geometry/clipping counters; `INTERACTION_AUDIT_REPORT.md` scores **492/494 PASS** (2 known non-blocking checks: `MAP-ITA-05` has `1` avalanche gallery vs `>= 2` after smooth-bridge spacing shift, and `MAP-ARG-01` peaks at `164.5 km/h` vs legacy `140–155 km/h` threshold due to intentional cap removal).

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
