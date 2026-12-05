"""Atmospheric trailer + title themes for SEGFAULT '96 (original numpy synthesis).
Cinematic pad / slow pulse — 90s CD-ROM teaser energy, not elevator jazz.

    blender -b -P tools/audio/make_trailer_theme.py
"""
import os, math
import numpy as np

SR = 32000
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "audio", "music")          # runtime .ogg
SRC = os.path.join(OUT, "_src")                     # WAV intermediates (gitignored)
rng = np.random.default_rng(199608)


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def tt(dur):
    return np.arange(int(dur * SR)) / SR


def fft_filter(x, lo=None, hi=None, slope=1.2):
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    if hi:
        g *= 1.0 / np.sqrt(1 + (f / hi) ** (2 * slope))
    if lo:
        g *= 1.0 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * slope))
    return np.fft.irfft(X * g, n)


def place(buf, sig, t0, pan=0.0, gain=1.0):
    i = int(t0 * SR)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    l = math.cos((pan + 1) * math.pi / 4) * gain
    r = math.sin((pan + 1) * math.pi / 4) * gain
    buf[i:j, 0] += sig[: j - i] * l
    buf[i:j, 1] += sig[: j - i] * r


def reverb(x, secs=2.2, mix=0.38, seed=11):
    r = np.random.default_rng(seed)
    n = int(secs * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for ch in range(2):
        ir = r.uniform(-1, 1, n) * np.exp(-t * 3.2 / secs)
        ir = fft_filter(ir, lo=120, hi=4500)
        ir[: int(0.02 * SR)] = 0
        ir /= max(1e-9, np.sqrt(np.sum(ir ** 2)))
        m = len(x[:, ch]) + n
        size = 1 << (m - 1).bit_length()
        y = np.fft.irfft(np.fft.rfft(x[:, ch], size) * np.fft.rfft(ir, size), size)[: len(x)]
        out[:, ch] = y
    return x * (1 - mix) + out * mix * 1.8


def pad_tone(midi, dur, bright=0.25):
    f = mtof(midi)
    t = tt(dur)
    s = (np.sin(2 * np.pi * f * t)
         + bright * 0.45 * np.sin(2 * np.pi * f * 2.01 * t)
         + bright * 0.2 * np.sin(2 * np.pi * f * 3.02 * t))
    s += 0.08 * np.sin(2 * np.pi * (f * 1.005) * t)
    att = np.minimum(1, t / 1.4)
    rel = np.ones_like(t)
    rn = int(1.2 * SR)
    if len(rel) > rn:
        rel[-rn:] = np.linspace(1, 0, rn) ** 1.5
    return fft_filter(s * att * rel, hi=3200) * 0.16


def pulse_bass(midi, dur):
    f = mtof(midi)
    t = tt(dur)
    # soft sidechain-ish throb
    throb = 0.55 + 0.45 * np.sin(2 * np.pi * 1.05 * t) ** 2
    s = np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t * 0.4)
    return fft_filter(s * throb, hi=400) * 0.28


def ghost_rhodes(midi, dur, vel=0.5):
    f = mtof(midi)
    t = tt(dur + 0.5)
    idx = 1.2 * np.exp(-t * 3.5) + 0.2
    car = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * t))
    amp = np.exp(-t * 1.1) * vel * np.minimum(1, t / 0.01)
    return fft_filter(car * amp, hi=2800) * 0.22


def sting(dur=1.8):
    t = tt(dur)
    f0 = 110 * (1 + 0.15 * t)
    s = np.sin(2 * np.pi * f0 * t) * np.exp(-t * 2.2)
    s += 0.4 * np.sin(2 * np.pi * f0 * 1.5 * t) * np.exp(-t * 3.5)
    noise = rng.uniform(-1, 1, len(t)) * np.exp(-t * 8) * 0.15
    return fft_filter(s + noise, hi=5000) * 0.45


