"""Generates every texture in assets/textures procedurally (64x64 .. 64x128, 15-bit colour).
Run:  blender -b -P tools/blender/make_textures.py
All textures are original, procedurally generated art."""
import os, sys, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ps1kit as K  # noqa: E402


def clamp(v):
    return max(0, min(255, int(v)))


def img(w, h, fn):
    return [fn(x, y) for y in range(h) for x in range(w)]


def save(name, w, h, px):
    K.write_png(os.path.join(K.TEXTURES, name + ".png"), px, w, h)
    print("texture", name, w, h)


def noise_grid(w, h, seed, amp):
    r = random.Random(seed)
    return [[r.uniform(-amp, amp) for _ in range(w)] for _ in range(h)]


def carpet():
    """Classic ugly 1990s office carpet: dark teal with confetti squiggles."""
    w = h = 64
    r = random.Random(7)
    n = noise_grid(w, h, 1, 10)
    px = [[(52 + n[y][x], 72 + n[y][x], 88 + n[y][x]) for x in range(w)] for y in range(h)]
    cols = [(150, 70, 130), (60, 150, 150), (200, 160, 60), (110, 80, 160), (190, 90, 80)]
    for _ in range(70):
        c = r.choice(cols)
        x, y = r.randrange(w), r.randrange(h)
        dx, dy = r.choice([(1, 0), (0, 1), (1, 1), (1, -1)])
        for k in range(r.randint(2, 4)):
            px[(y + dy * k + (k % 2)) % h][(x + dx * k) % w] = c
    save("carpet", w, h, [px[y][x] for y in range(h) for x in range(w)])


def ceiling():
    w = h = 64
    r = random.Random(3)
    n = noise_grid(w, h, 2, 6)
    def f(x, y):
        if x % 32 == 0 or y % 32 == 0:
            return (150, 148, 140)
        v = 214 + n[y][x]
        if r.random() < 0.06:
            v -= 40
        return (v, v - 3, v - 14)
    save("ceiling", w, h, img(w, h, f))


def wall():
    w = h = 64
    n = noise_grid(w, h, 4, 5)
    def f(x, y):
        s = 4 * math.sin(x * 0.8) + n[y][x]
        return (196 + s, 186 + s, 160 + s)
    save("wall", w, h, img(w, h, f))


