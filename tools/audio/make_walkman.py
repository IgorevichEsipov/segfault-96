"""Synthesises the headphone tracks: one ORIGINAL 90s-genre loop per playable developer, from
scratch with numpy (no samples, no soundfonts, and no melodies or lyrics from real songs; the
genre is the joke, not any particular hit). Reuses the instruments and encoder in make_audio.py.

    terry   grunge rock       Static Pilots - "Monday (Unplugged From Life)"
    chang   G-funk hip-hop    MC Stack Trace - "Segfault Boulevard"
    vlad    country ballad    Hank Payroll & The Overtime Boys - "My Truck Got Laid Off"
    brad    boy-band pop      4Ever Synergy - "Girl, You're My Quarterly Report"
    dameon  power ballad      Celestine Moonbeam - "Hold Me Like A Floppy Disk"

Run:  blender -b -P tools/audio/make_walkman.py [-- grunge gfunk ...]
"""
import os, sys, math
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_audio import (SR, ROOT, mtof, tt, fft_filter, place, reverb, rhodes, bass, kick, hat,  # noqa: E402
                        brush_tap, ride, write_ogg)

OUT = os.path.join(ROOT, "audio", "walkman")
rng = np.random.default_rng(96)


def noise(n):
    return rng.uniform(-1, 1, n)


# ------------------------------------------------------------------ extra instruments
def snare(vel=0.7, body=190.0, decay=14.0):
    t = tt(0.35)
    s = fft_filter(noise(len(t)), lo=1200, hi=9000) * np.exp(-t * decay)
    s += 0.6 * np.sin(2 * np.pi * body * t) * np.exp(-t * 30)
    return s * vel * 0.5


def clap(vel=0.6):
    t = tt(0.3)
    s = np.zeros(len(t))
    for k, d in enumerate((0.0, 0.011, 0.023)):
        i = int(d * SR)
        n = noise(len(t) - i) * np.exp(-np.arange(len(t) - i) / SR * (90 if k < 2 else 14))
        s[i:] += n
    return fft_filter(s, lo=900, hi=7000) * vel * 0.5


def crash(vel=0.5, secs=2.0):
    t = tt(secs)
    return fft_filter(noise(len(t)), lo=3500) * np.exp(-t * 2.4) * vel * 0.35


def snap(vel=0.5):
    t = tt(0.12)
    return fft_filter(noise(len(t)), lo=2500, hi=8000) * np.exp(-t * 70) * vel * 0.7


def saw(f, dur, vel=0.6, harm=10, a=0.004, r=0.05, decay=0.0):
    t = tt(dur + r)
    ph = 2 * np.pi * f * t
    s = sum(np.sin(k * ph) / k for k in range(1, harm + 1))
    e = np.minimum(1, t / max(a, 1e-4))
    if decay:
        e *= np.exp(-t * decay)
    rn = int(r * SR)
    e[-rn:] *= np.linspace(1, 0, rn)
    return s * e * vel * 0.3


def pluck(f, dur, vel=0.6, bright=1.0):
    """Plucked string: harmonics that die faster the higher they are."""
    t = tt(dur + 0.4)
    s = sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * (2.0 + 2.6 * k / bright)) / k for k in range(1, 9))
    return s * np.minimum(1, t / 0.002) * vel * 0.4


def fit(x, n):
    return x[:n] if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])


def power_chord(root, dur, vel=0.7, drive=6.0, mute=False):
    t = tt(dur + 0.08)
    x = sum(fit(saw(mtof(n), dur, 1.0, 8), len(t)) for n in (root, root + 7, root + 12))
    x = np.tanh(x * drive) * 0.6
    x = fft_filter(x, lo=90, hi=3200)
    e = np.exp(-t * (18 if mute else 0.9)) * np.minimum(1, t / 0.003)
    rn = int(0.08 * SR)
    e[-rn:] *= np.linspace(1, 0, rn)
    return x * e * vel * 0.55


def sub808(f0, dur, vel=0.8, glide_to=None):
    t = tt(dur + 0.05)
    f = np.full(len(t), f0)
    if glide_to:
        k = int(min(dur, 0.18) * SR)
        f[-k:] = np.linspace(f0, glide_to, k)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.tanh(np.sin(ph) * 1.6) * np.exp(-t * 0.9) * np.minimum(1, t / 0.003)
    rn = int(0.05 * SR)
    s[-rn:] *= np.linspace(1, 0, rn)
    return s * vel * 0.55