def render_trailer(secs=42.0):
    n = int(secs * SR)
    buf = np.zeros((n, 2))
    # chord beds (Dm-ish corporate dread): D2 A2 F3 / Bb2 F3 D4 / C3 G3 Eb4 / A2 E3 C4
    beds = [
        (0.0, 10.0, [38, 45, 53]),
        (8.0, 10.0, [34, 41, 50]),
        (16.0, 10.0, [36, 43, 51]),
        (24.0, 12.0, [33, 40, 48]),
        (32.0, 10.0, [38, 45, 53, 57]),
    ]
    for t0, dur, notes in beds:
        for i, m in enumerate(notes):
            place(buf, pad_tone(m, dur, bright=0.15 + 0.05 * i), t0, pan=-0.3 + i * 0.2, gain=0.9)
        place(buf, pulse_bass(notes[0] - 12, dur), t0, pan=0.0, gain=1.0)
    # ghost melody fragments (spare — teaser, not lounge)
    ghosts = [
        (3.5, 65), (5.0, 67), (6.5, 64),
        (12.0, 69), (13.5, 67), (15.0, 65),
        (20.0, 72), (22.0, 69), (23.5, 67),
        (28.0, 64), (30.0, 65), (31.5, 69),
        (35.0, 72), (36.5, 76), (38.0, 74),
    ]
    for t0, m in ghosts:
        place(buf, ghost_rhodes(m, 2.4, vel=0.55), t0, pan=rng.uniform(-0.4, 0.4), gain=0.85)
    # rising air / tape hiss bed
    hiss = fft_filter(rng.uniform(-1, 1, n), lo=2000, hi=9000) * 0.012
    buf[:, 0] += hiss
    buf[:, 1] += hiss * 0.97
    # title sting near end
    place(buf, sting(2.2), 38.5, pan=0.0, gain=1.1)
    buf = reverb(buf, secs=2.4, mix=0.42)
    peak = np.max(np.abs(buf)) + 1e-9
    return (buf / peak * 0.85).astype(np.float32)


def render_title_loop(bars=8, bpm=72.0):
    """Seamless loop for the title screen — same palette, quieter pulse."""
    bar = 4.0 * 60.0 / bpm
    secs = bars * bar
    n = int(secs * SR)
    buf = np.zeros((n, 2))
    # two alternating beds
    for b in range(bars):
        t0 = b * bar
        notes = [38, 45, 53] if b % 2 == 0 else [34, 41, 50]
        for i, m in enumerate(notes):
            place(buf, pad_tone(m, bar + 0.8, bright=0.18), t0, pan=-0.25 + i * 0.2, gain=0.75)
        place(buf, pulse_bass(notes[0] - 12, bar + 0.2), t0, gain=0.85)
        if b % 2 == 0:
            place(buf, ghost_rhodes(65 + (b % 3), 2.0, 0.4), t0 + 1.0, pan=0.2, gain=0.7)
    # crossfade wrap for seamless loop
    fade = int(0.35 * SR)
    buf[:fade] = buf[:fade] * np.linspace(0, 1, fade)[:, None] + buf[-fade:] * np.linspace(1, 0, fade)[:, None]
    buf[-fade:] = buf[:fade]
    buf = reverb(buf, secs=1.8, mix=0.35)
    peak = np.max(np.abs(buf)) + 1e-9
    return (buf / peak * 0.8).astype(np.float32)


def write_ogg(ogg_path, audio):
    """Write WAV under audio/music/_src/, then ffmpeg → sibling .ogg for the game."""
    import wave, subprocess
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SRC, exist_ok=True)
    name = os.path.splitext(os.path.basename(ogg_path))[0]
    wav_path = os.path.join(SRC, name + ".wav")
    pcm = (np.clip(audio, -1, 1) * 32767.0).astype(np.int16)
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    try:
        subprocess.check_call([
            "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
            "-i", wav_path, "-c:a", "libvorbis", "-q:a", "5", ogg_path,
        ])
        print("[trailer-theme] wrote", ogg_path)
        return ogg_path
    except Exception as e:
        print("[trailer-theme] wrote", wav_path, "- ffmpeg failed (%s); convert manually" % e)
        return wav_path


def main():
    print("[trailer-theme] rendering trailer bed…")
    tr = render_trailer(42.0)
    p1 = write_ogg(os.path.join(OUT, "trailer_theme.ogg"), tr)
    print("[trailer-theme] rendering title loop…")
    ti = render_title_loop()
    p2 = write_ogg(os.path.join(OUT, "title_theme.ogg"), ti)
    print("[trailer-theme] done", p1, p2)


if __name__ == "__main__":
    main()
