# Downhill Racing 2027 — Release v1.0.0 (Windows x64)

![Downhill Racing 2027 v1.0.0 Banner](https://github.com/TASIN8787/Downhill-Racing-2027/releases/download/v1.0.0/github_banner_hero.png)

Welcome to the initial full Windows x64 release of **Downhill Racing 2027** — a native 3D downhill mountain-bike racing game built in **Godot 4.8** with **Jolt Physics 3D**, 6 distinct global endurance tracks, physics-driven rider biomechanics, 24/7 free worldwide online multiplayer, and full Xbox & PlayStation controller support.

---

## How to Install

Because the full game package is **3.38 GB compressed** (exceeding GitHub Releases' 2.0 GiB per-file limit), the Inno Setup 6 installer is cleanly spanned across 3 files:

1. Download **all 3 files** into the **same folder**:
   - `DownhillRacing2027-Setup-1.0.0-win64.exe` (`2.29 MB`)
   - `DownhillRacing2027-Setup-1.0.0-win64-1.bin` (`1,809.69 MB`)
   - `DownhillRacing2027-Setup-1.0.0-win64-2.bin` (`1,565.03 MB`)
2. Run **`DownhillRacing2027-Setup-1.0.0-win64.exe`**. (Per-user install by default — no administrator privileges required.)
3. Launch from the Start Menu or Desktop shortcut:
   - **Downhill Racing 2027** — Default `GL Compatibility` mode (**56–60 FPS** at `1280×720` on Intel Iris Xe).
   - **Downhill Racing 2027 (Ultra RTX Forward+)** — Dedicated NVIDIA RTX / AMD RX GPUs (`Forward+`, SSAO, SSIL, SDFGI, volumetric fog).

> **Windows SmartScreen Notice:** This release is **unsigned** (no paid EV code-signing certificate). Windows SmartScreen may show *"Windows protected your PC / Unknown publisher"* — verify the SHA-256 hashes below before clicking *More info → Run anyway*.

---

## What's Included in v1.0.0

- **6 Global Endurance Tracks (5.3 – 7.2 km):** Argentina, Bangladesh, Brazil, India, Italy, and England — continuous mountain worlds, zero voids, soft & hard guardrails, Start Gate launch chutes, World Cup Finish Arenas, dynamic weather, and zero shattered foliage or road intrusions.
- **Physics-Driven Riding & Biomechanics:** Coupled drivetrain pedaling vs freewheel coasting, standing sprint & stamina bar, front/rear braking weight transfer, wheelie/manual, stoppie/endo, handbrake drift, mid-air whip/superman/360° spins, punch/kick combat, analytical 2-bone IK across all 6 rider/bike pairs, and an 11-body Jolt 3D crash ragdoll.
- **24/7 Free Worldwide Online Multiplayer (Supabase Cloud):** Shareable `DH-XXXX` room codes (zero port forwarding), live public lobby browser, 18 Hz WebSocket state & combat sync, plus local LAN ENet fallback.
- **New Bike Emblem Icon & Full Brand UI/UX:** Stylized downhill mountain-bike app/taskbar icon, Carbon Dark / Neon Cyan / Volt Yellow design system, dual minimap + live elevation profile, radial speedometer + stamina arc, cadence/heart-rate/power telemetry, Pause Menu, and 3D Orbit Garage.
- **Display, Graphics & Audio Settings:** Resolution presets (`1280×720`–`2560×1440`), Windowed / Borderless / Fullscreen, Anisotropic Filtering (`Off`–`16x`), Anti-Aliasing (`Off`/`FXAA`/`MSAA 2x`/`4x`), per-map cinematic color grading + live White Balance, 25-clip procedural audio engine, and controller haptics.
- **Full Gamepad Support:** Native Xbox & PlayStation bindings across gameplay and every menu.

---

## Verification & Quality Summary

- **Automated Audit:** **371/371 PASS** (0 failures)
- **Live Performance (`1280×720`, 6-rider race, Intel Iris Xe):** **56–60 FPS** (`16.66–17.85 mspf`)
- **Staged EXE & Installer Acceptance Test:** Silent install → launch → live rendering → clean uninstall verified (`%APPDATA%\Godot\app_userdata\Downhill Racing 2027\` preserved)
- **Known Minor Note:** Startup logs 4 harmless `ERROR: Parameter "material" is null.` lines on GLES3 during empty mesh initialization with zero crashes or gameplay impact.

---

## SHA-256 Checksums

```text
139b6b38949777412d20b8d0caff361e46fa27732bef01cf7e630ecbc17aaa76  DownhillRacing2027-Setup-1.0.0-win64.exe
8bc12b3346cfd9bd28b08ee5424b71e5b18a7608b335cedda8fa14b123a0cece  DownhillRacing2027-Setup-1.0.0-win64-1.bin
21ee4ad54bebd873befab6f47a6202836d9f464f0e3ac1cf9bbf9ac6502f68de  DownhillRacing2027-Setup-1.0.0-win64-2.bin
```

*(Unpacked `DownhillRacing2027.exe` SHA-256: `8bffa9bc9a08659c9a243f2cb23a8d6cb5882508ad8f0a475d3b5d49353f7765`)*