def fabric():
    w = h = 64
    n = noise_grid(w, h, 5, 7)
    def f(x, y):
        v = 8 if ((x // 2 + y // 2) % 2) else -6
        v += n[y][x]
        return (92 + v, 104 + v, 128 + v)
    save("fabric", w, h, img(w, h, f))


def wood():
    w = h = 64
    n = noise_grid(w, h, 6, 5)
    def f(x, y):
        b = 14 * math.sin(y * 0.45 + 3 * math.sin(x * 0.09)) + n[y][x]
        return (176 + b, 132 + b * 0.8, 86 + b * 0.6)
    save("wood", w, h, img(w, h, f))


def lino():
    w = h = 64
    n = noise_grid(w, h, 8, 8)
    def f(x, y):
        a = ((x // 16) + (y // 16)) % 2
        base = (226, 216, 186) if a else (148, 98, 72)
        return tuple(c + n[y][x] for c in base)
    save("lino", w, h, img(w, h, f))


def tile():
    w = h = 64
    n = noise_grid(w, h, 9, 6)
    def f(x, y):
        if x % 32 in (0, 31) or y % 32 in (0, 31):
            return (120, 116, 108)
        v = n[y][x] + (6 if ((x // 32 + y // 32) % 2) else 0)
        return (184 + v, 178 + v, 164 + v)
    save("tile", w, h, img(w, h, f))


def concrete():
    w = h = 64
    r = random.Random(11)
    n = noise_grid(w, h, 10, 14)
    px = [[(146 + n[y][x],) * 3 for x in range(w)] for y in range(h)]
    for _ in range(3):
        x, y = r.randrange(w), r.randrange(h)
        for k in range(20):
            px[y % h][x % w] = (96, 96, 94)
            x += r.choice((0, 1, 1))
            y += r.choice((-1, 0, 1))
    for y in range(h):
        px[y][0] = px[y][63] = (118, 118, 114)
    save("concrete", w, h, [px[y][x] for y in range(h) for x in range(w)])


def metal():
    w = h = 64
    n = noise_grid(w, 1, 12, 16)[0]
    n2 = noise_grid(w, h, 13, 4)
    def f(x, y):
        v = 150 + n[x] + n2[y][x]
        return (v, v + 3, v + 8)
    save("metal", w, h, img(w, h, f))


def vending():
    w, h = 64, 128
    r = random.Random(14)
    px = [[(40, 40, 46)] * w for _ in range(h)]
    snack = [(200, 50, 40), (230, 190, 50), (60, 120, 200), (90, 170, 70), (220, 120, 40), (160, 70, 150)]
    for y in range(6, 100):
        for x in range(4, 46):
            px[y][x] = (24, 34, 44)  # dark glass
    for row in range(6):
        y0 = 10 + row * 15
        for col in range(5):
            x0 = 6 + col * 8
            c = r.choice(snack)
            for y in range(y0, y0 + 9):
                for x in range(x0, x0 + 6):
                    px[y][x] = c if (y - y0) > 1 else tuple(min(255, v + 50) for v in c)
        for x in range(4, 46):
            px[y0 + 11][x] = (150, 150, 150)
    for y in range(10, 60):  # selection panel
        for x in range(49, 60):
            px[y][x] = (170, 170, 176)
    for k in range(12):
        x, y = 51 + (k % 3) * 3, 14 + (k // 3) * 6
        px[y][x] = px[y][x + 1] = (60, 60, 60)
    for y in range(64, 72):
        for x in range(51, 58):
            px[y][x] = (20, 20, 20)
    for y in range(106, 120):  # pickup bin
        for x in range(8, 42):
            px[y][x] = (16, 16, 18)
    for x in range(w):  # bright header
        for y in range(0, 4):
            px[y][x] = (190, 40, 40)
    save("vending", w, h, [px[y][x] for y in range(h) for x in range(w)])


def server():
    w, h = 64, 128
    r = random.Random(15)
    px = [[(30, 30, 34)] * w for _ in range(h)]
    for unit in range(14):
        y0 = 4 + unit * 9
        for y in range(y0, y0 + 7):
            for x in range(4, 60):
                px[y][x] = (52, 52, 58) if y > y0 else (80, 80, 88)
        for k in range(3):
            c = r.choice([(80, 230, 90), (240, 170, 40), (80, 230, 90), (230, 60, 40)])
            px[y0 + 3][50 + k * 3] = c
        for x in range(8, 30, 4):
            px[y0 + 4][x] = (24, 24, 26)
    save("server", w, h, [px[y][x] for y in range(h) for x in range(w)])


def poster():
    """An original motivational poster: sunset over mountains, blank caption bar."""
    w = h = 64
    def f(x, y):
        if x < 3 or x > 60 or y < 3 or y > 60:
            return (20, 20, 22)
        if y > 46:
            if y in (50, 51) and 14 < x < 50:
                return (230, 226, 210)
            if y in (55,) and 20 < x < 44:
                return (160, 156, 150)
            return (20, 20, 22)
        ridge = 30 + 6 * math.sin(x * 0.21) + 4 * math.sin(x * 0.53)
        if y > ridge:
            return (40, 30, 60)
        sun = (x - 40) ** 2 + (y - 26) ** 2
        if sun < 30:
            return (250, 210, 90)
        t = (y - 3) / 40
        return (90 + 140 * t, 60 + 50 * t, 140 - 40 * t)
    save("poster", w, h, img(w, h, f))


def whiteboard():
    w, h = 64, 32
    r = random.Random(16)
    px = [[(236, 236, 232)] * w for _ in range(h)]
    for y in range(h):
        px[y][0] = px[y][63] = (150, 150, 154)
    for x in range(w):
        px[0][x] = px[31][x] = (150, 150, 154)
    def rect(x0, y0, x1, y1, c):
        for x in range(x0, x1 + 1):
            px[y0][x] = px[y1][x] = c
        for y in range(y0, y1 + 1):
            px[y][x0] = px[y][x1] = c
    rect(5, 5, 18, 12, (40, 60, 170))
    rect(26, 5, 40, 12, (40, 60, 170))
    rect(46, 18, 58, 26, (180, 40, 40))
    for x in range(19, 26):
        px[8][x] = (30, 30, 30)
    for k in range(10):
        px[13 + k][40 + k // 2] = (30, 30, 30)
    for k in range(25):
        px[20 + int(3 * math.sin(k * 0.6))][6 + k] = (30, 120, 50)
    save("whiteboard", w, h, [px[y][x] for y in range(h) for x in range(w)])


if __name__ == "__main__":
    for fn in (carpet, ceiling, wall, fabric, wood, lino, tile, concrete, metal, vending, server,
               poster, whiteboard):
        fn()