def pad(notes, dur, vel=0.4, a=0.4):
    t = tt(dur + 0.6)
    x = sum(fit(saw(mtof(n) * (1 + d), dur + 0.6, 1.0, 6, a=a, r=0.6), len(t)) for n in notes for d in (-0.004, 0.004))
    return fft_filter(x, hi=2200) * vel * 0.22 / max(1, len(notes))


def glide_voice(events, total, bpm, timbre, glide=0.06, vib_hz=5.5, vib_st=0.25, drive=0.0):
    """One continuous monophonic voice: notes glide into each other (whine synth, steel guitar,
    lead guitar). events = [(beat, beats, midi)]."""
    beat = 60.0 / bpm
    n = int(total * SR)
    f = np.zeros(n)
    gate = np.zeros(n)
    cur = None
    for b, length, m in events:
        i0, i1 = int(b * beat * SR), min(n, int((b + length) * beat * SR))
        target = mtof(m)
        if cur is None:
            cur = target
        g = int(glide * SR)
        seg = np.full(i1 - i0, target)
        k = min(g, i1 - i0)
        seg[:k] = np.linspace(cur, target, k)
        f[i0:i1] = seg
        a, r = min(int(0.012 * SR), i1 - i0), min(int(0.08 * SR), i1 - i0)
        env = np.ones(i1 - i0)
        env[:a] = np.linspace(0, 1, a)
        env[-r:] *= np.linspace(1, 0, r)
        gate[i0:i1] = np.maximum(gate[i0:i1], env)
        cur = target
    t = np.arange(n) / SR
    f = np.where(f > 0, f, mtof(60)) * 2 ** (vib_st * np.sin(2 * np.pi * vib_hz * t) / 12)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = timbre(ph)
    if drive:
        s = np.tanh(s * drive)
    return s * gate


def seamless(buf, L):
    """Wrap the reverb/decay tail back onto the start so the loop is gapless."""
    out = buf[:L].copy()
    tail = buf[L:]
    out[: len(tail)] += tail
    pk = np.max(np.abs(out)) or 1.0
    return out * (0.88 / pk)


def new_buf(bars, bpm, tail=3.0):
    L = int(bars * 4 * 60.0 / bpm * SR)
    return np.zeros((L + int(tail * SR), 2)), L, 60.0 / bpm


