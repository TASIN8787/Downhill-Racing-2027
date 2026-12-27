# Downhill Racing 2027 — Release v1.0.1 (Performance, Anti-Bloom/Snow Color Grading & Haptics Update)

![Downhill Racing 2027 v1.0.1 Banner](https://github.com/TASIN8787/Downhill-Racing-2027/releases/download/v1.0.1/github_banner_hero.png)

**v1.0.1** is a major optimization and polish update built directly from RTX 3060 laptop playtest feedback: **5× smaller single-file installer**, **~4× lower GPU VRAM usage**, **zero SDFGI/foliage-shadow stutters**, **anti-whiteout bloom & snow color grading with sharp rider silhouette contrast**, and a **multi-stage dual-motor controller haptics engine**.

---

## Single-File Download & Install

No more split `.bin` files! **Download just ONE file:**

- **`DownhillRacing2027-Setup-1.0.1-win64.exe`** (**670.78 MB**, down from 3,377 MB in v1.0.0!)
- *(Optional: verify with `SHA256SUMS.txt`)*

Run the installer (per-user install by default, no admin required), then launch from the Start Menu:
- **Downhill Racing 2027** — Default `GL Compatibility` (**57–60 FPS** at `1280×720` on Intel Iris Xe).
- **Downhill Racing 2027 (Ultra RTX Forward+)** — Dedicated NVIDIA RTX / AMD RX GPUs (`Forward+`, SSAO, light volumetric fog, smooth frame pacing).

> **Windows SmartScreen Notice:** This release is **unsigned**. Verify the SHA-256 hash below before clicking *More info → Run anyway*.

---

## What Changed in v1.0.1

### 1. Massive Performance, VRAM & Stutter Overhaul (RTX 3060 + Intel Iris Xe)
- **VRAM Texture Compression (S3TC/BPTC + Mipmaps):** Compressed **927** 3D textures (`3,722 MB` → **`956 MB`** `.s3tc.ctex`; all 18 splatmap/heightmap data maps preserved lossless). Exported `.pck` shrank from **`3,421.63 MB` → `1,074.92 MB` (−68.6%)**, eliminating VRAM thrashing on 6 GB RTX 3060 laptops!
- **Smart GPU Auto-Tiering:** Mid-range dedicated GPUs (including **RTX 3060**) now auto-default to tuned **`HIGH`** instead of overkill `ULTRA_RTX`. **Disabled `SDFGI` & `SSIL` on all tiers** to eliminate cascade-scroll hitches and whiteout bounce glare at downhill speeds.
- **Shadow & Shader Speedups:**
  - Tree shadow cascades now cast from **trunks/branches only** (skips alpha-scissor leaf canopies on 2,200+ trees!).
  - Branch-guarded mud/snow/signature texture fetches in `terrain_splat_v3.gdshader`.
  - Disabled hillside terrain POM (`terr_pom = 0`), capped volumetric clouds (`[0, 4, 8, 10]`), and switched sky radiance updates to **`Sky.PROCESS_MODE_INCREMENTAL`**.
  - Prewarmed **all 14 shaders** at startup, cached live split-time HUD updates (eliminating 12.5 Hz `queue_free()`/`add_child()` churn), and cached puddle sky-reflection updates.

### 2. Anti-Bloom & Snow Color Grading (Rider Visibility Fixed!)
- **Tamed HDR Bloom:** Raised `glow_hdr_threshold` (`1.05` → **`1.48–1.52`**), reduced `glow_bloom` (`0.10` → **`0.02`**), lowered default bloom tier (`2` → **`1`**), and reduced `clear` / `alpine_snow` / `valley_fog` sun energy & exposure.
- **Per-Map Color Grading Recalibrated:** Kept all 6 unique cinematic film grades & Kelvin temperatures while lowering highlights and brightening cool-slate shadows so snow slopes retain crisp blue-grey contours instead of clipped white glare.
- **Rider Pops on Snow:**
  - Anchored bright white jersey/helmet luminance & added a **figure-ground dark silhouette rim contour** in `rider_fabric_pbr.gdshader` scaled by `weather_snow_cover`.
  - Added a grounded soft-radial **`ContactShadowBlob`** under the bike frame in `BikeRigDriver.gd`.
  - Toned road snow cooler while carving dark packed dirt/slush racing ruts in `road_wet_puddles.gdshader`.

### 3. Deep Multi-Stage Controller Haptics (Xbox & PlayStation)
Rewrote `ControllerHaptics.gd` with a **zero-allocation priority step-sequence engine**:
- **Obstacle, Wall & Guardrail Collisions:** Soft B-net elastic damped bounce vs hard tree/rock/wall 3-stage impact slam.
- **Rival Bike-to-Bike Bumps:** Double-thud frame-clash impulse.
- **Progressive Braking & Drift:** Crisp front disc-rotor bite + ABS pulse modulation on loose/wet surfaces, deep rear tire-skid rumble, and 12 Hz alternating handbrake drift slide.
- **Combat (Outgoing & Incoming):** Instant arm/leg snap on punch/kick swings, 3-stage punch crack vs heavy kick knockback on hits, staggered double-jolt when punched by an opponent, and massive side-slam when kicked by an opponent.
- **Bunny Hop, Landing, Crash, Checkpoint & Countdown:** Layered tactile dual-motor waveforms.

### 4. Installer Hygiene
- Switched Inno Setup `LicenseFile` to plain-text `LICENSES.txt` (no raw Markdown in wizard).
- Removed dormant `override.cfg` install-dir write from `GraphicsQualityManager.gd`.

---

## Verification Summary
- **Automated Audit:** **`375/375 PASS`** (0 failures — includes VRAM compression, bloom threshold, snow silhouette & full haptics checks)
- **Live `1280×720` Benchmark (6-rider race, Intel Iris Xe):** **57–60 FPS** (`16.66–17.54 mspf`), **zero shader/script errors**
- **Staged EXE Smoke Test:** `60 / 57 FPS`, exit `0`
- **Installer Acceptance Test:** Silent install (`EXIT=0`) → installed launch (**`59 FPS / 16.94 mspf`**, exit `0`) → silent uninstall (`EXIT=0`, install folder removed, `%APPDATA%\Godot\app_userdata\Downhill Racing 2027\` preserved)

---

## SHA-256 Checksum

```text
649e90b5c252a03b995aacfe5d922f7dcc0391d91300027e43d744a992b33d57  DownhillRacing2027-Setup-1.0.1-win64.exe
```
