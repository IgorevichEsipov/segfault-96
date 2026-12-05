"""SPACE PINBALL '96 — chiptune bed + table SFX (stdlib only).
Writes WAV under audio/music/_src, then ffmpeg → ogg.

    python tools/audio/make_pinball_audio.py
"""
from __future__ import annotations

import math
import os
import random
import struct
import subprocess
import wave

SR = 22050
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MUSIC = os.path.join(ROOT, "audio", "music")
SFX = os.path.join(ROOT, "audio", "sfx")
SRC = os.path.join(MUSIC, "_src")
rng = random.Random(96)


def mtof(m: float) -> float:
    return 440.0 * 2 ** ((m - 69) / 12.0)


def clamp(x: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if x < lo else hi if x > hi else x


def env_at(i: int, n: int, a: float = 0.01, r: float = 0.08) -> float:
    an, rn = int(a * SR), int(r * SR)
    e = 1.0
    if an and i < an:
        e = i / max(an, 1)
    if rn and n > rn and i >= n - rn:
        e *= (n - 1 - i) / max(rn - 1, 1)
    return e


def sq_sample(phase: float, duty: float = 0.5) -> float:
    return 1.0 if (phase % 1.0) < duty else -1.0


def write_wav(path: str, mono: list[float]) -> str:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = bytearray()
        for s in mono:
            v = int(clamp(s) * 32767)
            frames += struct.pack("<hh", v, v)
        w.writeframes(frames)
    return path


def to_ogg(wav_path: str, ogg_path: str) -> None:
    os.makedirs(os.path.dirname(ogg_path), exist_ok=True)
    ffmpeg = "ffmpeg"
    winget_ff = os.path.expandvars(
        r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe"
    )
    # Prefer PATH; fall back to known winget install if present.
    try:
        subprocess.check_call(
            [ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
             "-i", wav_path, "-c:a", "libvorbis", "-q:a", "4", ogg_path]
        )
    except FileNotFoundError:
        found = None
        if os.path.isdir(winget_ff):
            for root, _dirs, files in os.walk(winget_ff):
                if "ffmpeg.exe" in files:
                    found = os.path.join(root, "ffmpeg.exe")
                    break
        if not found:
            raise
        subprocess.check_call(
            [found, "-y", "-hide_banner", "-loglevel", "error",
             "-i", wav_path, "-c:a", "libvorbis", "-q:a", "4", ogg_path]
        )
    print("[pinball-audio]", ogg_path)


def theme(secs: float = 16.0) -> list[float]:
    n = int(secs * SR)
    buf = [0.0] * n
    bass = [45, 48, 52, 48, 45, 48, 52, 55]
    lead = [72, 75, 79, 75, 72, 67, 70, 72]
    step = 0.25
    t = 0.0
    i = 0
    while t < secs - 0.3:
        a = int(t * SR)
        # bass square
        f = mtof(bass[i % len(bass)])
        bn = int(0.22 * SR)
        for k in range(bn):
            if a + k >= n:
                break
            phase = (k / SR) * f
            buf[a + k] += sq_sample(phase, 0.4) * env_at(k, bn, 0.005, 0.05) * 0.35
        # lead
        lf = mtof(lead[i % len(lead)])
        a2 = int((t + 0.05) * SR)
        ln = int(0.18 * SR)
        for k in range(ln):
            if a2 + k >= n:
                break
            phase = (k / SR) * lf
            e = env_at(k, ln, 0.01, 0.06)
            s = sq_sample(phase, 0.3) * e * 0.22
            if k < int(0.12 * SR):
                s += sq_sample((k / SR) * lf * 2, 0.25) * env_at(k, int(0.12 * SR), 0.002, 0.04) * 0.08
            buf[a2 + k] += s
        # kick
        if i % 2 == 0:
            kn = int(0.08 * SR)
            for k in range(kn):
                if a + k >= n:
                    break
                kt = k / SR
                kick = math.sin(2 * math.pi * (90 * math.exp(-kt * 30)) * kt) * math.exp(-kt * 18) * 0.5
                buf[a + k] += kick
        if i % 4 == 2:
            hn = int(0.04 * SR)
            for k in range(hn):
                if a + k >= n:
                    break
                buf[a + k] += (rng.uniform(-1, 1)) * ((hn - k) / hn) * 0.15
        t += step
        i += 1
    fade = int(0.2 * SR)
    for k in range(fade):
        a = k / max(fade - 1, 1)
        mixed = buf[k] * a + buf[n - fade + k] * (1 - a)
        buf[k] = mixed
        buf[n - fade + k] = mixed
    peak = max(abs(x) for x in buf) + 1e-9
    return [x / peak * 0.85 for x in buf]


def sweep_sq(f0: float, f1: float, dur: float, duty: float = 0.4) -> list[float]:
    n = int(dur * SR)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        freq = f0 + (f1 - f0) * t / max(dur, 1e-6)
        phase += freq / SR
        out.append(sq_sample(phase, duty) * math.exp(-t * (8.0 / dur)))
    return out


def sfx_flip() -> list[float]:
    return [s * 0.7 for s in sweep_sq(220, 2000, 0.08)]


def sfx_bumper() -> list[float]:
    n = int(0.12 * SR)
    sqn = int(0.05 * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = math.sin(2 * math.pi * (600 * math.exp(-t * 8)) * t) * math.exp(-t * 12)
        if i < sqn:
            s += sq_sample((i / SR) * 900, 0.5) * math.exp(-t * 30) * 0.3
        out.append(s * 0.8)
    return out


def sfx_wall() -> list[float]:
    n = int(0.04 * SR)
    sqn = int(0.03 * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = rng.uniform(-1, 1) * math.exp(-t * 40) * 0.35
        if i < sqn:
            s += sq_sample((i / SR) * 180, 0.5) * math.exp(-t * 50) * 0.2
        out.append(s)
    return out


def sfx_plunge() -> list[float]:
    n = int(0.25 * SR)
    out = []
    for i in range(n):
        t = i / SR
        out.append(math.sin(2 * math.pi * (120 + t * 400) * t) * math.exp(-t * 6) * 0.7)
    return out


def sfx_drain() -> list[float]:
    return [s * 0.5 for s in sweep_sq(280, 80, 0.35, 0.5)]


def main() -> None:
    os.makedirs(SRC, exist_ok=True)
    os.makedirs(SFX, exist_ok=True)
    tw = write_wav(os.path.join(SRC, "pinball_theme.wav"), theme())
    to_ogg(tw, os.path.join(MUSIC, "pinball_theme.ogg"))
    for name, fn in [
        ("pinball_flip", sfx_flip),
        ("pinball_bumper", sfx_bumper),
        ("pinball_wall", sfx_wall),
        ("pinball_plunge", sfx_plunge),
        ("pinball_drain", sfx_drain),
    ]:
        w = write_wav(os.path.join(SRC, name + ".wav"), fn())
        to_ogg(w, os.path.join(SFX, name + ".ogg"))
    print("[pinball-audio] done")


if __name__ == "__main__":
    main()
