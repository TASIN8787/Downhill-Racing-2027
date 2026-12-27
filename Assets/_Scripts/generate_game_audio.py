"""Synthesize 44.1 kHz 16-bit PCM .wav BGM tracks (Downhill Domination 2003-inspired
extreme-sports rock/breakbeat/DnB) and 22 layered physics, combat, stunt, crowd & UI SFX.
All loop files are seamlessly crossfaded at loop boundaries; zero clipping (peak <= 0.92).
"""
from __future__ import annotations

import math
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100
OUT_DIR = Path(r"C:\Antigravity\Downhill Racing 2027\GodotProject\assets\audio")
OUT_DIR.mkdir(parents=True, exist_ok=True)
RNG = np.random.default_rng(202703)


def _bp(x: np.ndarray, lo: float, hi: float, order: int = 3) -> np.ndarray:
    nyq = SR * 0.5
    sos = butter(order, [max(20.0, lo) / nyq, min(nyq - 50.0, hi) / nyq], btype="bandpass", output="sos")
    return sosfilt(sos, x)


def _lp(x: np.ndarray, cutoff: float, order: int = 3) -> np.ndarray:
    nyq = SR * 0.5
    sos = butter(order, min(nyq - 50.0, max(20.0, cutoff)) / nyq, btype="lowpass", output="sos")
    return sosfilt(sos, x)


