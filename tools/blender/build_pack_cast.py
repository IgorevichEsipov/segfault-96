"""Builds Dev, Priya and Frank in the style of the PS1 90s Office pack, so the whole cast matches.

The geometry builders (ring-lofted prisms, per-face-textured boxes), the 128x128 atlas layout and the
head/limb painting conventions are adapted from the pack's own generator
(tools/blender/ps1_office_pack/make_ps1_office.py). The new part here is the three characters' designs
and their painted textures. The finished parts go through the same rigging step as the pack characters
(import_ps1_pack.rig_and_export): bound to the game skeleton, full animation set baked, exported as
assets/models/char_<id>.glb, texture at assets/textures/pack_<id>.png.
Run:  blender -b -P tools/blender/build_pack_cast.py [-- dev priya frank]
"""
import os, sys, math
import bpy, bmesh
import numpy as np
from mathutils import Vector, Matrix, Euler

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ps1kit as K  # noqa: E402
import import_ps1_pack as PACK  # noqa: E402


# ----------------------------------------------------------------- colours / canvas (pack conventions)
def H(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c)


class Cv:
    def __init__(s, w, h, c=(0, 0, 0)):
        s.w, s.h = w, h
        s.a = np.zeros((h, w, 4), np.uint8)
        s.a[..., 3] = 255
        s.a[..., :3] = c

    def r(s, x, y, w, h, c):
        x0, y0 = max(0, int(x)), max(0, int(y))
        x1, y1 = min(s.w, int(x + w)), min(s.h, int(y + h))
        if x1 > x0 and y1 > y0:
            s.a[y0:y1, x0:x1, :3] = c

    def p(s, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < s.w and 0 <= y < s.h:
            s.a[y, x, :3] = c

    def dith(s, x, y, w, h, c, mode=0):
        for j in range(int(y), int(y + h)):
            for i in range(int(x), int(x + w)):
                if mode == 0 and (i + j) % 2 == 0:
                    s.p(i, j, c)
                if mode == 1 and i % 2 == 0 and j % 2 == 0:
                    s.p(i, j, c)
                if mode == 2 and (i + 2 * j) % 4 == 0:
                    s.p(i, j, c)

    def noise(s, x, y, w, h, c, prob, seed=1):
        rng = np.random.RandomState(seed)
        for j in range(int(y), int(y + h)):
            for i in range(int(x), int(x + w)):
                if rng.rand() < prob:
                    s.p(i, j, c)


TEXTURES = {}


def save_tex(name, cv):
    """Saves assets/textures/pack_<name>.png (15-bit) and keeps an image for UV sizing."""
    px = [tuple(int(v) for v in cv.a[y, x, :3]) for y in range(cv.h) for x in range(cv.w)]
    path = os.path.join(K.TEXTURES, "pack_%s.png" % name[4:])
    K.write_png(path, px, cv.w, cv.h)
    TEXTURES[name] = (None, cv.w, cv.h)
    return name


def mat_for(tex):
    return K.get_material("PS1_" + tex)   # renamed to tex_pack_* by the rigging step


# ----------------------------------------------------------------- mesh builders (pack conventions)
def uvpx(tex, rect, u, v):
    _, W, Hh = TEXTURES[tex]
    rx, ry, rw, rh = rect
    x = rx + u * rw
    y = ry + (1 - v) * rh
    return (x / W, 1 - y / Hh)


def finish(bm, name, tex, vc_height=1.75, vc_min=0.78):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set('use_smooth', [False] * len(me.polygons))   # flat / faceted
    col = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    me.color_attributes.active_color = col
    for li, loop in enumerate(me.loops):
        z = me.vertices[loop.vertex_index].co.z
        b = vc_min + (1 - vc_min) * max(0.0, min(1.0, z / vc_height))   # baked ground darkening
        col.data[li].color = (b, b, b, 1.0)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat_for(tex))
    return ob


