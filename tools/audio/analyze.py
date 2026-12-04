"""Sanity checks for the generated music: peak/RMS, clipping, loop-seam continuity,
and a spectrogram + waveform PNG (tools/test/out/audio_*.png) for visual inspection.
Run:  blender -b -P tools/audio/analyze.py"""
import os, sys, struct, zlib
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_audio as A  # noqa: E402

OUT = os.path.join(A.ROOT, "tools", "test", "out")


def png(path, img):
    h, w, _ = img.shape
    raw = b"".join(b"\x00" + img[y].astype(np.uint8).tobytes() for y in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + \
        chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def report(name, x, L):
    mono = x.mean(axis=1)
    peak = np.max(np.abs(x))
    rms = np.sqrt(np.mean(mono ** 2))
    seam = np.abs(x[0] - x[-1]).max()
    n50 = int(0.05 * A.SR)
    rms_head = np.sqrt(np.mean(mono[:n50] ** 2))
    rms_tail = np.sqrt(np.mean(mono[-n50:] ** 2))
    clip = np.mean(np.abs(x) > 0.99)
    print(f"[audio] {name}: {L:.2f}s peak={peak:.2f} rms={20*np.log10(rms):.1f}dBFS "
          f"seam_jump={seam:.3f} head/tail_rms={rms_head:.3f}/{rms_tail:.3f} clipped={clip*100:.3f}%")
    # spectrogram 640x200 + waveform 640x60
    W, H = 640, 200
    hop = len(mono) // W
    win = 2048
    spec = np.zeros((H, W))
    for i in range(W):
        seg = mono[i * hop: i * hop + win]
        if len(seg) < win:
            seg = np.pad(seg, (0, win - len(seg)))
        mag = np.abs(np.fft.rfft(seg * np.hanning(win)))
        # log-frequency rows 40 Hz .. 12 kHz
        freqs = np.fft.rfftfreq(win, 1 / A.SR)
        rows = np.geomspace(40, 12000, H)
        spec[:, i] = np.interp(rows, freqs, mag)[::-1]
    spec = 20 * np.log10(spec + 1e-6)
    spec = np.clip((spec - spec.max() + 70) / 70, 0, 1)
    img = np.zeros((H + 60, W, 3))
    img[:H, :, 0] = spec ** 0.8 * 255
    img[:H, :, 1] = spec ** 1.6 * 230
    img[:H, :, 2] = spec ** 0.5 * 120
    for i in range(W):
        seg = mono[i * hop:(i + 1) * hop]
        a = int(np.max(np.abs(seg)) * 28) if len(seg) else 0
        img[H + 30 - a:H + 30 + a + 1, i, :] = [90, 200, 160]
    png(os.path.join(OUT, f"audio_{name}.png"), img)


if __name__ == "__main__":
    m, L = A.render_music(92.0, False)
    report("lounge", m, L)
    m2, L2 = A.render_music(120.0, True)
    report("lounge_tense", m2, L2)