def _hp(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    nyq = SR * 0.5
    sos = butter(order, max(20.0, cutoff) / nyq, btype="highpass", output="sos")
    return sosfilt(sos, x)


def _make_seamless_loop(x: np.ndarray, xfade_s: float = 0.08) -> np.ndarray:
    n_xf = min(int(xfade_s * SR), len(x) // 6)
    if n_xf <= 16:
        return x
    head = x[:n_xf].copy()
    tail = x[-n_xf:].copy()
    t = np.linspace(0.0, 1.0, n_xf, dtype=np.float32)
    # Equal-power crossfade tail into head, trim tail
    out = x[:-n_xf].copy()
    out[:n_xf] = head * np.sin(t * math.pi * 0.5) + tail * np.cos(t * math.pi * 0.5)
    return out


def _save_wav(name: str, data: np.ndarray, peak: float = 0.88, stereo: bool = False) -> None:
    x = np.asarray(data, dtype=np.float32)
    if x.ndim == 1:
        x = x - float(np.mean(x))
        mx = float(np.max(np.abs(x))) + 1e-8
        x = x * (peak / mx) if mx > 0.0 else x
        if stereo:
            x = np.stack([x, x], axis=1)
    else:
        for ch in range(x.shape[1]):
            x[:, ch] -= float(np.mean(x[:, ch]))
        mx = float(np.max(np.abs(x))) + 1e-8
        x = x * (peak / mx) if mx > 0.0 else x
    pcm = np.clip(x * 32767.0, -32767.0, 32767.0).astype(np.int16)
    p = OUT_DIR / name
    wavfile.write(str(p), SR, pcm)
    print(f"[AUDIO] {name:28s} {len(pcm)/SR:5.2f}s  ({p.stat().st_size // 1024:4d} KB)")


def _dist_power_chord(freq: float, dur: float, drive: float = 5.2, bright: float = 2800.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    # Root + 5th + Octave slight detune (thick rock guitar stack!)
    freqs = [freq, freq * 1.498, freq * 2.002, freq * 0.997]
    w = np.zeros(n, dtype=np.float32)
    for fi, f in enumerate(freqs):
        ph = 2.0 * math.pi * f * t + fi * 0.37
        saw = 2.0 * ((ph / (2.0 * math.pi)) % 1.0) - 1.0
        w += saw * (0.42 if fi == 0 else (0.30 if fi == 1 else 0.16))
    # Tube overdrive + cab speaker LP/HP
    w = np.tanh(w * drive)
    w = _bp(w, 120.0, bright, order=2)
    env = np.minimum(1.0, t / 0.006) * np.exp(-t * 3.8)
    # Crisp palm-mute tail fade
    rel = np.minimum(1.0, (dur - t) / 0.025)
    return (w * env * np.clip(rel, 0.0, 1.0)).astype(np.float32)


def _drum_kick(dur: float = 0.24) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    f = 46.0 + 135.0 * np.exp(-t * 34.0)
    ph = 2.0 * math.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * 14.0)
    click = _hp(RNG.standard_normal(n).astype(np.float32), 2000.0) * np.exp(-t * 120.0) * 0.35
    return np.tanh((body * 1.3 + click) * 1.4)


def _drum_snare(dur: float = 0.20) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    tone = np.sin(2.0 * math.pi * (195.0 - 55.0 * t / dur) * t) * np.exp(-t * 28.0) * 0.65
    noise = _bp(RNG.standard_normal(n).astype(np.float32), 1400.0, 7500.0) * np.exp(-t * 18.0) * 0.95
    return np.tanh((tone + noise) * 1.3)


def _drum_hat(dur: float = 0.065, open_h: bool = False) -> np.ndarray:
    d = dur * (2.6 if open_h else 1.0)
    n = int(d * SR)
    t = np.arange(n, dtype=np.float32) / SR
    nz = _hp(RNG.standard_normal(n).astype(np.float32), 6800.0)
    env = np.exp(-t * (14.0 if open_h else 65.0))
    return (nz * env * 0.45).astype(np.float32)


def _place(buf: np.ndarray, smp: np.ndarray, pos: int, gain: float = 1.0) -> None:
    if pos >= len(buf) or pos < 0:
        return
    end = min(len(buf), pos + len(smp))
    buf[pos:end] += smp[: end - pos] * gain


def synth_bgm_tracks() -> None:
    kick = _drum_kick()
    snare = _drum_snare()
    hat_c = _drum_hat(0.06, False)
    hat_o = _drum_hat(0.08, True)

    # 1. Menu Anthem (128 BPM, 8 bars = 15.0s, aggressive Drop-D riff + stereo double-tracked guitars)
    bpm = 128.0
    step_s = 60.0 / bpm / 4.0  # 16th note
    n_steps = 128  # 8 bars
    tot_n = int(round(n_steps * step_s * SR))
    buf_l = np.zeros(tot_n, dtype=np.float32)
    buf_r = np.zeros(tot_n, dtype=np.float32)
    d2, f2, g2, a2, c3 = 73.42, 87.31, 98.00, 110.00, 130.81
    riff = [
        (0, d2, 2), (3, d2, 2), (6, f2, 2), (8, d2, 2), (10, g2, 2), (12, f2, 2), (14, a2, 2),
        (16, d2, 2), (19, d2, 2), (22, g2, 2), (24, f2, 2), (26, c3, 2), (28, a2, 4),
    ]
    for bar in range(0, n_steps, 32):
        for s_off, fq, dur_st in riff:
            st = bar + s_off
            pos = int(st * step_s * SR)
            c_l = _dist_power_chord(fq, dur_st * step_s * 1.15, 5.4, 2900.0)
            c_r = _dist_power_chord(fq * 1.003, dur_st * step_s * 1.15, 5.0, 2700.0)
            _place(buf_l, c_l, pos, 0.42)
            _place(buf_r, c_r, pos, 0.34)
            _place(buf_l, c_r, pos + 180, 0.18)
            _place(buf_r, c_l, pos + 180, 0.24)
            # Driving bass octave underneath
            t_b = np.arange(int(dur_st * step_s * SR), dtype=np.float32) / SR
            bass = np.tanh(np.sin(2.0 * math.pi * fq * 0.5 * t_b + 0.3 * np.sin(4.0 * math.pi * fq * 0.5 * t_b)) * 2.1)
            bass *= np.exp(-t_b * 2.6)
            _place(buf_l, bass, pos, 0.38)
            _place(buf_r, bass, pos, 0.38)
    for st in range(n_steps):
        pos = int(st * step_s * SR)
        m = st % 16
        if m in (0, 6, 8, 14):
            _place(buf_l, kick, pos, 0.72); _place(buf_r, kick, pos, 0.72)
        if m in (4, 12):
            _place(buf_l, snare, pos, 0.58); _place(buf_r, snare, pos, 0.58)
        if m % 2 == 0:
            hh = hat_o if m == 10 else hat_c
            _place(buf_l, hh, pos, 0.28); _place(buf_r, hh, pos, 0.32)
    stereo_menu = np.stack([_make_seamless_loop(buf_l, 0.05), _make_seamless_loop(buf_r, 0.05)], axis=1)
    _save_wav("bgm_menu_anthem.wav", stereo_menu, peak=0.84, stereo=True)

    # 2. Race Adrenaline Rock/Breakbeat (148 BPM, 8 bars = ~12.97s)
    bpm = 148.0
    step_s = 60.0 / bpm / 4.0
    n_steps = 128
    tot_n = int(round(n_steps * step_s * SR))
    buf_l = np.zeros(tot_n, dtype=np.float32)
    buf_r = np.zeros(tot_n, dtype=np.float32)
    e2, g2, a2, b2, d3 = 82.41, 98.00, 110.00, 123.47, 146.83
    prog = [e2, e2, g2, a2, e2, e2, b2, a2]
    for bar_i in range(8):
        fq = prog[bar_i]
        for s_off in (0, 2, 3, 6, 8, 10, 12, 14):
            st = bar_i * 16 + s_off
            pos = int(st * step_s * SR)
            fq_now = d3 if (bar_i == 7 and s_off >= 12) else fq
            accent = 1.0 if s_off in (0, 6, 12) else 0.62
            cl = _dist_power_chord(fq_now, step_s * 1.65, 6.2, 3400.0)
            cr = _dist_power_chord(fq_now * 1.003, step_s * 1.65, 5.8, 3200.0)
            _place(buf_l, cl, pos, 0.36 * accent); _place(buf_r, cr, pos, 0.36 * accent)
        # Punchy synth hook on upper octave
        hook_fq = fq * 4.0
        for s_off in (0, 3, 6, 10, 14):
            pos = int((bar_i * 16 + s_off) * step_s * SR)
            tn = int(step_s * 1.8 * SR)
            tt = np.arange(tn, dtype=np.float32) / SR
            lead = np.tanh((np.sin(2.0 * math.pi * hook_fq * tt) + 0.5 * np.sin(4.0 * math.pi * hook_fq * tt)) * 2.2)
            lead *= np.exp(-tt * 9.0) * 0.14
            _place(buf_l, lead, pos, 0.9); _place(buf_r, lead, pos + 260, 0.9)
    for st in range(n_steps):
        pos = int(st * step_s * SR)
        m = st % 16
        if m in (0, 3, 8, 10):
            _place(buf_l, kick, pos, 0.80); _place(buf_r, kick, pos, 0.80)
        if m in (4, 12, 15 if (st // 16) % 2 == 1 else -1):
            _place(buf_l, snare, pos, 0.66); _place(buf_r, snare, pos, 0.66)
        _place(buf_l, hat_o if m in (2, 10) else hat_c, pos, 0.24 if m % 2 == 0 else 0.13)
        _place(buf_r, hat_o if m in (2, 10) else hat_c, pos, 0.26 if m % 2 == 0 else 0.15)
    stereo_rock = np.stack([_make_seamless_loop(buf_l, 0.04), _make_seamless_loop(buf_r, 0.04)], axis=1)
    _save_wav("bgm_race_adrenaline.wav", stereo_rock, peak=0.86, stereo=True)

    # 3. Summit Fast Breakbeat / Drum & Bass (166 BPM, 8 bars = ~11.57s)
    bpm = 166.0
    step_s = 60.0 / bpm / 4.0
    n_steps = 128
    tot_n = int(round(n_steps * step_s * SR))
    buf_l = np.zeros(tot_n, dtype=np.float32)
    buf_r = np.zeros(tot_n, dtype=np.float32)
    t_all = np.arange(tot_n, dtype=np.float32) / SR
    notes = [55.0, 55.0, 65.41, 61.74, 49.00, 49.00, 55.0, 73.42]
    bar_len = tot_n // 8
    reese = np.zeros(tot_n, dtype=np.float32)
    for bi, f0 in enumerate(notes):
        s0, s1 = bi * bar_len, min(tot_n, (bi + 1) * bar_len)
        tt = np.arange(s1 - s0, dtype=np.float32) / SR
        w1 = 2.0 * ((f0 * tt) % 1.0) - 1.0
        w2 = 2.0 * ((f0 * 1.012 * tt) % 1.0) - 1.0
        w3 = np.sin(2.0 * math.pi * f0 * tt)
        reese[s0:s1] = _lp(np.tanh((w1 + w2 + w3 * 1.1) * 1.8), 720.0) * (0.72 + 0.28 * np.sin(2.0 * math.pi * 2.75 * tt))
    buf_l += reese * 0.42
    buf_r += reese * 0.42
    for st in range(n_steps):
        pos = int(st * step_s * SR)
        m = st % 16
        if m in (0, 10):
            _place(buf_l, kick, pos, 0.85); _place(buf_r, kick, pos, 0.85)
        if m in (4, 12, 7 if (st // 16) % 2 == 1 else -1):
            _place(buf_l, snare, pos, 0.68); _place(buf_r, snare, pos, 0.68)
        _place(buf_l, hat_c, pos, 0.25 if m % 2 == 0 else 0.14)
        _place(buf_r, hat_c, pos, 0.28 if m % 2 == 0 else 0.16)
        if m in (0, 3, 6, 9, 12, 14):
            bf = notes[(st // 16) % 8] * (4.0 if m % 6 == 0 else 3.0)
            tn = int(step_s * 1.5 * SR)
            tt = np.arange(tn, dtype=np.float32) / SR
            plk = np.sin(2.0 * math.pi * bf * tt) * np.exp(-tt * 14.0) * 0.18
            _place(buf_l, plk, pos, 1.0); _place(buf_r, plk, pos + 160, 1.0)
    stereo_dnb = np.stack([_make_seamless_loop(buf_l, 0.04), _make_seamless_loop(buf_r, 0.04)], axis=1)
    _save_wav("bgm_race_summit_dnb.wav", stereo_dnb, peak=0.85, stereo=True)


def synth_sfx() -> None:
    # --- SEAMLESS LOOPS ---
    # 1. Tire dirt roll
    n = int(2.4 * SR)
    nz = RNG.standard_normal(n).astype(np.float32)
    dirt = _bp(nz, 180.0, 2100.0) * 0.65 + _lp(nz, 140.0) * 0.60
    grit = (RNG.random(n) > 0.996).astype(np.float32)
    grit = _bp(grit, 1200.0, 4800.0) * 1.8
    _save_wav("sfx_tire_dirt_loop.wav", _make_seamless_loop(dirt + grit, 0.12), peak=0.80)

    # 2. Tire wet mud squelch
    mud_raw = RNG.standard_normal(n).astype(np.float32)
    t = np.arange(n, dtype=np.float32) / SR
    lfo = 0.65 + 0.35 * np.sin(2.0 * math.pi * 6.5 * t)
    mud = _bp(mud_raw, 280.0, 1450.0) * lfo + _bp(mud_raw, 2200.0, 5600.0) * 0.38
    _save_wav("sfx_tire_mud_loop.wav", _make_seamless_loop(mud, 0.12), peak=0.82)

    # 3. Tire snow crunch
    snow_raw = RNG.standard_normal(n).astype(np.float32)
    snow = _bp(snow_raw, 900.0, 5200.0) * (0.7 + 0.3 * np.sin(2.0 * math.pi * 9.0 * t))
    _save_wav("sfx_tire_snow_loop.wav", _make_seamless_loop(snow, 0.12), peak=0.78)

    # 4. Angry-Bee MTB high-engagement rear freewheel hub clicker!
    hn = int(1.0 * SR)
    hub = np.zeros(hn, dtype=np.float32)
    clicks_per_sec = 46
    interval = hn // clicks_per_sec
    cn = int(0.011 * SR)
    ct = np.arange(cn, dtype=np.float32) / SR
    tick = (np.sin(2.0 * math.pi * 4100.0 * ct) * 0.6 + np.sin(2.0 * math.pi * 7350.0 * ct) * 0.4) * np.exp(-ct * 460.0)
    tick += _hp(RNG.standard_normal(cn).astype(np.float32), 3500.0) * np.exp(-ct * 600.0) * 0.55
    for k in range(clicks_per_sec):
        _place(hub, tick, k * interval, 0.85 if k % 2 == 0 else 0.72)
    _save_wav("sfx_freewheel_hub_loop.wav", _make_seamless_loop(hub, 0.04), peak=0.80)

    # 5. Wind rush
    wn = int(2.6 * SR)
    wt = np.arange(wn, dtype=np.float32) / SR
    w_nz = RNG.standard_normal(wn).astype(np.float32)
    wind = _bp(w_nz, 180.0, 950.0) * (0.72 + 0.28 * np.sin(2.0 * math.pi * 0.8 * wt)) + _lp(w_nz, 220.0) * 0.5
    _save_wav("sfx_wind_rush_loop.wav", _make_seamless_loop(wind, 0.18), peak=0.76)

    # 6. Brake / Handbrake gravel skid
    sn = int(1.6 * SR)
    s_nz = RNG.standard_normal(sn).astype(np.float32)
    skid = _bp(s_nz, 850.0, 4200.0) * 0.9 + _bp(s_nz, 180.0, 620.0) * 0.45
    _save_wav("sfx_brake_skid_loop.wav", _make_seamless_loop(skid, 0.10), peak=0.85)

    # 7. Crowd cheering loop (start gate & finish arena!)
    crn = int(3.0 * SR)
    crt = np.arange(crn, dtype=np.float32) / SR
    c_nz = RNG.standard_normal(crn).astype(np.float32)
    crowd = (
        _bp(c_nz, 260.0, 900.0) * (0.75 + 0.25 * np.sin(2.0 * math.pi * 1.3 * crt))
        + _bp(c_nz, 950.0, 2600.0) * (0.65 + 0.35 * np.sin(2.0 * math.pi * 2.1 * crt + 0.8))
    )
    _save_wav("sfx_crowd_cheer_loop.wav", _make_seamless_loop(crowd, 0.20), peak=0.75)

    # --- ONE-SHOTS ---
    # 8. Heavy suspension landing thud
    ln = int(0.45 * SR); lt = np.arange(ln, dtype=np.float32) / SR
    thud = np.sin(2.0 * math.pi * np.cumsum(92.0 * np.exp(-lt * 10.0) + 36.0) / SR) * np.exp(-lt * 10.5)
    crunch = _bp(RNG.standard_normal(ln).astype(np.float32), 200.0, 2200.0) * np.exp(-lt * 18.0) * 0.48
    _save_wav("sfx_landing_thud.wav", np.tanh((thud + crunch) * 1.4), peak=0.90)

    # 9. Fork air-suspension compression hiss
    shn = int(0.26 * SR); sht = np.arange(shn, dtype=np.float32) / SR
    hiss = _bp(RNG.standard_normal(shn).astype(np.float32), 2400.0, 8200.0) * np.sin(np.clip(sht / 0.26, 0.0, 1.0) * math.pi)
    _save_wav("sfx_susp_hiss.wav", hiss, peak=0.72)

    # 10. Bunny-hop spring pop
    hn2 = int(0.20 * SR); ht2 = np.arange(hn2, dtype=np.float32) / SR
    hop = np.sin(2.0 * math.pi * np.cumsum(110.0 + 180.0 * ht2 / 0.20) / SR) * np.exp(-ht2 * 18.0)
    _save_wav("sfx_hop_pop.wav", hop, peak=0.80)

    # 11. Stunt whoosh
    stn = int(0.38 * SR); stt = np.arange(stn, dtype=np.float32) / SR
    env_w = np.sin(np.clip(stt / 0.38, 0.0, 1.0) * math.pi) ** 1.3
    whoosh = _bp(RNG.standard_normal(stn).astype(np.float32), 350.0, 2600.0) * env_w
    _save_wav("sfx_stunt_whoosh.wav", whoosh, peak=0.82)

    # 12. Stunt land chime (bright arcade combo ding!)
    cn2 = int(0.50 * SR); ct2 = np.arange(cn2, dtype=np.float32) / SR
    chime = (
        np.sin(2.0 * math.pi * 659.25 * ct2) * np.exp(-ct2 * 6.5) * 0.6
        + np.sin(2.0 * math.pi * 987.77 * ct2) * np.exp(-ct2 * 5.2) * 0.55
        + np.sin(2.0 * math.pi * 1318.5 * ct2) * np.exp(-ct2 * 4.5) * 0.45
    )
    _save_wav("sfx_stunt_land_chime.wav", chime, peak=0.82)

    # 13. Combat swing whoosh
    cwn = int(0.22 * SR); cwt = np.arange(cwn, dtype=np.float32) / SR
    cw = _bp(RNG.standard_normal(cwn).astype(np.float32), 500.0, 3200.0) * (np.sin(cwt / 0.22 * math.pi) ** 1.6)
    _save_wav("sfx_combat_whoosh.wav", cw, peak=0.84)

    # 14. Combat punch/kick crunchy meaty impact
    cin = int(0.30 * SR); cit = np.arange(cin, dtype=np.float32) / SR
    punch = np.sin(2.0 * math.pi * np.cumsum(160.0 * np.exp(-cit * 20.0) + 48.0) / SR) * np.exp(-cit * 14.0)
    slap = _bp(RNG.standard_normal(cin).astype(np.float32), 600.0, 4800.0) * np.exp(-cit * 28.0) * 0.85
    _save_wav("sfx_combat_hit.wav", np.tanh((punch * 1.1 + slap) * 1.7), peak=0.92)

    # 15. Crash metal frame clatter & skid
    crin = int(0.85 * SR); crit = np.arange(crin, dtype=np.float32) / SR
    clang = (np.sin(2.0 * math.pi * 440.0 * crit) + np.sin(2.0 * math.pi * 682.0 * crit) + np.sin(2.0 * math.pi * 1140.0 * crit)) * np.exp(-crit * 8.5) * 0.35
    impact = np.sin(2.0 * math.pi * np.cumsum(110.0 * np.exp(-crit * 14.0) + 32.0) / SR) * np.exp(-crit * 6.0)
    scrape = _bp(RNG.standard_normal(crin).astype(np.float32), 450.0, 4400.0) * np.exp(-crit * 3.8) * 0.72
    _save_wav("sfx_crash_impact.wav", np.tanh((impact + clang + scrape) * 1.5), peak=0.92)

    # 16. Countdown beep (3, 2, 1)
    bn = int(0.24 * SR); bt = np.arange(bn, dtype=np.float32) / SR
    beep = (np.sin(2.0 * math.pi * 523.25 * bt) + 0.3 * np.sin(2.0 * math.pi * 1046.5 * bt)) * np.exp(-bt * 9.0)
    _save_wav("sfx_countdown_beep.wav", beep, peak=0.80)

    # 17. Countdown GO!
    gn = int(0.55 * SR); gt = np.arange(gn, dtype=np.float32) / SR
    go = (np.sin(2.0 * math.pi * 783.99 * gt) + 0.45 * np.sin(2.0 * math.pi * 1567.98 * gt) + 0.25 * np.sin(2.0 * math.pi * 1046.5 * gt)) * np.exp(-gt * 4.5)
    _save_wav("sfx_countdown_go.wav", np.tanh(go * 1.2), peak=0.86)

    # 18. Checkpoint ding
    ckn = int(0.42 * SR); ckt = np.arange(ckn, dtype=np.float32) / SR
    ck = np.sin(2.0 * math.pi * 880.0 * ckt) * np.exp(-ckt * 8.0) + 0.6 * np.sin(2.0 * math.pi * 1174.66 * np.maximum(0.0, ckt - 0.06)) * (ckt > 0.06) * np.exp(-np.maximum(0.0, ckt - 0.06) * 7.0)
    _save_wav("sfx_checkpoint_ding.wav", ck, peak=0.80)

    # 19-21. Crisp Arcade UI ticks
    un = int(0.06 * SR); ut = np.arange(un, dtype=np.float32) / SR
    _save_wav("sfx_ui_hover.wav", np.sin(2.0 * math.pi * 760.0 * ut) * np.exp(-ut * 65.0), peak=0.45)
    un2 = int(0.09 * SR); ut2 = np.arange(un2, dtype=np.float32) / SR
    _save_wav("sfx_ui_click.wav", (np.sin(2.0 * math.pi * 920.0 * ut2) + 0.35 * np.sin(2.0 * math.pi * 1840.0 * ut2)) * np.exp(-ut2 * 45.0), peak=0.65)
    un3 = int(0.18 * SR); ut3 = np.arange(un3, dtype=np.float32) / SR
    _save_wav("sfx_ui_confirm.wav", np.sin(2.0 * math.pi * 660.0 * ut3) * np.exp(-ut3 * 18.0) + 0.7 * np.sin(2.0 * math.pi * 1320.0 * ut3) * np.exp(-ut3 * 14.0), peak=0.72)

    # 22. Finish Fanfare chord!
    fn = int(1.65 * SR); ft = np.arange(fn, dtype=np.float32) / SR
    fan = np.zeros(fn, dtype=np.float32)
    for fi, fq in enumerate([261.63, 329.63, 392.00, 523.25, 659.25]):
        st_t = np.maximum(0.0, ft - fi * 0.055)
        gate = (ft >= fi * 0.055).astype(np.float32)
        fan += np.tanh((np.sin(2.0 * math.pi * fq * st_t) + 0.4 * np.sin(4.0 * math.pi * fq * st_t)) * 1.4) * gate * np.exp(-st_t * 1.9) * 0.28
    _save_wav("sfx_finish_fanfare.wav", fan, peak=0.88)


def main() -> None:
    synth_bgm_tracks()
    synth_sfx()
    print(f"[DONE] Generated audio pack -> {OUT_DIR}")


if __name__ == "__main__":
    main()
