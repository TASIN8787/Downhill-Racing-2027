# Downhill Racing 2027 — Release v1.0.2 (Cross-Device Performance, Custom Audio & Voice Dialogue Update)

![Downhill Racing 2027 v1.0.2 Banner](https://github.com/TASIN8787/Downhill-Racing-2027/releases/download/v1.0.1/github_banner_hero.png)

**v1.0.2** brings a major **cross-device performance overhaul** tuned for every class of laptop and PC (Intel UHD/HD/Vega integrated laptops, Intel Iris Xe / Radeon 780M iGPUs, GTX/RTX/RX mid-range GPUs, and high-end RTX/RX desktops), paired with a complete **custom audio, random always-on BGM, weather audio, and gender-aware voice dialogue upgrade**.

---

## Single-File Download & Install

Download **just ONE file**:

- **`DownhillRacing2027-Setup-1.0.2-win64.exe`** (**690.44 MB**)
- *(Optional: verify with `SHA256SUMS.txt`)*

Run the installer (per-user install by default, no admin required), then launch from the Start Menu:
- **Downhill Racing 2027** — Default `GL Compatibility` (**59.3–59.5 avg FPS** at `1280×720` on Intel Iris Xe with Adaptive Dynamic Resolution).
- **Downhill Racing 2027 (Ultra RTX Forward+)** — Dedicated NVIDIA RTX / AMD RX GPUs (`Forward+`, SSAO, light volumetric fog).

> **Windows SmartScreen Notice:** This release is **unsigned**. Verify the SHA-256 hash below before clicking *More info → Run anyway*.

---

## What Changed in v1.0.2

### 1. Cross-Device Performance Overhaul (All Laptops & PCs)
- **Multi-Tier GPU & CPU Auto-Detection (`GraphicsQualityManager.gd`):**
  - **Potato / Legacy Hardware** (Intel HD/UHD/GMA/Pentium/Celeron, AMD Vega/R5/R7, NVIDIA GT/MX/GTX 750–960, or ≤4-thread iGPUs): automatically applies lightweight scale (`0.75×`), 2D painted clouds, fast shader LOD (`detail_level = 0`), reduced particles/mist, and disables motion blur & AA for smooth playable FPS.
  - **Modern Integrated GPUs** (Intel Iris Xe, Arc iGPU, Radeon 660M/680M/760M/780M/890M): tuned `Low (Iris Xe Safe)` with `0.85×` base scale + Adaptive Dynamic Resolution.
  - **Entry/Mid Dedicated GPUs** (GTX 1050–1660, RTX 2050/2060/3050, RX 570/580/5500/6500): `Medium` with Dynamic Res enabled.
  - **Performance Dedicated GPUs** (RTX 3060/3070/4050/4060, RX 6600/6700/7600/7700, Arc A750/A770/B580): `High` (`1.0×`, full detail).
  - **Enthusiast GPUs** (RTX 3080+/4070+/50xx, RX 6800+/7800+/7900+/9070+): `Ultra RTX`.
- **Adaptive Dynamic Resolution (DRS):** Zero-allocation rolling `0.55 s` frame-time monitor steps internal 3D scale gently down (`0.55×` floor) when frame time exceeds `18.8 ms` (`< 53 FPS`) and steps back up smoothly once sustained above `63 FPS`. Toggleable anytime via **Dynamic Res: ON/OFF** in Main Menu & Pause Options, alongside a live **GPU + CPU thread + renderer badge**.
- **Deep Shader LOD Optimizations:**
  - `terrain_splat_v3.gdshader`: added `detail_level` LOD, splat-weight branch guards (skipping zero-weight albedo fetches), distance-gated micro-noise/pebbles/finite-difference bump, and distance-gated tangent & triplanar rock normal sampling.
  - `road_wet_puddles.gdshader`: added `detail_level` LOD, 2-octave `fbm2_fast()`, distance-gated micro-grain & rain ripples, and algebraic cubic Fresnel (replacing `pow()`).
  - `volumetric_cloud_sky.gdshader`: fixed `cloud_steps == 0` so Off/Low runs a **~10× faster 2D painted cumulus cloud fallback** instead of 4× 3D raymarch steps, and skipped detail/billow noise inside directional sun self-shadow samples (~60% less ALU).
- **2-Split Fast Shadows, Particle/Mist Budgets & CPU Scaling:**
  - Low/Medium (`GL Compatibility`) shadow tiers use **2 parallel splits** (2× fewer shadow passes); High/Ultra retain **4 parallel splits**.
  - Scaled rain/snow/splash GPU particle `amount_ratio` and drifting mist card budgets per tier.
  - Toggled tree trunk shadows via `MapLoader.apply_shadow_tier()`, disabled shadows on distant architecture & chairlifts, and scaled `NPCRacer.ik_lod_scale` across thread counts + cached finish-arch geometry checks.
  - **Silent Audio Loop CPU Pausing:** `DownhillAudioEngine.gd` sets `stream_paused = true` on silent continuous loops so inactive layers consume 0% CPU mixing.
  - Restored `camera.far` to `9500–10000 m` across all tiers so distant alpine horizon ridges never clip.

### 2. Custom Audio, Random Always-On BGM & Gender-Aware Voice Dialogues
- **4 Always-On Shuffled BGM Tracks (`bgm_track_01..04.mp3`, 192 kbps stereo, `-14 LUFS`):** Dual-deck gapless `2.0 s` crossfades cycling randomly across both **Main Menu** and **In-Game** (never stops, no back-to-back repeats, rotates automatically on track end & at random `70–140 s` intervals).
- **19 Mastered Custom SFX, Loops & Voices (44.1 kHz stereo WAV):**
  - Punch, kick, bike collision, softer bump, riding pedal/chain loop, mid-air launch & sustained chain loop, pure rain loop, full rain+thunder storm loop, and isolated thunder crack stinger.
  - Gender-aware player & rival voices on dedicated non-overlapping `VOICE` / `ANNOUNCER` buses (controlled by existing Settings SFX Volume slider): overtake taunts (*"Bye bye, loser!"* / *"See you next time, honey!"*), combat yells (*"You piece of doodoo!"* / *"Take this!"*), victory line (*"You win!"*), and precision-sliced `3 / 2 / 1 / GO!` countdown synced 1:1 with the HUD banner (fixed `3.2 → 3.0` countdown start bug).

---

## Verification Summary
- **Automated Audit:** **`400/400 PASS`** (`0` failures — includes cross-device scaling, shader LODs, 2D sky fallback, audio loop pausing, custom audio suite, snow contrast, and full haptics checks)
- **Live `1280×720` Benchmark (6-rider race, Intel Iris Xe, 8 threads, GL Compat):** **`59.3 avg FPS`** (`16.87 ms`, `39.9` 1% low, `226` draw calls, `467,142` primitives, `405.5 MB` VRAM, DRS `0.80×`)
- **Staged Release EXE Smoke Test (`1280×720`, 120 frames):** **`59.5 avg FPS`** (`16.80 ms`, `44.1` 1% low, `225` draw calls, `403.5 MB` VRAM, exit `0`)
- **Installer Acceptance Test:** Silent install (`EXIT=0`) → installed EXE launch (**`60.0 avg FPS`**, `16.66 ms`, **`57.1` 1% low**, `225` draw calls, `405.5 MB` VRAM, `EXIT=0`, zero writes in install directory) → silent uninstall (`EXIT=0`, install directory cleanly removed, `%APPDATA%\Godot\app_userdata\Downhill Racing 2027\` preserved).

---

## SHA-256 Checksum

```text
df6f08f83e2914ec2bd1e1414c31cacdbeb5124f69c614429439cf5ba400249b  DownhillRacing2027-Setup-1.0.2-win64.exe
```