# ------------------------------------------------------------------ the tracks
def grunge():
    """Terry: quiet verse / LOUD chorus, E minor, 100 bpm."""
    bpm, bars = 100.0, 16
    buf, L, B = new_buf(bars, bpm)
    prog = [40, 43, 45, 48]
    for bar in range(bars):
        loud = (bar // 4) % 2 == 1
        root = prog[bar % 4]
        t0 = bar * 4 * B
        if loud:
            if bar % 4 == 0:
                place(buf, crash(0.7), t0, 0.3)
            for e in range(8):
                place(buf, power_chord(root, B * 0.48, 0.85, mute=(e % 2 == 1)), t0 + e * B / 2, -0.35)
                place(buf, power_chord(root, B * 0.48, 0.8, mute=(e % 2 == 1)), t0 + e * B / 2 + 0.012, 0.35)
                place(buf, bass(mtof(root - 12), B * 0.45, 0.9, grit=0.5), t0 + e * B / 2)
                place(buf, ride(0.45), t0 + e * B / 2, 0.4)
            for k in (0, 1.5, 2):
                place(buf, kick(0.95), t0 + k * B)
            for k in (1, 3):
                place(buf, snare(0.95, 180, 9), t0 + k * B, 0.05)
        else:
            arp = [12, 19, 24, 27, 24, 19, 15, 19]
            for e, o in enumerate(arp):
                place(buf, pluck(mtof(root + o), B * 0.5, 0.45, 1.6), t0 + e * B / 2, -0.25 + 0.06 * e)
            place(buf, bass(mtof(root - 12), B * 1.9, 0.7), t0)
            place(buf, bass(mtof(root - 12), B * 1.9, 0.6), t0 + 2 * B)
            place(buf, kick(0.7), t0)
            place(buf, kick(0.55), t0 + 2.5 * B)
            for k in (1, 3):
                place(buf, snare(0.45, 230, 20), t0 + k * B)
            for e in range(8):
                place(buf, hat(0.3), t0 + e * B / 2, 0.3)
    # feedback wail over the last chorus
    wail = [(48 + 0, 4, 76), (52, 4, 74), (56, 2, 76), (58, 2, 79), (60, 4, 76)]
    v = glide_voice([(b, l, m) for b, l, m in wail], len(buf) / SR, bpm,
                    lambda ph: np.sin(ph) + 0.4 * np.sin(2 * ph), glide=0.25, vib_hz=6, vib_st=0.4, drive=3.0)
    v = fft_filter(v, hi=3000) * 0.18
    buf[:, 0] += v * 0.8
    buf[:, 1] += v
    return seamless(reverb(buf, 1.2, 0.18), L)


def gfunk():
    """Chang: G-funk, G minor, 92 bpm, swung 16ths, sliding 808, whiny portamento lead."""
    bpm, bars = 92.0, 16
    buf, L, B = new_buf(bars, bpm)
    sw = lambda s16: (s16 // 2) * 0.5 + (s16 % 2) * 0.29    # swung 16th -> beats
    prog = [(43, [55, 58, 62, 65]), (43, [55, 58, 62, 65]), (36, [55, 58, 60, 63]), (36, [55, 58, 60, 63])]
    for bar in range(bars):
        root, ch = prog[bar % 4]
        t0 = bar * 4 * B
        for k in (0, sw(3), sw(10)):
            place(buf, kick(0.95), t0 + k * B)
        for k in (1, 3):
            place(buf, clap(0.75), t0 + k * B, 0.1)
        for s16 in range(16):
            place(buf, hat(0.22 + 0.12 * (s16 % 2 == 0)), t0 + sw(s16) * B, 0.35)
        for b, d in ((0, 1.4), (sw(11), 1.2)):
            for n in ch:
                place(buf, rhodes(mtof(n), d * B, 0.38), t0 + b * B, -0.2)
        # 808 line with slides
        line = [(0, 1.6, root, root + 7), (sw(7), 0.6, root + 7, None), (2.5, 0.9, root + 10, root + 12), (sw(14), 0.45, root + 12, root)]
        for b, d, m, g in line:
            place(buf, sub808(mtof(m - 12), d * B, 0.95, mtof(g - 12) if g else None), t0 + b * B)
    mel = [(0, 1.5, 79), (1.5, 0.5, 77), (2, 2, 74), (4, 1, 77), (5, 1, 79), (6, 2, 82),
           (8, 2, 79), (10, 1, 75), (11, 1, 74), (12, 3, 72), (15, 1, 74)]
    ev = [(16 + rep * 16 + b, l, m) for rep in range(3) for b, l, m in mel]
    v = glide_voice(ev, len(buf) / SR, bpm, lambda ph: np.sin(ph) + 0.08 * np.sin(3 * ph),
                    glide=0.09, vib_hz=5.0, vib_st=0.35)
    buf[:, 0] += v * 0.13
    buf[:, 1] += v * 0.16
    return seamless(reverb(buf, 1.0, 0.15), L)


def country():
    """Vlad: a sad steel-guitar ballad, D major, 84 bpm, boom-chick."""
    bpm, bars = 84.0, 16
    buf, L, B = new_buf(bars, bpm)
    D, G, A = (50, [62, 66, 69]), (43, [62, 67, 71]), (45, [61, 64, 69])
    prog = [D, D, G, G, A, A, D, D, D, D, G, G, A, G, D, D]
    for bar in range(bars):
        root, ch = prog[bar]
        t0 = bar * 4 * B
        place(buf, bass(mtof(root - 12), B * 0.9, 0.8), t0)
        place(buf, bass(mtof(root - 5), B * 0.9, 0.7), t0 + 2 * B)
        place(buf, kick(0.5), t0)
        place(buf, kick(0.4), t0 + 2 * B)
        for k in (1, 3):
            place(buf, brush_tap(0.7), t0 + k * B, 0.2)
            for j, n in enumerate(ch):          # the "chick": a quick strum
                place(buf, pluck(mtof(n), B * 0.8, 0.35, 2.2), t0 + k * B + j * 0.012, -0.3 + 0.2 * j)
        for j, n in enumerate([ch[0] - 12] + ch):   # downbeat arpeggio
            place(buf, pluck(mtof(n), B, 0.3, 1.4), t0 + j * B * 0.25, -0.35)
    mel = [(0, 2, 78), (2, 2, 81), (4, 3, 79), (7, 1, 78), (8, 4, 76), (12, 2, 73), (14, 2, 76),
           (16, 3, 78), (19, 1, 76), (20, 2, 74), (22, 2, 76), (24, 6, 74), (30, 2, 73)]
    ev = [(b + off, l, m) for off in (0, 32) for b, l, m in mel]
    v = glide_voice(ev, len(buf) / SR, bpm, lambda ph: np.sin(ph) + 0.25 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph),
                    glide=0.22, vib_hz=5.5, vib_st=0.3)
    v *= 1 + 0.15 * np.sin(2 * np.pi * 6.2 * np.arange(len(v)) / SR)
    buf[:, 0] += v * 0.2
    buf[:, 1] += v * 0.17
    return seamless(reverb(buf, 1.6, 0.24), L)


def boyband():
    """Brad: boy-band pop, C major, 104 bpm, I-V-vi-IV, finger snaps and a sticky hook."""
    bpm, bars = 104.0, 16
    buf, L, B = new_buf(bars, bpm)
    prog = [(48, [60, 64, 67]), (43, [59, 62, 67]), (45, [60, 64, 69]), (41, [60, 65, 69])]
    for bar in range(bars):
        root, ch = prog[bar % 4]
        t0 = bar * 4 * B
        for k in range(4):
            place(buf, kick(0.85), t0 + k * B)
        for k in (1, 3):
            place(buf, clap(0.7), t0 + k * B, -0.1)
            place(buf, snap(0.5), t0 + k * B + 0.01, 0.5)
        for s in range(16):
            place(buf, hat(0.18 + 0.1 * (s % 4 == 2)), t0 + s * B / 4, 0.3)
        for e in range(8):
            place(buf, saw(mtof(root - 12 + (12 if e % 2 else 0)), B * 0.4, 0.55, 6, decay=6), t0 + e * B / 2)
        for k in (0.5, 1.5, 2.5, 3.5):
            for n in ch:
                place(buf, fft_filter(saw(mtof(n + 12), B * 0.3, 0.4, 8, decay=9), hi=5000), t0 + k * B, -0.25 + (n % 3) * 0.25)
    hook = [(0, 1, 76), (1, 1, 76), (2, 1, 74), (3, 1, 72), (4, 1, 74), (5, 1, 74), (6, 1, 76), (7, 1, 79),
            (8, 1, 81), (9, 1, 79), (10, 1, 76), (11, 1, 72), (12, 2, 74), (14, 2, 72)]
    for rep in range(3):
        for b, l, m in hook:
            t = (16 + rep * 16 + b) * B
            sq = sum(np.sin((2 * k - 1) * 2 * np.pi * mtof(m) * tt(l * B * 0.9)) / (2 * k - 1) for k in range(1, 7))
            e = np.exp(-tt(l * B * 0.9) * 3) * np.minimum(1, tt(l * B * 0.9) / 0.004)
            place(buf, sq * e * 0.13, t, 0.0)
    return seamless(reverb(buf, 1.1, 0.2), L)


def ballad():
    """Dameon: an enormous power ballad, Bb major, 68 bpm, gated snare, soaring solo."""
    bpm, bars = 68.0, 16
    buf, L, B = new_buf(bars, bpm, 4.0)
    prog = [(46, [58, 62, 65]), (41, [57, 60, 65]), (43, [58, 62, 67]), (39, [58, 63, 67])]
    for bar in range(bars):
        root, ch = prog[bar % 4]
        t0 = bar * 4 * B
        for e, o in enumerate([0, 1, 2, 1, 2, 1, 0, 1]):
            place(buf, rhodes(mtof(ch[o] + 12), B * 0.6, 0.45), t0 + e * B / 2, -0.2)
        place(buf, pad(ch, 4 * B, 0.7 if bar >= 4 else 0.4, a=0.8), t0, 0.15)
        place(buf, bass(mtof(root - 12), 3.8 * B, 0.75), t0)
        if bar >= 4:
            place(buf, kick(0.9), t0)
            place(buf, kick(0.7), t0 + 1.5 * B)
            place(buf, snare(1.0, 170, 6), t0 + 2 * B)          # big half-time snare
            if bar % 4 == 0:
                place(buf, crash(0.6, 2.5), t0, -0.3)
    solo = [(32, 2, 77), (34, 1, 79), (35, 1, 81), (36, 3, 82), (39, 1, 81), (40, 2, 79), (42, 2, 77),
            (44, 4, 74), (48, 2, 77), (50, 2, 82), (52, 3, 84), (55, 1, 82), (56, 6, 86), (62, 2, 82)]
    v = glide_voice(solo, len(buf) / SR, bpm, lambda ph: sum(np.sin(k * ph) / k for k in range(1, 7)),
                    glide=0.12, vib_hz=5.8, vib_st=0.45, drive=2.5)
    v = fft_filter(v, hi=3500) * 0.13
    buf[:, 0] += v
    buf[:, 1] += v * 0.85
    return seamless(reverb(buf, 2.4, 0.32), L)


TRACKS = {"grunge": grunge, "gfunk": gfunk, "country": country, "boyband": boyband, "ballad": ballad}

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name, fn in TRACKS.items():
        if not argv or name in argv:
            write_ogg(os.path.join(OUT, name + ".ogg"), fn())