def prism(name, prof, rings, tex, side, top=None, bot=None, M=Matrix()):
    """Ring-lofted prism. prof: CCW (from above) unit profile; rings: (z, sx, sy[, dx, dy, tilt])."""
    n = len(prof)
    cum = [0.0]
    for i in range(n):
        a, b = Vector(prof[i]), Vector(prof[(i + 1) % n])
        cum.append(cum[-1] + (b - a).length)
    U = [c / cum[-1] for c in cum]
    zs = [r[0] for r in rings]
    z0, z1 = min(zs), max(zs)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    vs, loc = [], []
    for r in rings:
        z, sx, sy = r[0], r[1], r[2]
        dx = r[3] if len(r) > 3 else 0
        dy = r[4] if len(r) > 4 else 0
        tilt = r[5] if len(r) > 5 else 0
        ring, lring = [], []
        for px, py in prof:
            x, y = dx + px * sx, dy + py * sy
            ring.append(bm.verts.new(M @ Vector((x, y, z + tilt * y))))
            lring.append((x, y))
        vs.append(ring)
        loc.append(lring)
    V = [(z - z0) / (z1 - z0) for z in zs]
    for j in range(len(rings) - 1):
        for i in range(n):
            i2 = (i + 1) % n
            f = bm.faces.new([vs[j][i], vs[j][i2], vs[j + 1][i2], vs[j + 1][i]])
            for lp, (u, v) in zip(f.loops, [(U[i], V[j]), (U[i + 1], V[j]), (U[i + 1], V[j + 1]), (U[i], V[j + 1])]):
                lp[uvl].uv = uvpx(tex, side, u, v)

    def cap(ringi, rect, flip):
        pts = loc[ringi]
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        mnx, mxx, mny, mxy = min(xs), max(xs), min(ys), max(ys)
        order = list(range(n))[::-1] if flip else list(range(n))
        f = bm.faces.new([vs[ringi][i] for i in order])
        for lp, i in zip(f.loops, order):
            u = (pts[i][0] - mnx) / max(1e-6, mxx - mnx)
            v = (pts[i][1] - mny) / max(1e-6, mxy - mny)
            lp[uvl].uv = uvpx(tex, rect, u, v)
    if top:
        cap(len(rings) - 1, top, False)
    if bot:
        cap(0, bot, True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(bm, name, tex)


def box6(name, size, tex, faces, M=Matrix()):
    sx, sy, sz = size[0] / 2, size[1] / 2, size[2] / 2
    F = {
        'front': [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)],
        'back': [(1, 1, -1), (-1, 1, -1), (-1, 1, 1), (1, 1, 1)],
        'right': [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)],
        'left': [(-1, 1, -1), (-1, -1, -1), (-1, -1, 1), (-1, 1, 1)],
        'top': [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
        'bottom': [(-1, 1, -1), (1, 1, -1), (1, -1, -1), (-1, -1, -1)],
    }
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new('UVMap')
    cache = {}

    def gv(c):
        if c not in cache:
            cache[c] = bm.verts.new(M @ Vector((c[0] * sx, c[1] * sy, c[2] * sz)))
        return cache[c]
    for fn, cs in F.items():
        rect = faces.get(fn, faces.get('all'))
        f = bm.faces.new([gv(c) for c in cs])
        for lp, uv in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
            lp[uvl].uv = uvpx(tex, rect, *uv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(bm, name, tex)


T = Matrix.Translation


def R(rx=0, ry=0, rz=0):
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'XYZ').to_matrix().to_4x4()


def S(s):
    return Matrix.Scale(s, 4)


HEAD = [(0, 1), (-.6, 1), (-1, .5), (-1, -.5), (-.6, -1), (.6, -1), (1, -.5), (1, .5), (.6, 1)]
TORSO = [(0, 1), (-.75, 1), (-1, .6), (-1, -.6), (-.75, -1), (.75, -1), (1, -.6), (1, .6), (.75, 1)]
LIMB = [(0, 1), (-1, 1), (-1, -1), (1, -1), (1, 1)]
BOX4 = [(-1, 1), (-1, -1), (1, -1), (1, 1)]

R_HEAD = (0, 0, 128, 40); R_HAIRTOP = (0, 40, 16, 16); R_SKINCAP = (16, 40, 16, 16); R_TTOP = (32, 40, 16, 16)
R_TBOT = (48, 40, 16, 16); R_HAIR = (64, 40, 48, 16); R_LENS = (112, 40, 8, 8); R_FRAME = (120, 40, 8, 8)
R_PAD = (112, 48, 16, 8); R_TORSO = (0, 56, 128, 40); R_ARM = (0, 96, 40, 24); R_HAND = (40, 96, 24, 12)
R_HANDCAP = (40, 108, 8, 8); R_ARMCAP = (48, 108, 8, 8); R_LEGCAP = (56, 108, 8, 8); R_LEG = (64, 96, 40, 24)
R_SHOE = (104, 96, 24, 12); R_SHOECAP = (104, 108, 8, 8); R_SKIRT = (0, 120, 64, 8)


def SW(k):
    return (64 + 8 * k, 120, 8, 8)


