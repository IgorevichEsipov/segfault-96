"""Synthesises ALL music and sound effects for SEGFAULT '96 from scratch (numpy DSP),
then encodes them to Ogg Vorbis with Blender's bundled audio library (aud).
Everything is original - no samples, no soundfonts, no third-party audio.

Music: a 16-bar smooth-jazz / elevator loop in F (FM electric piano, vibraphone lead,
walking bass, brushed drums with swing), rendered seamlessly (the reverb/decay tail is
wrapped back onto the start). A 'tense' variant plays the same melody faster and detuned.
The 'muffled' variant is done live in Godot with a low-pass bus effect.

Run:  blender -b -P tools/audio/make_audio.py            (everything)
      blender -b -P tools/audio/make_audio.py -- sfx      (only SFX)
"""
import os, sys, math
import numpy as np

SR = 32000
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT_MUSIC = os.path.join(ROOT, "audio", "music")
OUT_SFX = os.path.join(ROOT, "audio", "sfx")
rng = np.random.default_rng(1996)


# ------------------------------------------------------------------ helpers
def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def tt(dur):
    return np.arange(int(dur * SR)) / SR


def env_adsr(n, a=0.005, d=0.1, s=0.7, r=0.08, sus_len=None):
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    e = np.ones(n) * s
    e[:a_n] = np.linspace(0, 1, a_n, endpoint=False) if a_n else e[:a_n]
    e[a_n:a_n + d_n] = np.linspace(1, s, max(1, len(e[a_n:a_n + d_n])))
    if r_n and n > r_n:
        e[-r_n:] *= np.linspace(1, 0, r_n)
    return e


