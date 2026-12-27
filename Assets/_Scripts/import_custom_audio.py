#!/usr/bin/env python3
"""
Custom Audio Mastering Pipeline for Downhill Racing 2027.
Processes all 16 source files from the user-supplied sound folder into
tight, normalized, click-free MP3 BGM tracks & WAV SFX / Voice assets
inside GodotProject/assets/audio/.
"""

import os
import subprocess
import sys
import wave
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt, resample_poly

SRC_DIR = Path(r"c:\Users\tasin\Downloads\485\sound effects and background music")
OUT_DIR = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject\assets\audio")
TARGET_SR = 44100


def find_src(prefix: str) -> Path:
    matches = [p for p in SRC_DIR.iterdir() if p.name.lower().startswith(prefix.lower())]
    if not matches:
        raise FileNotFoundError(f"Missing source audio starting with '{prefix}' in {SRC_DIR}")
    return matches[0]


def read_wav_stereo(path: Path) -> tuple[np.ndarray, int]:
    with wave.open(str(path), "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        sw = w.getsampwidth()
        nf = w.getnframes()
        raw = w.readframes(nf)
    if sw == 2:
        x = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    elif sw == 4:
        x = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2147483648.0
    else:
        raise ValueError(f"Unsupported sample width {sw} in {path}")
    if ch == 1:
        x = np.stack([x, x], axis=1)
    else:
        x = x.reshape(-1, ch)[:, :2]
    return x, sr


def to_target_sr(x: np.ndarray, sr: int) -> np.ndarray:
    if sr == TARGET_SR:
        return x
    from math import gcd
    g = gcd(sr, TARGET_SR)
    up = TARGET_SR // g
    down = sr // g
    left = resample_poly(x[:, 0], up, down)
    right = resample_poly(x[:, 1], up, down)
    return np.stack([left, right], axis=1).astype(np.float32)


def soft_limit(x: np.ndarray, ceiling: float = 0.94) -> np.ndarray:
    peak = float(np.max(np.abs(x)) + 1e-12)
    if peak <= ceiling:
        return x
    return np.tanh(x / ceiling) * ceiling


def normalize_peak_db(x: np.ndarray, target_db: float, use_limiter: bool = False) -> np.ndarray:
    peak = float(np.max(np.abs(x)) + 1e-12)
    gain = (10.0 ** (target_db / 20.0)) / peak
    y = x * gain
    if use_limiter:
        y = soft_limit(y, 10.0 ** (target_db / 20.0))
    return np.clip(y, -0.99, 0.99).astype(np.float32)


def apply_fades(x: np.ndarray, fade_in_s: float, fade_out_s: float, sr: int = TARGET_SR) -> np.ndarray:
    y = x.copy()
    n_in = min(int(fade_in_s * sr), len(y) // 2)
    n_out = min(int(fade_out_s * sr), len(y) // 2)
    if n_in > 0:
        curve = np.sin(np.linspace(0.0, np.pi * 0.5, n_in, dtype=np.float32))[:, None]
        y[:n_in] *= curve
    if n_out > 0:
        curve = np.cos(np.linspace(0.0, np.pi * 0.5, n_out, dtype=np.float32))[:, None]
        y[-n_out:] *= curve
    return y


def make_equal_power_loop(x: np.ndarray, xfade_s: float, sr: int = TARGET_SR) -> np.ndarray:
    xf = min(int(xfade_s * sr), len(x) // 3)
    if xf < 16:
        return x
    t = np.linspace(0.0, np.pi * 0.5, xf, dtype=np.float32)[:, None]
    fade_out = np.cos(t)
    fade_in = np.sin(t)
    head = x[:xf]
    body = x[xf:-xf]
    tail = x[-xf:]
    seam = tail * fade_out + head * fade_in
    return np.concatenate([seam, body], axis=0).astype(np.float32)


def highpass(x: np.ndarray, cutoff_hz: float, sr: int = TARGET_SR) -> np.ndarray:
    sos = butter(2, cutoff_hz, btype="highpass", fs=sr, output="sos")
    return np.stack([sosfilt(sos, x[:, 0]), sosfilt(sos, x[:, 1])], axis=1).astype(np.float32)


def lowpass(x: np.ndarray, cutoff_hz: float, sr: int = TARGET_SR) -> np.ndarray:
    sos = butter(2, cutoff_hz, btype="lowpass", fs=sr, output="sos")
    return np.stack([sosfilt(sos, x[:, 0]), sosfilt(sos, x[:, 1])], axis=1).astype(np.float32)


def slice_sec(x: np.ndarray, t0: float, t1: float, sr: int) -> np.ndarray:
    i0 = max(0, int(round(t0 * sr)))
    i1 = min(len(x), int(round(t1 * sr)))
    return x[i0:i1].copy()


def write_wav_stereo(path: Path, x: np.ndarray, sr: int = TARGET_SR) -> None:
    y = np.clip(x, -1.0, 1.0)
    pcm = (y * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    dur = len(x) / sr
    pk_db = 20.0 * np.log10(float(np.max(np.abs(y))) + 1e-12)
    rms_db = 20.0 * np.log10(float(np.sqrt(np.mean(y * y))) + 1e-12)
    print(f"[WAV] {path.name:28s}  {dur:5.2f}s  {path.stat().st_size // 1024:5d} KB  peak={pk_db:5.1f}dB  rms={rms_db:5.1f}dB")


def process_bgm_mp3(src_path: Path, out_path: Path) -> None:
    # Probe duration with ffprobe so fade-out starts cleanly 1.5s before end
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "default=noprint_wrappers=1:nokey=1", str(src_path)],
        capture_output=True, text=True, check=True
    )
    dur = float(probe.stdout.strip())
    fade_out_st = max(1.0, dur - 1.5)
    af = f"loudnorm=I=-14:TP=-1.5:LRA=11,afade=t=in:st=0:d=0.5,afade=t=out:st={fade_out_st:.2f}:d=1.5"
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-i", str(src_path),
        "-af", af,
        "-ar", str(TARGET_SR),
        "-ac", "2",
        "-c:a", "libmp3lame",
        "-b:a", "192k",
        str(out_path),
    ]
    subprocess.run(cmd, check=True)
    print(f"[MP3] {out_path.name:28s}  {dur:5.1f}s  {out_path.stat().st_size // 1024:5d} KB  (from {src_path.name})")


def main() -> int:
    if not SRC_DIR.exists():
        print(f"ERROR: Source directory not found: {SRC_DIR}", file=sys.stderr)
        return 1
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Remove old synthesized BGM WAVs so only new real BGM tracks ship
    for old_bgm in ["bgm_menu_anthem.wav", "bgm_race_adrenaline.wav", "bgm_race_summit_dnb.wav"]:
        for suffix in ["", ".import"]:
            p = OUT_DIR / (old_bgm + suffix)
            if p.exists():
                p.unlink()
                print(f"[DEL] Removed legacy {p.name}")

    # 2. Process 4 BGM MP3 tracks
    for i in range(1, 5):
        src = find_src(f"Bgm{i}.mp3")
        dst = OUT_DIR / f"bgm_track_0{i}.mp3"
        process_bgm_mp3(src, dst)

    # 3. Zero-latency trimmed One-Shot SFX
    x, sr = read_wav_stereo(find_src("punch_sound_effect_i"))
    seg = to_target_sr(slice_sec(x, 0.055, 0.62, sr), sr)
    seg = normalize_peak_db(apply_fades(seg, 0.004, 0.025), -1.2)
    write_wav_stereo(OUT_DIR / "sfx_punch_hit.wav", seg)

    x, sr = read_wav_stereo(find_src("kicking_a_bike_sound"))
    seg = to_target_sr(slice_sec(x, 0.440, 1.05, sr), sr)
    seg = normalize_peak_db(apply_fades(seg, 0.004, 0.025), -1.2)
    write_wav_stereo(OUT_DIR / "sfx_kick_hit.wav", seg)

    x_col, sr_col = read_wav_stereo(find_src("Bike_collition"))
    seg = to_target_sr(slice_sec(x_col, 1.330, 2.25, sr_col), sr_col)
    seg = normalize_peak_db(apply_fades(seg, 0.004, 0.04), -1.2)
    write_wav_stereo(OUT_DIR / "sfx_bike_collision.wav", seg)

    # Inspired softer bump/rub variant from Bike_collition
    seg_bump = to_target_sr(slice_sec(x_col, 1.335, 1.82, sr_col), sr_col)
    seg_bump = lowpass(seg_bump, 2800.0)
    seg_bump = normalize_peak_db(apply_fades(seg_bump, 0.004, 0.035), -4.2)
    write_wav_stereo(OUT_DIR / "sfx_bike_bump.wav", seg_bump)

    x_air, sr_air = read_wav_stereo(find_src("bike_chain_mid_air"))
    seg = to_target_sr(slice_sec(x_air, 0.350, 1.72, sr_air), sr_air)
    seg = normalize_peak_db(apply_fades(seg, 0.015, 0.08), -2.5)
    write_wav_stereo(OUT_DIR / "sfx_bike_midair_launch.wav", seg)

    x_rain, sr_rain = read_wav_stereo(find_src("rain_and_thunder_loo"))
    # Inspired isolated thunder crack stinger
    seg_th = to_target_sr(slice_sec(x_rain, 4.35, 10.60, sr_rain), sr_rain)
    seg_th = normalize_peak_db(apply_fades(seg_th, 0.15, 0.80), -2.0)
    write_wav_stereo(OUT_DIR / "sfx_thunder_crack.wav", seg_th)

    # 4. Seamless Equal-Power Crossfade Continuous Loops
    x_ped, sr_ped = read_wav_stereo(find_src("mountain_padal_bike"))
    seg = to_target_sr(slice_sec(x_ped, 0.40, 14.60, sr_ped), sr_ped)
    seg = highpass(seg, 60.0)
    # Boost softly with gentle limiter so chain/pedal clicks stay crisp & audible
    seg = normalize_peak_db(seg, -3.5, use_limiter=True)
    seg = make_equal_power_loop(seg, 0.80)
    write_wav_stereo(OUT_DIR / "sfx_bike_ride_loop.wav", seg)

    # Pure rain-only segment (19.0s..29.5s verified zero thunder peaks)
    seg = to_target_sr(slice_sec(x_rain, 19.00, 29.50, sr_rain), sr_rain)
    seg = highpass(seg, 85.0)
    seg = normalize_peak_db(seg, -6.0)
    seg = make_equal_power_loop(seg, 1.00)
    write_wav_stereo(OUT_DIR / "sfx_rain_loop.wav", seg)

    # Full storm rain + rolling thunder loop
    seg = to_target_sr(slice_sec(x_rain, 0.40, 29.50, sr_rain), sr_rain)
    seg = normalize_peak_db(seg, -1.5)
    seg = make_equal_power_loop(seg, 1.50)
    write_wav_stereo(OUT_DIR / "sfx_rain_thunder_loop.wav", seg)

    # Mid-air sustained chain loop
    seg = to_target_sr(slice_sec(x_air, 0.46, 1.54, sr_air), sr_air)
    seg = normalize_peak_db(seg, -4.0)
    seg = make_equal_power_loop(seg, 0.24)
    write_wav_stereo(OUT_DIR / "sfx_bike_midair_loop.wav", seg)

    # 5. Zero-Latency Mastered Voice Dialogues & Race Announcements
    voice_specs = [
        ("Male_character_sayin", 0.58, 2.35, "sfx_voice_male_pass.wav"),
        ("female_character_say_#2", 0.54, 2.25, "sfx_voice_female_pass.wav"),
        ("Male_character_yelli", 0.08, 1.65, "sfx_voice_male_combat.wav"),
        ("female_character_say_#1", 0.05, 1.15, "sfx_voice_female_combat.wav"),
        ("game_voice_you_win", 0.01, 1.25, "sfx_voice_you_win.wav"),
    ]
    for pref, t0, t1, out_nm in voice_specs:
        xv, srv = read_wav_stereo(find_src(pref))
        seg = to_target_sr(slice_sec(xv, t0, t1, srv), srv)
        seg = highpass(seg, 75.0)
        seg = normalize_peak_db(apply_fades(seg, 0.008, 0.035), -1.5)
        write_wav_stereo(OUT_DIR / out_nm, seg)

    # Precision-sliced 3-2-1-GO countdown voice clips
    x_cd, sr_cd = read_wav_stereo(find_src("race_starting_3,2,1"))
    cd_slices = [
        (0.35, 1.05, "sfx_voice_cd_3.wav"),
        (1.28, 1.98, "sfx_voice_cd_2.wav"),
        (2.25, 3.05, "sfx_voice_cd_1.wav"),
        (3.45, 4.35, "sfx_voice_cd_go.wav"),
    ]
    for t0, t1, out_nm in cd_slices:
        seg = to_target_sr(slice_sec(x_cd, t0, t1, sr_cd), sr_cd)
        seg = highpass(seg, 80.0)
        seg = normalize_peak_db(apply_fades(seg, 0.006, 0.030), -1.5)
        write_wav_stereo(OUT_DIR / out_nm, seg)

    print("SUCCESS: All custom BGM, SFX, loops, and voice clips mastered!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