# ----------------------------------------------------------------- painting
def paint_head(cv, P):
    """Head wrap: x 0..128 around the head (front at x=64), rows 0..40 from crown to neck."""
    sk, skd, hr, hrd = P['skin'], shade(P['skin'], .82), P['hair'], shade(P['hair'], .7)
    cv.r(0, 0, 128, 40, sk)
    cv.r(0, 32, 128, 8, shade(sk, .9))
    cx = 64
    for x in range(128):
        d = abs(x + .5 - cx)
        if d <= 22:
            hb = P['hairline']
        elif d <= 41:
            hb = P['side'] if not (22 < d < 26) else P['side'] + 4
        else:
            hb = P['back']
        cv.r(x, 0, 1, hb, hr)
        if x % 3 == 0:
            cv.r(x, 0, 1, max(0, hb - 2), hrd)
        if hb > 0:
            cv.p(x, hb - 1, hrd)
    if P.get('bald'):          # bare crown all round; the fringe survives only lower on the sides/back
        cv.r(0, 0, 128, 9, sk)
        cv.r(56, 2, 16, 2, shade(sk, 1.08))           # shine
    for ex in (32, 96):        # ears
        cv.r(ex - 2, 13, 4, 7, sk)
        cv.r(ex - 2, 13, 1, 7, skd)
        cv.r(ex + 1, 13, 1, 7, skd)
        cv.p(ex, 15, skd)
        cv.p(ex, 16, skd)
    if P.get('beard'):         # full beard: jaw, chin, cheeks, sideburns, moustache
        bc, bcd = P['beard'], shade(P['beard'], .75)
        for y in range(18, 33):
            for x in range(cx - 21, cx + 21):
                d = abs(x + .5 - cx)
                if (y >= 22 and d < 20) or (y >= 18 and 14 < d < 21) or (y >= 21 and d < 6):
                    cv.p(x, y, bc if (x * 3 + y) % 4 else bcd)
        for x in range(cx - 23, cx - 18):
            cv.r(x, 10, 1, 10, bc)
        for x in range(cx + 18, cx + 23):
            cv.r(x, 10, 1, 10, bc)
    for sgn in (-1, 1):
        e0 = cx + 4 if sgn > 0 else cx - 9
        cv.r(e0, 14, 5, 1, P.get('lash', (30, 20, 20)))
        cv.r(e0, 15, 5, 1, (240, 240, 235))
        cv.r(e0 + 1 if sgn < 0 else e0 + 2, 15, 2, 1, P['iris'])
        cv.r(e0 - (1 if sgn < 0 else 0), 11, 6, 1 + P.get('thickbrow', 0), P.get('brow', hrd))
        if P.get('blush'):
            cv.r(e0 + (0 if sgn < 0 else 1), 21, 4, 1, P['blush'])
        if P.get('bags'):
            cv.r(e0, 17, 5, 1, shade(sk, .86))
    cv.r(cx - 1, 17, 1, 3, skd)
    cv.p(cx - 2, 20, skd)
    cv.p(cx + 1, 20, skd)
    cv.r(cx - 1, 20, 2, 1, shade(sk, .9))
    m = P.get('mouth', 'flat')
    lips = P.get('lips', shade(sk, .65))
    if m == 'flat':
        cv.r(cx - 3, 26, 6, 1, lips)
    if m == 'smile':
        cv.r(cx - 3, 26, 6, 1, lips); cv.p(cx - 4, 25, lips); cv.p(cx + 3, 25, lips)
    if m == 'frown':
        cv.r(cx - 3, 26, 6, 1, lips); cv.p(cx - 4, 27, lips); cv.p(cx + 3, 27, lips)
    if P.get('wrinkles'):
        for y in (6, 8):
            cv.r(cx - 10, y, 20, 1, shade(sk, .84))
        for sgn in (-1, 1):
            cv.p(cx + sgn * 15, 14, skd); cv.p(cx + sgn * 16, 15, skd)
    if not P.get('beard'):
        cv.r(cx - 8, 31, 16, 1, skd)
    # caps + hair shell texture
    cv.r(*R_HAIRTOP, sk if P.get('bald') else hr)
    if not P.get('bald'):
        cv.dith(*R_HAIRTOP, hrd, 1)
    cv.r(*R_SKINCAP, shade(sk, .85))
    x0, y0, w, h = R_HAIR
    cv.r(x0, y0, w, h, hr)
    rng = np.random.RandomState(int(sum(hr)))
    cv.dith(x0, y0 + 3, w, 3, shade(hr, 1.3), 0)
    for x in range(x0, x0 + w):
        if rng.rand() < .45:
            L = rng.randint(4, h)
            y1 = rng.randint(0, h - L + 1)
            for k in range(L):
                cv.p(x + k // 4, y0 + y1 + k, hrd)
    for x in range(x0, x0 + w, 2):
        cv.r(x, y0 + h - 1 - rng.randint(0, 3), 1, 3, shade(hr, .85))


def paint_common(cv, P):
    sl, slx = P['sleeve'], shade(P['sleeve'], .8)
    cv.r(*R_ARM, sl)
    cv.dith(*R_ARM, slx, 2)
    cv.r(0, 108, 40, 1, slx)
    if P.get('cuff'):
        cv.r(0, 117, 40, 3, P['cuff'])
    cv.r(*R_ARMCAP, P.get('cuff', sl))
    sk = P['skin']
    cv.r(*R_HAND, sk)
    cv.r(*R_HANDCAP, shade(sk, .85))
    for x in range(40, 64, 3):
        cv.r(x, 104, 1, 4, shade(sk, .78))
    pt, ptd = P['pants'], shade(P['pants'], .78)
    cv.r(*R_LEG, pt)
    cv.dith(*R_LEG, shade(pt, .9), 2)
    cv.r(84, 96, 1, 24, ptd)
    cv.r(64, 119, 40, 1, ptd)
    cv.r(*R_LEGCAP, pt)
    so = P['shoe']
    cv.r(*R_SHOE, so)
    cv.r(104, 97, 24, 1, shade(so, 1.6))
    cv.r(104, 106, 24, 2, P.get('sole', shade(so, .5)))
    if P.get('stripe'):
        cv.r(104, 101, 24, 2, P['stripe'])
    cv.r(*R_SHOECAP, P.get('sole', shade(so, .5)))
    cv.r(*R_PAD, sl)


def plaid(cv, rect, base, line, dark, step=6, seed=1):
    x0, y0, w, h = rect
    cv.r(x0, y0, w, h, base)
    for x in range(x0, x0 + w, step):
        cv.r(x, y0, 2, h, dark)
        cv.r(x + 3, y0, 1, h, line)
    for y in range(y0, y0 + h, step):
        cv.r(x0, y, w, 2, dark)
        cv.r(x0, y + 3, w, 1, line)


def tex_dev():
    cv = Cv(128, 128)
    paint_head(cv, dict(skin=H('#e2ad86'), hair=H('#2c221e'), iris=H('#4a3020'), hairline=5, side=10, back=22,
                        mouth='flat', beard=H('#2c221e'), brow=H('#1e1612'), thickbrow=1))
    lj, ljd, ljh = H('#4e2e22'), H('#3a2018'), H('#7a4a36')      # leather jacket
    cv.r(*R_TORSO, lj)
    cv.noise(*R_TORSO, ljd, .25, 4)
    for x in range(0, 128, 7):                                    # leather creases + sheen
        cv.r(x, 60 + (x * 3) % 9, 1, 12, ljh)
    hood = H('#e87028')
    for row in range(56, 93):                                     # open front shows the hoodie
        w = 11 + (row - 56) // 9
        cv.r(64 - w, row, 2 * w, 1, hood)
        cv.p(64 - w - 1, row, H('#24140e'))
        cv.p(64 + w, row, H('#24140e'))
    cv.dith(52, 56, 24, 36, shade(hood, .9), 2)
    cv.r(60, 56, 1, 9, (240, 240, 235)); cv.r(67, 56, 1, 9, (240, 240, 235))   # drawstrings
    cv.r(55, 82, 18, 1, shade(hood, .7))                          # kangaroo pocket
    for k in range(7):                                            # a little smiley doodle
        cv.p(60 + k, 72 + (1 if 0 < k < 6 else 0), shade(hood, .55))
    cv.r(0, 56, 128, 2, H('#3a8a46'))                             # green hood lining at the collar
    cv.r(*R_TTOP, hood)
    cv.r(0, 93, 128, 3, H('#d8bcbc'))                             # sweatpants waist
    cv.r(*R_TBOT, H('#d8bcbc'))
    paint_common(cv, dict(sleeve=lj, skin=H('#e2ad86'), pants=H('#d8bcbc'), shoe=(238, 238, 234),
                          sole=(170, 170, 176), stripe=H('#283c78')))
    for x in range(0, 40, 6):                                     # sleeve creases
        cv.r(x, 98, 1, 18, ljh)
    cv.r(64, 116, 40, 4, H('#b89c9c'))                            # elastic cuffs
    for x in range(64, 104, 2):
        cv.p(x, 117, H('#a08888'))
    for x in range(66, 104, 9):                                   # sweatpant folds
        cv.r(x, 100, 1, 12, H('#c0a4a4'))
    cv.r(*SW(0), hood); cv.dith(*SW(0), shade(hood, .85), 1)
    cv.r(*SW(1), H('#3a8a46'))
    return save_tex('tex_dev', cv)


def tex_priya():
    cv = Cv(128, 128)
    sk = H('#966446')
    paint_head(cv, dict(skin=sk, hair=H('#1c1618'), iris=H('#2a1a12'), hairline=7, side=14, back=30,
                        mouth='smile', lips=H('#a85050'), blush=H('#b8705c'), lash=(15, 10, 10), brow=H('#1c1618')))
    cd, cdd = H('#d8b040'), H('#b8942c')                          # mustard knit cardigan
    cv.r(*R_TORSO, cd)
    for x in range(0, 128, 2):
        cv.r(x, 56, 1, 36, cdd)                                   # knit ribs
    for row in range(56, 91):                                     # white blouse in the open front
        w = 8
        cv.r(64 - w, row, 2 * w, 1, (244, 242, 236))
        cv.p(64 - w - 1, row, shade(cdd, .8))
        cv.p(64 + w, row, shade(cdd, .8))
    for by in range(62, 90, 6):
        cv.r(54, by, 2, 2, (240, 230, 200))                       # cardigan buttons
    for k in range(14):                                           # lanyard + badge
        cv.p(59 + k // 3, 57 + k, H('#2050c0'))
        cv.p(68 - k // 3, 57 + k, H('#2050c0'))
    cv.r(60, 71, 7, 8, (250, 250, 250)); cv.r(60, 71, 7, 2, H('#2050c0')); cv.r(61, 74, 2, 2, sk)
    cv.r(0, 90, 128, 2, H('#6a4022')); cv.r(63, 90, 2, 2, (200, 180, 120))   # belt
    kh = H('#c8b48a')
    cv.r(0, 92, 128, 4, kh)
    cv.r(*R_TTOP, (244, 242, 236))
    cv.r(*R_TBOT, kh)
    paint_common(cv, dict(sleeve=cd, cuff=cdd, skin=sk, pants=kh, shoe=H('#6a4022')))
    for x in range(0, 40, 2):
        cv.r(x, 96, 1, 21, cdd)
    cv.r(*SW(0), H('#1c1618'))
    return save_tex('tex_priya', cv)


def tex_frank():
    cv = Cv(128, 128)
    sk = H('#e8b896')
    paint_head(cv, dict(skin=sk, hair=H('#a8a8a6'), iris=H('#4a6a8a'), hairline=0, side=14, back=26, bald=True,
                        mouth='frown', beard=H('#b4b4b0'), brow=H('#8a8a88'), thickbrow=1, wrinkles=True, bags=True))
    plaid(cv, R_TORSO, H('#3e5a3a'), H('#c0a870'), H('#2a3e28'))
    for x in (50, 78, 12, 116):                                   # red suspenders, front + back
        cv.r(x, 56, 3, 36, H('#b02a2a'))
    cv.r(68, 63, 7, 8, (226, 230, 232))                           # pocket protector + pens
    for k, c in enumerate(((40, 70, 200), (200, 40, 40), (30, 30, 30))):
        cv.r(69 + k * 2, 60, 1, 4, c)
    for by in range(60, 90, 6):
        cv.p(64, by, (230, 220, 190))                             # shirt buttons
    kh = H('#c4b28c')
    cv.r(0, 90, 128, 6, kh)
    cv.r(*R_TTOP, H('#3e5a3a'))
    cv.r(*R_TBOT, kh)
    paint_common(cv, dict(sleeve=H('#3e5a3a'), skin=sk, pants=kh, shoe=H('#5a3418')))
    plaid(cv, R_ARM, H('#3e5a3a'), H('#c0a870'), H('#2a3e28'), 5, 2)
    cv.r(0, 117, 40, 3, H('#2a3e28'))
    cv.r(*R_LENS, (25, 20, 18)); cv.r(113, 41, 6, 6, H('#c8dcec'))
    cv.r(114, 43, 4, 1, (30, 20, 20)); cv.r(114, 44, 4, 1, (245, 245, 240)); cv.r(115, 44, 2, 1, (60, 80, 110))
    cv.r(*R_FRAME, (25, 20, 18))
    return save_tex('tex_frank', cv)


def tex_earl():
    cv = Cv(128, 128)
    sk = H('#d9a47e')
    paint_head(cv, dict(skin=sk, hair=H('#8c8c88'), iris=H('#4a5a4a'), hairline=4, side=12, back=24, mouth='flat',
                        brow=H('#6a6a68'), wrinkles=True, bags=True))
    for y in range(20, 32):                                           # grey stubble
        for x in range(64 - 15, 64 + 15):
            if (x + y) % 2 == 0 and not (25 <= y <= 27 and abs(x - 64) < 4):
                cv.p(x, y, shade(sk, .74))
    cov, covd = H('#5a6a7a'), H('#46525e')                            # coveralls
    cv.r(*R_TORSO, cov)
    cv.dith(*R_TORSO, covd, 2)
    cv.r(63, 56, 2, 40, covd)                                         # zip
    cv.r(68, 64, 12, 6, (236, 232, 220)); cv.r(69, 66, 10, 1, H('#b02a2a')); cv.r(70, 68, 6, 1, H('#b02a2a'))  # name patch
    cv.r(0, 88, 128, 3, H('#2a2a2e'))                                 # belt
    for x in (44, 46, 48, 50):
        cv.r(x, 91, 1, 3, H('#d8b040'))                               # ring of keys
    cv.r(52, 75, 8, 9, covd)                                          # chest pocket
    cv.r(*R_TTOP, cov)
    cv.r(*R_TBOT, cov)
    paint_common(cv, dict(sleeve=cov, cuff=covd, skin=sk, pants=cov, shoe=H('#3a2a1e'), sole=H('#1e1612')))
    for x in range(66, 104, 10):                                      # knee patches / wear
        cv.r(x, 104, 6, 4, covd)
    cv.r(*SW(0), H('#24324a'))                                        # cap
    cv.r(*SW(1), H('#8a6a3e'))                                        # mop handle
    cv.r(*SW(2), (210, 206, 190)); cv.dith(*SW(2), (170, 166, 150), 0)  # mop strings
    return save_tex('tex_earl', cv)


# ----------------------------------------------------------------- playable developers (character select)
def tex_chang():
    """Chang: the debugger. Neat side part, glasses, oxford shirt under a navy sweater vest."""
    cv = Cv(128, 128)
    sk = H('#eab894')
    paint_head(cv, dict(skin=sk, hair=H('#161416'), iris=H('#2a1c14'), hairline=6, side=11, back=22,
                        mouth='flat', brow=H('#161416')))
    sh, vest, vestd = H('#a8c4e0'), H('#26365a'), H('#1c2844')
    cv.r(*R_TORSO, vest)
    for x in range(0, 128, 3):
        cv.r(x, 56, 1, 36, vestd)                                 # knit
    for row in range(56, 76):                                     # V-neck shows the shirt + tie-less collar
        w = max(1, 10 - (row - 56) // 2)
        cv.r(64 - w, row, 2 * w, 1, sh)
    cv.r(57, 56, 4, 3, (240, 244, 248)); cv.r(67, 56, 4, 3, (240, 244, 248))   # collar points
    cv.r(68, 62, 4, 6, sh); cv.r(69, 62, 1, 5, (40, 40, 60)); cv.r(71, 62, 1, 5, (200, 40, 40))  # pens in a pocket
    gr = H('#5a5c62')
    cv.r(0, 90, 128, 6, gr)
    cv.r(*R_TTOP, vest)
    cv.r(*R_TBOT, gr)
    paint_common(cv, dict(sleeve=sh, cuff=(236, 240, 246), skin=sk, pants=gr, shoe=H('#1e1a18')))
    for x in range(0, 40, 5):
        cv.r(x, 98, 1, 16, shade(sh, .88))                        # sleeve folds
    cv.r(*R_LENS, (20, 20, 24)); cv.r(113, 41, 6, 6, H('#cfe0ee'))
    cv.r(114, 43, 4, 1, (30, 20, 20)); cv.r(114, 44, 4, 1, (245, 245, 240)); cv.r(115, 44, 2, 1, (40, 30, 24))
    cv.r(*R_FRAME, (20, 20, 24))
    return save_tex('tex_chang', cv)


def tex_vlad():
    """Vlad: the hacker. Buzz cut, stubble, charcoal bomber over a black tee, cargo pants, boots."""
    cv = Cv(128, 128)
    sk = H('#e6bc9c')
    paint_head(cv, dict(skin=sk, hair=H('#6a5642'), iris=H('#5a7a8a'), hairline=2, side=6, back=12,
                        mouth='flat', brow=H('#4a3a2c'), thickbrow=1, bags=True))
    for y in range(20, 32):                                       # heavy stubble
        for x in range(64 - 17, 64 + 17):
            if (x * 7 + y * 3) % 3 == 0 and not (25 <= y <= 26 and abs(x - 64) < 4):
                cv.p(x, y, shade(sk, .7))
    cv.r(70, 12, 1, 6, shade(sk, .72))                            # old scar through the brow
    bj, bjd = H('#34363a'), H('#26282c')
    cv.r(*R_TORSO, bj)
    cv.dith(*R_TORSO, bjd, 2)
    for row in range(56, 92):                                     # open zip: black tee
        cv.r(56, row, 16, 1, (24, 24, 26))
    cv.r(55, 56, 1, 36, H('#8a8c90')); cv.r(72, 56, 1, 36, H('#8a8c90'))   # zip teeth
    cv.r(0, 56, 128, 3, H('#b85a20'))                             # orange bomber lining at the collar
    cv.r(0, 89, 128, 3, bjd)                                      # ribbed waistband
    og = H('#4a5038')
    cv.r(0, 92, 128, 4, og)
    cv.r(*R_TTOP, (24, 24, 26))
    cv.r(*R_TBOT, og)
    paint_common(cv, dict(sleeve=bj, cuff=bjd, skin=sk, pants=og, shoe=H('#1a1816'), sole=H('#0e0c0c')))
    cv.r(30, 100, 8, 5, H('#b85a20'))                             # sleeve pocket
    for x in (68, 96):
        cv.r(x, 104, 7, 6, shade(og, .8))                         # cargo pockets
    return save_tex('tex_vlad', cv)


def tex_brad():
    """Brad: the charmer. Swept blond hair, big smile, salmon polo, khakis, loafers."""
    cv = Cv(128, 128)
    sk = H('#f0c6a4')
    paint_head(cv, dict(skin=sk, hair=H('#d4b45a'), iris=H('#3a70b0'), hairline=4, side=9, back=20,
                        mouth='smile', lips=H('#c07868'), brow=H('#a88a40')))
    cv.r(61, 26, 6, 1, (250, 250, 246))                           # the teeth
    po, pod = H('#e88a78'), H('#c86e5e')
    cv.r(*R_TORSO, po)
    cv.dith(*R_TORSO, pod, 3)
    cv.r(56, 56, 16, 3, (250, 250, 246)); cv.r(58, 59, 4, 2, po)  # popped white collar
    cv.r(63, 59, 2, 10, pod)
    for by in (61, 65):
        cv.p(64, by, (250, 250, 246))
    cv.r(74, 63, 5, 4, H('#2a6a3a'))                              # little embroidered logo (a duck)
    kh = H('#d2bc90')
    cv.r(0, 89, 128, 2, H('#4a2c18')); cv.r(63, 89, 3, 2, (220, 200, 120))   # belt
    cv.r(0, 91, 128, 5, kh)
    cv.r(*R_TTOP, po)
    cv.r(*R_TBOT, kh)
    paint_common(cv, dict(sleeve=po, cuff=(250, 250, 246), skin=sk, pants=kh, shoe=H('#6a3a1e'), sole=H('#3a2010')))
    cv.r(0, 110, 40, 7, sk)                                       # short sleeves: forearms show
    cv.r(34, 111, 5, 3, (230, 220, 180))                          # big watch
    return save_tex('tex_brad', cv)


def tex_dameon():
    """Dameon: unlockable. Sunglasses indoors, long messy hair, goatee, black flame tee, red high-tops."""
    cv = Cv(128, 128)
    sk = H('#b98660')
    paint_head(cv, dict(skin=sk, hair=H('#1a1412'), iris=H('#1a1412'), hairline=6, side=16, back=34,
                        mouth='smile', brow=H('#1a1412'), thickbrow=1))
    gc = H('#1a1412')
    for y in range(28, 33):                                       # chin goatee
        for x in range(64 - 4, 64 + 4):
            cv.p(x, y, gc)
    for x in range(64 - 5, 64 + 5):                               # thin moustache, clear of the lips
        cv.p(x, 23, gc)
    tee = (22, 20, 22)
    cv.r(*R_TORSO, tee)
    for k in range(14):                                           # pixel flame print on the chest
        h = 4 + (k * 5) % 9
        cv.r(57 + k, 84 - h, 1, h, H('#e85a18') if k % 3 else H('#f0c020'))
    cv.r(57, 84, 14, 2, H('#c02818'))
    jn = H('#2a2c34')
    cv.r(0, 92, 128, 4, jn)
    cv.r(*R_TTOP, tee)
    cv.r(*R_TBOT, jn)
    paint_common(cv, dict(sleeve=tee, skin=sk, pants=jn, shoe=H('#c02020'), sole=(236, 232, 226), stripe=(236, 232, 226)))
    cv.r(0, 106, 40, 11, sk)                                      # short sleeves
    cv.r(*R_LENS, (8, 8, 10)); cv.r(113, 42, 2, 1, (120, 120, 140))   # black lenses, one glint
    cv.r(*R_FRAME, (8, 8, 10))
    return save_tex('tex_dameon', cv)


# ----------------------------------------------------------------- character builder (pack conventions)
def build_character(label, tex, cfg):
    s = cfg['scale']
    C = S(s)
    hs = cfg['head']
    parts = {}

    def add(ob):
        parts[ob.name.split(".")[0]] = ob
        return ob
    Hm = C @ T((0, 0, 1.62)) @ S(hs) @ T((0, 0, -1.62))
    add(prism(label + '_Head', HEAD, [(1.49, .052, .055, 0, .005), (1.55, .068, .075, 0, -.012), (1.60, .093, .100, 0, -.004),
              (1.68, .100, .110, 0, 0), (1.77, .084, .094, 0, .004)], tex, R_HEAD, R_HAIRTOP, R_SKINCAP, M=Hm))
    if cfg.get('hair'):
        add(prism(label + '_Hair', HEAD, cfg['hair'], tex, R_HAIR, R_HAIRTOP, None, M=Hm))
    add(prism(label + '_Torso', TORSO, cfg['torso'], tex, R_TORSO, R_TTOP, R_TBOT, M=C))
    ax, aw, ang = cfg['arm']
    for side, sg in (('R', -1), ('L', 1)):          # character's right arm is at -X
        Am = C @ T((sg * ax, 0, 1.455)) @ R(ry=-sg * ang)
        Aw = Matrix.Diagonal((aw, aw, 1, 1))
        add(prism(f'{label}_Arm_{side}', LIMB, [(0, .055, .06), (-.05, .062, .066), (-.30, .05, .054), (-.555, .042, .046)],
                  tex, R_ARM, R_ARMCAP, R_ARMCAP, M=Am @ Aw))
        add(prism(f'{label}_Hand_{side}', LIMB, [(-.545, .034, .044), (-.63, .040, .05, 0, -.005), (-.72, .024, .034, 0, -.01)],
                  tex, R_HAND, R_HANDCAP, R_HANDCAP, M=Am))
        lx, lrings, lw = cfg['leg']
        Lm = C @ T((sg * lx, 0, 0)) @ Matrix.Diagonal((lw, lw, 1, 1))
        add(prism(f'{label}_Leg_{side}', LIMB, lrings, tex, R_LEG, R_LEGCAP, R_LEGCAP, M=Lm))
        add(prism(f'{label}_Shoe_{side}', BOX4, cfg['shoe'], tex, R_SHOE, R_SHOECAP, R_SHOECAP, M=C @ T((sg * lx, 0, 0))))
    if cfg.get('glasses'):
        G = Hm
        big = 1.25
        for sg in (-1, 1):
            add(box6(f'{label}_GlassLens_{sg:+d}', (.05 * big, .008, .036 * big), tex, {'front': R_LENS, 'all': R_FRAME},
                     M=G @ T((sg * .04, -.117, 1.668))))
            add(box6(f'{label}_GlassTemple_{sg:+d}', (.006, .125, .007), tex, {'all': R_FRAME},
                     M=G @ T((sg * .0985, -.055, 1.678))))
        add(box6(f'{label}_GlassBridge', (.028, .006, .007), tex, {'all': R_FRAME}, M=G @ T((0, -.118, 1.678))))
    if cfg.get('bun'):
        add(box6(label + '_HairBun', (.075, .07, .07), tex, {'all': SW(0)}, M=Hm @ T((0, .1, 1.745)) @ R(rx=20)))
    if cfg.get('cap'):    # work cap + brim
        add(box6(label + '_HairCap', (.205, .225, .06), tex, {'all': SW(0)}, M=Hm @ T((0, .005, 1.79))))
        add(box6(label + '_HairBrim', (.17, .1, .014), tex, {'all': SW(0)}, M=Hm @ T((0, -.13, 1.772)) @ R(rx=-8)))
    if cfg.get('mop'):    # held in the right hand (character's right = -X)
        bx = -1 * (ax + .72 * math.sin(math.radians(ang))) - .01
        add(box6(label + '_MopHandle', (.026, .026, 1.35), tex, {'all': SW(1)}, M=C @ T((bx, -.07, .86)) @ R(rx=8)))
        add(box6(label + '_MopHead', (.26, .12, .08), tex, {'all': SW(2)}, M=C @ T((bx, -.17, .06))))
    if cfg.get('hood'):   # bunched hood behind the neck, green lining on top
        add(box6(label + '_Hood', (.22, .1, .1), tex, {'all': SW(0), 'top': SW(1)}, M=C @ T((0, .085, 1.46)) @ R(rx=-15)))
    return parts


CAST = {
    "dev": ("Dev", tex_dev, dict(scale=.985, head=1.0,
        hair=[(1.66, .106, .118, 0, .004, -.45), (1.74, .104, .116, 0, .004), (1.785, .076, .086, 0, .008)],
        torso=[(0.88, .18, .12), (1.05, .175, .118), (1.30, .215, .13), (1.44, .24, .125), (1.50, .088, .078)],
        arm=(.27, 1.12, 8),
        leg=(.097, [(0.93, .09, .095), (0.50, .074, .08, 0, .005), (0.15, .068, .072), (0.10, .05, .054)], 1.08),
        shoe=[(0.0, .062, .132, 0, -.05), (0.06, .062, .127, 0, -.048), (0.11, .052, .068, 0, -.005)], hood=True)),
    "priya": ("Priya", tex_priya, dict(scale=.93, head=.96,
        hair=[(1.60, .112, .124, 0, .008, -.55), (1.73, .113, .125, 0, .008), (1.79, .086, .096, 0, .01)],
        torso=[(0.88, .16, .11), (1.05, .138, .097), (1.30, .178, .12, 0, -.005), (1.44, .2, .105), (1.50, .074, .064)],
        arm=(.222, .88, 7),
        leg=(.082, [(0.93, .08, .086), (0.50, .06, .066, 0, .005), (0.10, .042, .046)], 1.0),
        shoe=[(0.0, .045, .105, 0, -.045), (0.04, .045, .1, 0, -.042), (0.075, .04, .05, 0, -.004)], bun=True)),
    "earl": ("Earl", tex_earl, dict(scale=.97, head=1.0, hair=None,
        torso=[(0.88, .18, .12), (1.05, .18, .125), (1.30, .205, .128), (1.44, .228, .12), (1.50, .086, .076)],
        arm=(.262, 1.05, 8),
        leg=(.098, [(0.93, .09, .095), (0.50, .072, .078, 0, .005), (0.10, .055, .06)], 1.06),
        shoe=[(0.0, .062, .132, 0, -.05), (0.07, .062, .126, 0, -.048), (0.12, .054, .07, 0, -.005)], cap=True, mop=True)),    "frank": ("Frank", tex_frank, dict(scale=.975, head=1.02, hair=None,
        torso=[(0.88, .18, .12), (1.05, .205, .16, 0, -.028), (1.30, .215, .14), (1.44, .232, .12), (1.50, .088, .078)],
        arm=(.27, 1.0, 8),
        leg=(.1, [(0.93, .088, .093), (0.50, .068, .072, 0, .005), (0.10, .05, .054)], 1.04),
        shoe=[(0.0, .058, .128, 0, -.05), (0.05, .058, .122, 0, -.048), (0.10, .05, .062, 0, -.005)], glasses=True)),
    # --- playable developers ---
    "chang": ("Chang", tex_chang, dict(scale=.965, head=.98,
        hair=[(1.66, .105, .117, 0, .004, -.35), (1.745, .104, .116, 0, .004), (1.79, .074, .084, 0, .006)],
        torso=[(0.88, .165, .112), (1.05, .158, .108), (1.30, .19, .122), (1.44, .215, .115), (1.50, .08, .07)],
        arm=(.245, .95, 7),
        leg=(.09, [(0.93, .084, .09), (0.50, .066, .072, 0, .005), (0.10, .048, .052)], 1.0),
        shoe=[(0.0, .056, .124, 0, -.05), (0.05, .056, .118, 0, -.048), (0.09, .048, .06, 0, -.005)], glasses=True)),
    "vlad": ("Vlad", tex_vlad, dict(scale=.995, head=1.0, hair=None,
        torso=[(0.88, .19, .125), (1.05, .19, .128), (1.30, .235, .14), (1.44, .26, .13), (1.50, .094, .084)],
        arm=(.285, 1.15, 9),
        leg=(.1, [(0.93, .094, .1), (0.50, .078, .084, 0, .005), (0.14, .07, .074), (0.10, .056, .06)], 1.1),
        shoe=[(0.0, .066, .135, 0, -.05), (0.09, .066, .13, 0, -.048), (0.16, .058, .074, 0, -.005)])),
    "brad": ("Brad", tex_brad, dict(scale=1.02, head=1.0,
        hair=[(1.67, .106, .118, 0, .004, -.3), (1.75, .108, .12, 0, -.004), (1.80, .08, .092, 0, -.012)],
        torso=[(0.88, .18, .12), (1.05, .175, .118), (1.30, .225, .132), (1.44, .255, .125), (1.50, .09, .08)],
        arm=(.28, 1.08, 8),
        leg=(.098, [(0.93, .09, .096), (0.50, .072, .078, 0, .005), (0.10, .052, .056)], 1.04),
        shoe=[(0.0, .06, .13, 0, -.05), (0.05, .06, .125, 0, -.048), (0.09, .05, .064, 0, -.005)])),
    "dameon": ("Dameon", tex_dameon, dict(scale=1.0, head=1.0,
        hair=[(1.59, .114, .128, 0, .014, -.94), (1.72, .116, .13, 0, .01, -.3), (1.78, .1, .112, 0, .008), (1.81, .07, .08, 0, .006)],
        torso=[(0.88, .175, .118), (1.05, .17, .116), (1.30, .21, .128), (1.44, .235, .122), (1.50, .086, .076)],
        arm=(.265, 1.02, 8),
        leg=(.096, [(0.93, .088, .094), (0.50, .07, .076, 0, .005), (0.15, .066, .07), (0.10, .05, .054)], 1.06),
        shoe=[(0.0, .064, .134, 0, -.05), (0.08, .064, .128, 0, -.048), (0.15, .056, .072, 0, -.005)], glasses=True)),
}


def build(key):
    label, tex_fn, cfg = CAST[key]
    K.reset()
    TEXTURES.clear()
    tex = tex_fn()
    parts = build_character(label, tex, cfg)
    PACK.rig_and_export(key, label, parts)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for key in CAST:
        if not argv or key in argv:
            build(key)
    K.print_report()