def fft_filter(x, lo=None, hi=None, slope=1.0):
    """Zero-phase band filter via FFT with soft (1-pole-like) magnitude slopes."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    if hi:
        g *= 1.0 / np.sqrt(1 + (f / hi) ** (2 * slope))
    if lo:
        g *= 1.0 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * slope))
    return np.fft.irfft(X * g, n)


def noise(n):
    return rng.uniform(-1, 1, n)


def place(buf, sig, t0, pan=0.0, gain=1.0):
    """Mix mono `sig` into stereo `buf` at time t0 with constant-power pan (-1..1)."""
    i = int(t0 * SR)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    l = math.cos((pan + 1) * math.pi / 4) * gain
    r = math.sin((pan + 1) * math.pi / 4) * gain
    buf[i:j, 0] += sig[: j - i] * l
    buf[i:j, 1] += sig[: j - i] * r


def reverb(x, secs=1.4, mix=0.25, seed=7):
    """Convolution with decaying stereo noise (a cheap, lush plate)."""
    r = np.random.default_rng(seed)
    n = int(secs * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for ch in range(2):
        ir = r.uniform(-1, 1, n) * np.exp(-t * 4.5 / secs)
        ir = fft_filter(ir, lo=200, hi=5000)
        ir[: int(0.012 * SR)] = 0
        ir /= np.sqrt(np.sum(ir ** 2))
        m = len(x[:, ch]) + n
        size = 1 << (m - 1).bit_length()
        y = np.fft.irfft(np.fft.rfft(x[:, ch], size) * np.fft.rfft(ir, size), size)[: len(x)]
        out[:, ch] = y
    return x * (1 - mix) + out * mix * 2.2


# ------------------------------------------------------------------ instruments
def rhodes(f, dur, vel=0.8, detune=0.0):
    f *= 2 ** (detune / 1200)
    t = tt(dur + 0.35)
    idx = 1.6 * np.exp(-t * 4.0) + 0.25
    car = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * t))
    tine = 0.12 * np.sin(2 * np.pi * f * 7.0 * t) * np.exp(-t * 28)
    amp = np.exp(-t * 1.4) * vel
    rel = np.ones_like(t)
    rn = int(0.35 * SR)
    rel[-rn:] = np.linspace(1, 0, rn) ** 2
    att = np.minimum(1, t / 0.004)
    return (car + tine) * amp * rel * att * 0.32


def vibes(f, dur, vel=0.8, detune=0.0, trem=5.5):
    f *= 2 ** (detune / 1200)
    t = tt(dur + 1.2)
    s = (np.sin(2 * np.pi * f * t) * np.exp(-t * 1.1)
         + 0.32 * np.sin(2 * np.pi * f * 4.0 * t) * np.exp(-t * 3.5)
         + 0.07 * np.sin(2 * np.pi * f * 9.9 * t) * np.exp(-t * 9))
    tr = 1 + 0.28 * np.sin(2 * np.pi * trem * t)
    att = np.minimum(1, t / 0.002)
    damp = np.ones_like(t)
    dn = int(dur * SR)
    damp[dn:] = np.exp(-(t[dn:] - dur) * 6)  # damper pedal up at note end
    return s * tr * att * damp * vel * 0.3


def bass(f, dur, vel=0.8, detune=0.0, grit=0.0):
    f *= 2 ** (detune / 1200)
    t = tt(dur + 0.05)
    ph = 2 * np.pi * f * t
    s = np.sin(ph) + 0.35 * np.sin(2 * ph) * np.exp(-t * 6) + 0.1 * np.sin(3 * ph) * np.exp(-t * 10)
    if grit:
        s += grit * np.sign(np.sin(ph)) * 0.3
    e = np.exp(-t * 2.2) * np.minimum(1, t / 0.004)
    rn = int(0.05 * SR)
    e[-rn:] *= np.linspace(1, 0, rn)
    return s * e * vel * 0.55


def kick(vel=0.7):
    t = tt(0.35)
    f = 48 + 70 * np.exp(-t * 30)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 11) * vel * 0.55


def brush_tap(vel=0.6):
    t = tt(0.22)
    s = fft_filter(noise(len(t)), lo=900, hi=6000) * np.exp(-t * 22)
    return s * vel * 0.9


def brush_swish(dur, vel=0.25):
    t = tt(dur)
    s = fft_filter(noise(len(t)), lo=1800, hi=7000)
    e = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2
    return s * e * vel


def ride(vel=0.4):
    t = tt(0.9)
    metal = sum(np.sin(2 * np.pi * fr * t) for fr in (3170, 4211, 5279, 6417)) / 4
    s = fft_filter(noise(len(t)), lo=5000) * 0.6 + metal * 0.5
    return s * np.exp(-t * 5.5) * vel * 0.2


def hat(vel=0.3):
    t = tt(0.08)
    return fft_filter(noise(len(t)), lo=7000) * np.exp(-t * 60) * vel * 0.5


# ------------------------------------------------------------------ the score
# bar chords: (bass root midi, chord offsets from root)
CHORDS = [
    (43, [0, 3, 7, 10, 14]), (36, [0, 4, 10, 14, 21]), (41, [0, 4, 7, 11, 14]), (38, [0, 3, 7, 10, 14]),
    (43, [0, 3, 7, 10, 14]), (36, [0, 4, 7, 10, 13]), (45, [0, 3, 7, 10]), (38, [0, 4, 10, 15]),
    (43, [0, 3, 7, 10, 14]), (36, [0, 4, 10, 14, 21]), (41, [0, 4, 7, 11, 14]), (46, [0, 4, 7, 11]),
    (45, [0, 3, 7, 10]), (38, [0, 4, 7, 10, 13]), (43, [0, 3, 7, 10, 14]), (36, [0, 4, 10, 14, 21]),
]
# melody: (bar, beat, beats, midi)
MELODY = [
    (0, 1.5, .5, 70), (0, 2, .5, 72), (0, 2.5, 1.5, 74),
    (1, 0, .5, 72), (1, .5, .5, 70), (1, 1, 2, 69), (1, 3, .5, 67), (1, 3.5, .5, 69),
    (2, 0, 1.5, 76), (2, 1.5, .5, 74), (2, 2, 2, 72),
    (3, 0, .5, 69), (3, .5, .5, 72), (3, 1, .5, 74), (3, 1.5, 2.5, 77),
    (4, 0, 1, 74), (4, 1, .5, 72), (4, 1.5, .5, 70), (4, 2, 2, 74),
    (5, 0, .5, 73), (5, .5, .5, 72), (5, 1, .5, 70), (5, 1.5, .5, 67), (5, 2, 2, 64),
    (6, 0, 1.5, 72), (6, 1.5, .5, 76), (6, 2, 2, 79),
    (7, 0, .5, 78), (7, .5, .5, 77), (7, 1, .5, 74), (7, 1.5, .5, 72), (7, 2, 1, 69),
    (8, 1.5, .5, 70), (8, 2, .5, 72), (8, 2.5, 1.5, 74),
    (9, 0, .5, 72), (9, .5, .5, 70), (9, 1, 2, 69), (9, 3, .5, 67), (9, 3.5, .5, 69),
    (10, 0, 1, 81), (10, 1, .5, 79), (10, 1.5, .5, 76), (10, 2, 2, 77),
    (11, 0, .5, 74), (11, .5, .5, 77), (11, 1, 1, 81), (11, 2, 2, 79),
    (12, 0, 1.5, 76), (12, 1.5, .5, 74), (12, 2, 2, 72),
    (13, 0, .5, 75), (13, .5, .5, 74), (13, 1, .5, 72), (13, 1.5, .5, 69), (13, 2, 2, 66),
    (14, 0, 1, 67), (14, 1, 1, 70), (14, 2, 1, 74), (14, 3, 1, 77),
    (15, 0, 2, 76), (15, 2, .5, 74), (15, 2.5, .5, 72), (15, 3, 1, 70),
]


def swing(beat, amount=0.62):
    """Swing the off-beat 8ths."""
    whole = math.floor(beat)
    frac = beat - whole
    if abs(frac - 0.5) < 1e-6:
        return whole + amount
    return beat


def voicing(root, offs, lo=57, hi=75):
    notes = []
    for o in offs[1:] if len(offs) > 3 else offs:
        n = root + o
        while n < lo:
            n += 12
        while n >= hi:
            n -= 12
        notes.append(n)
    return sorted(set(notes))


def render_music(bpm=92.0, tense=False):
    beat = 60.0 / bpm
    bar = beat * 4
    bars = len(CHORDS)
    L = bar * bars
    tail = 2.5
    buf = np.zeros((int((L + tail) * SR), 2))
    wet = np.zeros_like(buf)
    det = (lambda: rng.uniform(-22, 22)) if tense else (lambda: rng.uniform(-3, 3))
    for b, (root, offs) in enumerate(CHORDS):
        t0 = b * bar
        nxt_root = CHORDS[(b + 1) % bars][0]
        # electric piano comping (Charleston-ish, varies per bar)
        hits = [(0, 1.2, 0.75), (1.5, 0.45, 0.55), (3, 0.8, 0.6)] if b % 2 == 0 else \
               [(0, 2.2, 0.75), (2.5, 0.4, 0.5), (3.5, 0.45, 0.5)]
        for hb, hd, hv in hits:
            for k, n in enumerate(voicing(root, offs)):
                st = t0 + swing(hb) * beat + k * 0.008
                sig = rhodes(mtof(n), hd * beat, hv, det())
                if tense:
                    sig *= 1 + 0.5 * np.sin(2 * np.pi * 7.5 * np.arange(len(sig)) / SR)
                place(wet, sig, st, pan=-0.35 + k * 0.12, gain=0.9)
        # walking bass
        tones = [root, root + offs[2 if len(offs) > 2 else 1], root + 12 if b % 2 else root + offs[1],
                 nxt_root + (1 if b % 3 == 0 else -1)]
        for k, n in enumerate(tones):
            place(buf, bass(mtof(n), beat * 0.92, 0.85 if k == 0 else 0.7, det(), 0.5 if tense else 0.0),
                  t0 + k * beat, pan=0.05, gain=1.0)
            if tense:
                place(buf, bass(mtof(n + 12), beat * 0.4, 0.35, det(), 0.8), t0 + k * beat, pan=0.3)
        # drums
        for k in range(4):
            if k in (0, 2) or tense:
                place(buf, kick(0.75 if k == 0 else 0.55), t0 + k * beat)
            if k in (1, 3):
                place(buf, brush_tap(0.55), t0 + k * beat + 0.005, pan=0.15)
            place(buf, ride(0.5 if k in (1, 3) else 0.38), t0 + k * beat, pan=0.45)
            if k in (1, 3):
                place(buf, ride(0.25), t0 + (k + 0.62 if not tense else k + 0.5) * beat, pan=0.45)
            place(buf, brush_swish(beat * 0.95, 0.12 if not tense else 0.05), t0 + k * beat, pan=-0.2)
            if tense:
                place(buf, hat(0.5), t0 + (k + 0.5) * beat, pan=0.5)
        if tense:  # low uneasy drone on the root, a semitone rub on top
            dr = tt(bar)
            drone = (np.sin(2 * np.pi * mtof(root - 12) * dr) + 0.3 * np.sin(2 * np.pi * mtof(root - 11) * dr))
            place(buf, drone * 0.12 * np.sin(np.pi * dr / bar), t0)
    # vibraphone melody (an octave detuned double in the tense mix)
    for (b, bt, ln, n) in MELODY:
        st = b * bar + swing(bt) * beat
        place(wet, vibes(mtof(n), ln * beat, 0.8, det()), st, pan=0.25, gain=1.45)
        if tense:
            place(wet, vibes(mtof(n), ln * beat, 0.45, det() + 35, trem=7.5), st + 0.012, pan=-0.3)
    mix = buf + reverb(wet, 1.6, 0.3)
    mix = fft_filter(mix[:, 0], lo=35, hi=11000)[:, None] * [1, 0] + fft_filter(mix[:, 1], lo=35, hi=11000)[:, None] * [0, 1]
    # seamless loop: wrap the tail back onto the start
    n = int(L * SR)
    out = mix[:n].copy()
    out[: len(mix) - n] += mix[n:]
    out = np.tanh(out * 1.3) / 1.3
    out *= 0.84 / np.max(np.abs(out))
    return out, L


# ------------------------------------------------------------------ sound effects
def sfx_bank():
    S = {}
    def mono(x):
        return x
    t = tt
    S["step"] = fft_filter(noise(int(.09 * SR)), lo=60, hi=900) * np.exp(-t(.09) * 45) * 0.9 \
        + np.sin(2 * np.pi * 75 * t(.09)) * np.exp(-t(.09) * 40) * 0.5
    c = np.zeros(int(0.75 * SR))
    for st in (0.0, 0.28):
        n = int(0.22 * SR)
        burst = fft_filter(noise(n), lo=250, hi=2200) * np.exp(-t(.22) * 14) * (1 - np.exp(-t(.22) * 120))
        burst += 0.4 * np.sin(2 * np.pi * (170 - 60 * t(.22)) * t(.22)) * np.exp(-t(.22) * 12)
        i = int(st * SR)
        c[i:i + n] += burst
    S["cough"] = c * 0.9
    S["click"] = np.concatenate([noise(int(.002 * SR)) * 0.5, np.sin(2 * np.pi * 2400 * t(.012)) * np.exp(-t(.012) * 400) * 0.6])
    S["key"] = fft_filter(noise(int(.05 * SR)), lo=1200, hi=7000) * np.exp(-t(.05) * 120) * 0.8 \
        + np.sin(2 * np.pi * 210 * t(.05)) * np.exp(-t(.05) * 90) * 0.45
    def tone(f, d, shape="sine", decay=6.0):
        x = t(d)
        if shape == "square":
            w = np.sign(np.sin(2 * np.pi * f * x)) * 0.5 + np.sin(2 * np.pi * f * x) * 0.5
        else:
            w = np.sin(2 * np.pi * f * x) + 0.25 * np.sin(4 * np.pi * f * x)
        return w * np.exp(-x * decay) * np.minimum(1, x / 0.003)
    # old-school clicky keyboard (buckling-spring style): spring ping + bottom-out thock + key-up clack
    def clicky(seed, thock_f=210.0, ping_scale=1.0, loud=1.0, stab=False, up_at=0.11):
        r = np.random.default_rng(seed)
        n = int(0.26 * SR)
        out = np.zeros(n)
        def add(sig, at):
            i = int(at * SR)
            out[i:i + len(sig)] += sig[: n - i]
        x = t(0.03)
        ping = sum(a * np.sin(2 * np.pi * f * ping_scale * r.uniform(0.92, 1.08) * x) for f, a in
                   ((2900, 0.5), (4350, 0.35), (6150, 0.2))) * np.exp(-x * 140)
        add(fft_filter(noise(int(.003 * SR)), lo=3000) * 0.9 + 0, 0.0)
        add(ping * 0.55, 0.0)
        x = t(0.05)
        thock = fft_filter(noise(len(x)), lo=150, hi=1400) * np.exp(-x * 90) * 0.7 \
            + np.sin(2 * np.pi * thock_f * r.uniform(0.9, 1.1) * x) * np.exp(-x * 70) * 0.6
        add(thock, 0.007 + r.uniform(0, 0.003))
        if stab:  # spacebar stabiliser wire rattle
            add(np.sin(2 * np.pi * 1150 * t(0.06)) * np.exp(-t(0.06) * 60) * 0.25, 0.012)
            add(fft_filter(noise(int(.01 * SR)), lo=1500, hi=5000) * 0.5, 0.018)
        x = t(0.025)
        up = fft_filter(noise(len(x)), lo=1800, hi=6500) * np.exp(-x * 160) * 0.45 \
            + np.sin(2 * np.pi * 3300 * ping_scale * x) * np.exp(-x * 200) * 0.15
        add(up, up_at + r.uniform(-0.02, 0.03))
        return out * loud * 0.85
    for k in range(6):
        S["kb_%d" % (k + 1)] = clicky(100 + k)
    S["kb_space"] = clicky(200, thock_f=135, ping_scale=0.85, loud=1.1, stab=True, up_at=0.13)
    S["kb_enter"] = clicky(300, thock_f=165, ping_scale=0.9, loud=1.2, stab=True, up_at=0.12)
    S["key"] = S["kb_1"]
    # hidden side quest: a dirty bit-crushed signal tear with a buried low tone
    x = t(0.6)
    crush = np.round(noise(len(x)) * 3) / 3
    gate = (np.sin(2 * np.pi * 23 * x) > 0.2).astype(float)
    S["glitch"] = (fft_filter(crush, lo=300, hi=6000) * gate * 0.35 + np.sin(2 * np.pi * 55 * x) * 0.3
                   + np.sign(np.sin(2 * np.pi * 1971 * x)) * 0.05 * (x > 0.35)) * np.sin(np.pi * x / 0.6)
    # suspicion sting: two low muted notes, a semitone apart ("hm?")
    x = t(0.5)
    s1 = np.sin(2 * np.pi * mtof(46) * x) * np.exp(-x * 6) * (x < 0.22)
    s2 = np.sin(2 * np.pi * mtof(47) * x) * np.exp(-np.maximum(0, x - 0.2) * 5) * (x >= 0.2)
    S["suspicion"] = fft_filter(s1 + s2 + 0.3 * np.sign(s1 + s2) * 0.2, hi=1200) * 0.7
    S["error"] = np.concatenate([tone(mtof(81), .14, "square", 8), tone(mtof(76), .3, "square", 7)]) * 0.45
    S["ding_ui"] = tone(mtof(84), .35, "sine", 9) * 0.5
    S["success"] = np.concatenate([tone(mtof(n), .09 if i < 3 else .45, "sine", 6) for i, n in enumerate((72, 76, 79, 84))]) * 0.5
    # floppy drive: motor + stepper clicks + seek grind
    d = t(0.9)
    motor = fft_filter(np.sign(np.sin(2 * np.pi * 95 * d)), hi=600) * 0.15
    fl = motor.copy()
    for k in range(9):
        i = int((0.08 + k * 0.045 + (0.2 if k > 4 else 0)) * SR)
        n = int(0.012 * SR)
        fl[i:i + n] += fft_filter(noise(n), lo=800, hi=5000) * 0.9
    seek = fft_filter(noise(len(d)), lo=300, hi=1600) * (np.sin(2 * np.pi * 37 * d) > 0.6) * 0.25
    S["disk"] = (fl + seek) * np.minimum(1, d / 0.02) * np.minimum(1, (0.9 - d) / 0.05)
    # rubber duck squeak x2
    q = np.zeros(int(0.5 * SR))
    for st in (0.0, 0.24):
        x = t(0.18)
        f = 880 + 520 * np.sin(np.pi * x / 0.18)
        sq = np.sin(2 * np.pi * np.cumsum(f) / SR + 2.5 * np.sin(2 * np.pi * np.cumsum(f * 2) / SR))
        i = int(st * SR)
        q[i:i + len(x)] += sq * np.sin(np.pi * x / 0.18) * 0.5
    S["quack"] = fft_filter(q, lo=500, hi=4000)
    d = t(0.45)
    S["chair"] = fft_filter(noise(len(d)), lo=900, hi=1500, slope=2) * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * d)) \
        * np.sin(np.pi * d / 0.45) * 0.9
    d = t(0.6)
    S["crt_on"] = (np.sin(2 * np.pi * 60 * d) * np.exp(-d * 9) * 0.8
                   + fft_filter(noise(len(d)), lo=3000) * np.exp(-d * 6) * 0.25
                   + np.sin(2 * np.pi * 7800 * d) * 0.04 * np.minimum(1, d * 8))
    S["blip"] = tone(1200, 0.03, "square", 30) * 0.35
    # caught: descending "wah-wah" brass-ish sting
    st = []
    for f0, dd in ((311, .28), (294, .28), (277, .6)):
        x = t(dd)
        f = f0 * (1 + 0.012 * np.sin(2 * np.pi * 6 * x))
        saw = 2 * ((np.cumsum(f) / SR) % 1) - 1
        st.append(fft_filter(saw, hi=1600) * np.minimum(1, x / 0.02) * np.exp(-x * 1.5))
    S["caught"] = np.concatenate(st) * 0.6
    d = t(0.45)
    S["rustle"] = fft_filter(noise(len(d)), lo=2500, hi=9000) * (rng.uniform(0, 1, len(d)) ** 3 > 0.2) \
        * np.sin(np.pi * d / 0.45) * 0.35
    # elevator ding: two inharmonic bell strikes
    def bell(f, dur):
        x = t(dur)
        return sum(a * np.sin(2 * np.pi * f * r * x) * np.exp(-x * dk) for r, a, dk in
                   ((1, 1, 2.2), (2.76, .4, 4), (5.4, .2, 7), (8.9, .08, 12))) * np.minimum(1, x / 0.002)
    dg = np.zeros(int(2.0 * SR))
    b1 = bell(mtof(88), 1.6)
    b2 = bell(mtof(84), 1.6)
    dg[:len(b1)] += b1
    i = int(0.32 * SR)
    dg[i:i + len(b2)] += b2[: len(dg) - i]
    S["ding"] = dg * 0.35
    # desk phone: 2 rings of a 440+480 Hz trill
    d = t(2.2)
    ring = (np.sin(2 * np.pi * 440 * d) + np.sin(2 * np.pi * 480 * d)) * (np.sin(2 * np.pi * 20 * d) > 0)
    gate = ((d % 1.1) < 0.7).astype(float)
    S["phone"] = fft_filter(ring * gate, hi=3000) * 0.25
    ib = np.concatenate([bell(mtof(79), .5)[: int(.5 * SR)], bell(mtof(72), 1.0)])
    S["intercom"] = (ib + fft_filter(noise(len(ib)), lo=400, hi=3000) * 0.04) * 0.35
    d = t(0.7)
    flint = np.zeros(len(d))
    flint[:int(0.01 * SR)] = noise(int(0.01 * SR))
    S["lighter"] = flint * 0.9 + fft_filter(noise(len(d)), lo=200, hi=2500) * np.exp(-((d - 0.25) ** 2) / 0.02) * 0.4
    d = t(0.55)
    sl = fft_filter(noise(len(d)), lo=400, hi=3000) * np.sin(np.pi * d / 0.55) ** 2
    S["slurp"] = sl * (0.6 + 0.4 * np.sin(2 * np.pi * 25 * d)) * 0.6
    d = t(0.7)
    S["vend"] = np.sin(2 * np.pi * 55 * d) * np.exp(-d * 14) * 0.9 + fft_filter(noise(len(d)), lo=600, hi=4000) \
        * np.exp(-d * 5) * (np.sin(2 * np.pi * 18 * d) > 0.3) * 0.25
    S["vend_beep"] = np.concatenate([np.concatenate([tone(1650, .06, "square", 3), np.zeros(int(.05 * SR))]) for _ in range(3)]) * 0.3
    d = t(0.28)
    S["page"] = fft_filter(noise(len(d)), lo=1500, hi=8000) * np.sin(np.pi * d / 0.28) ** 3 * 0.5
    S["pager"] = np.concatenate([np.concatenate([tone(2800, .07, "square", 2), np.zeros(int(.06 * SR))]) for _ in range(4)]) * 0.3
    S["bsod"] = tone(880, 0.25, "square", 1) * 0.35
    # fluorescent hum: exactly 240 cycles of 120 Hz = seamless 2 s loop
    d = np.arange(2 * SR) / SR
    hum = (np.sin(2 * np.pi * 120 * d) + 0.5 * np.sin(2 * np.pi * 240 * d) + 0.25 * np.sin(2 * np.pi * 360 * d)
           + 0.1 * np.sign(np.sin(2 * np.pi * 120 * d)))
    S["hum"] = hum * 0.08
    # modem handshake (original synthesis): dial tones, ring, answer tone, training screech
    parts = []
    dtmf = {"1": (697, 1209), "9": (852, 1477), "5": (770, 1336), "3": (697, 1477), "7": (852, 1209), "6": (770, 1477)}
    parts.append(np.zeros(int(.2 * SR)))
    for digit in "5551996":
        f1, f2 = dtmf.get(digit, (770, 1336))
        x = t(.09)
        parts.append((np.sin(2 * np.pi * f1 * x) + np.sin(2 * np.pi * f2 * x)) * 0.25)
        parts.append(np.zeros(int(.06 * SR)))
    x = t(.9)
    parts.append((np.sin(2 * np.pi * 440 * x) + np.sin(2 * np.pi * 480 * x)) * 0.15 * (x < 0.6))
    x = t(1.0)
    parts.append(np.sin(2 * np.pi * 2100 * x + np.pi * (np.floor(x / 0.45) % 2)) * 0.3)
    x = t(1.4)
    hop = np.repeat(rng.choice([980, 1180, 1650, 1850, 2400, 600, 3000], size=int(1.4 / 0.03) + 1), int(0.03 * SR))[: len(x)]
    fsk = np.sin(2 * np.pi * np.cumsum(hop) / SR) * 0.3 + fft_filter(noise(len(x)), lo=1500, hi=4500) * 0.25 * (np.sin(2 * np.pi * 3 * x) > 0)
    parts.append(fsk)
    x = t(0.8)
    parts.append(fft_filter(noise(len(x)), lo=300, hi=3400) * 0.3 * np.exp(-x * 1.5))
    S["modem"] = fft_filter(np.concatenate(parts), lo=300, hi=3400)
    # PANES 96 startup chord (original): an Fmaj9 swell with shimmer
    x = t(3.2)
    chord = sum(np.sin(2 * np.pi * mtof(n) * x) * (1 + 0.2 * np.sin(2 * np.pi * (0.7 + k * 0.13) * x))
                for k, n in enumerate((53, 60, 64, 67, 69, 76, 79)))
    S["startup"] = chord * np.minimum(1, x / 0.6) * np.exp(-np.maximum(0, x - 1.2) * 1.6) * 0.12
    return S


# ------------------------------------------------------------------ encode
def write_ogg(path, data, stereo=None):
    import aud
    if data.ndim == 1:
        data = np.stack([data, data], axis=1)
    data = np.clip(data, -1, 1).astype(np.float32)
    snd = aud.Sound.buffer(data, SR)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    snd.write(path, rate=SR, channels=aud.CHANNELS_STEREO, format=aud.FORMAT_S16,
              container=aud.CONTAINER_OGG, codec=aud.CODEC_VORBIS, bitrate=112000)
    print("wrote", os.path.relpath(path, ROOT), "%.2fs" % (len(data) / SR))


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not argv or "sfx" in argv:
        for name, x in sfx_bank().items():
            write_ogg(os.path.join(OUT_SFX, name + ".ogg"), x)
    if not argv or "music" in argv:
        m, L = render_music(92.0, False)
        write_ogg(os.path.join(OUT_MUSIC, "lounge.ogg"), m)
        m2, L2 = render_music(120.0, True)
        write_ogg(os.path.join(OUT_MUSIC, "lounge_tense.ogg"), m2)
