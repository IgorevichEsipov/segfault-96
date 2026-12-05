"""
PS1-style 90s office characters + scene generator.
Run:  ~/blender/blender-4.2.3-linux-x64/blender -b --factory-startup --python make_ps1_office.py
Everything (textures, meshes, materials, renders, exports, .blend) is rebuilt from scratch.
"""
import bpy, bmesh, math, os, json, addon_utils
import numpy as np
from mathutils import Vector, Matrix, Euler

ROOT = os.path.dirname(os.path.abspath(__file__)) if '__file__' in dir() else '/workspace/ps1-office'
ROOT = '/workspace/ps1-office'
TEX = os.path.join(ROOT, 'textures'); EXP = os.path.join(ROOT, 'export'); REN = os.path.join(ROOT, 'renders')
for d in (TEX, EXP, REN, os.path.join(EXP, 'fbx'), os.path.join(EXP, 'obj')):
    os.makedirs(d, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable('cycles', default_set=True)
try:
    bpy.context.preferences.system.use_mipmaps = False   # viewport: no mipmaps
except Exception:
    pass

# ----------------------------------------------------------------- helpers: colors / canvas
def H(h):
    h = h.lstrip('#'); return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

def shade(c, f):
    return tuple(max(0, min(255, int(v*f))) for v in c)

class Cv:
    def __init__(s, w, h, c=(0, 0, 0)):
        s.w, s.h = w, h
        s.a = np.zeros((h, w, 4), np.uint8); s.a[..., 3] = 255; s.a[..., :3] = c
    def r(s, x, y, w, h, c):
        x0, y0 = max(0, int(x)), max(0, int(y)); x1, y1 = min(s.w, int(x+w)), min(s.h, int(y+h))
        if x1 > x0 and y1 > y0: s.a[y0:y1, x0:x1, :3] = c
    def p(s, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < s.w and 0 <= y < s.h: s.a[y, x, :3] = c
    def dith(s, x, y, w, h, c, mode=0):
        for j in range(int(y), int(y+h)):
            for i in range(int(x), int(x+w)):
                if mode == 0 and (i+j) % 2 == 0: s.p(i, j, c)
                if mode == 1 and i % 2 == 0 and j % 2 == 0: s.p(i, j, c)
                if mode == 2 and (i+2*j) % 4 == 0: s.p(i, j, c)
    def noise(s, x, y, w, h, c, prob, seed=1):
        rng = np.random.RandomState(seed)
        for j in range(int(y), int(y+h)):
            for i in range(int(x), int(x+w)):
                if rng.rand() < prob: s.p(i, j, c)

FONT = {
'A':["010","101","111","101","101"],'B':["110","101","110","101","110"],'C':["011","100","100","100","011"],
'D':["110","101","101","101","110"],'E':["111","100","110","100","111"],'F':["111","100","110","100","100"],
'G':["011","100","101","101","011"],'H':["101","101","111","101","101"],'I':["111","010","010","010","111"],
'J':["001","001","001","101","010"],'K':["101","101","110","101","101"],'L':["100","100","100","100","111"],
'M':["101","111","111","101","101"],'N':["110","101","101","101","101"],'O':["010","101","101","101","010"],
'P':["110","101","110","100","100"],'Q':["010","101","101","110","011"],'R':["110","101","110","101","101"],
'S':["011","100","010","001","110"],'T':["111","010","010","010","010"],'U':["101","101","101","101","111"],
'V':["101","101","101","101","010"],'W':["101","101","111","111","101"],'X':["101","101","010","101","101"],
'Y':["101","101","010","010","010"],'Z':["111","001","010","100","111"],'0':["111","101","101","101","111"],
'1':["010","110","010","010","111"],'2':["110","001","010","100","111"],'3':["110","001","010","001","110"],
'4':["101","101","111","001","001"],'5':["111","100","110","001","110"],'6':["011","100","111","101","111"],'7':["111","001","010","010","010"],'8':["111","101","111","101","111"],'#':["101","111","101","111","101"],'9':["111","101","111","001","110"],
'/':["001","001","010","100","100"],' ':["000","000","000","000","000"],'-':["000","000","111","000","000"],
'.':["000","000","000","000","010"],':':["000","010","000","010","000"],'!':["010","010","010","000","010"],
}
def text(arr, x, y, s, c, sc=1):
    for k, ch in enumerate(s.upper()):
        g = FONT.get(ch, FONT[' '])
        for j, row in enumerate(g):
            for i, b in enumerate(row):
                if b == '1':
                    xx, yy = x + (k*4 + i)*sc, y + j*sc
                    arr[yy:yy+sc, xx:xx+sc, :3] = c

TEXTURES = {}   # name -> (image, w, h)
def save_tex(name, cv):
    path = os.path.join(TEX, name + '.png')
    tmp = bpy.data.images.new('tmp_' + name, cv.w, cv.h, alpha=True)
    px = np.flipud(cv.a).astype(np.float32) / 255.0
    tmp.pixels.foreach_set(px.ravel())
    tmp.filepath_raw = path; tmp.file_format = 'PNG'; tmp.save()
    bpy.data.images.remove(tmp)
    img = bpy.data.images.load(path); img.name = name
    TEXTURES[name] = (img, cv.w, cv.h)
    return name

# ----------------------------------------------------------------- materials (PS1-ish)
MATS = {}
def mat_for(tex, emission=0.0, repeat=False):
    key = tex + ('_emit' if emission else '')
    if key in MATS: return MATS[key][0]
    img = TEXTURES[tex][0]
    m = bpy.data.materials.new('PS1_' + key); m.use_nodes = True
    nt = m.node_tree; N = nt.nodes; L = nt.links
    bsdf = N['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = 1.0
    bsdf.inputs['Specular IOR Level'].default_value = 0.0
    t = N.new('ShaderNodeTexImage'); t.image = img
    t.interpolation = 'Closest'                  # nearest-neighbour texels, no filtering
    t.extension = 'REPEAT' if repeat else 'EXTEND'
    t.location = (-700, 300)
    vc = N.new('ShaderNodeVertexColor'); vc.layer_name = 'Col'; vc.location = (-700, 0)
    mix = N.new('ShaderNodeMix'); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'; mix.location = (-350, 200)
    mix.inputs[0].default_value = 1.0
    L.new(t.outputs['Color'], mix.inputs[6]); L.new(vc.outputs['Color'], mix.inputs[7])
    L.new(mix.outputs[2], bsdf.inputs['Base Color'])
    if emission:
        L.new(t.outputs['Color'], bsdf.inputs['Emission Color'])
        bsdf.inputs['Emission Strength'].default_value = emission
    m.blend_method = 'OPAQUE'
    MATS[key] = (m, t, mix, bsdf)
    return m

def export_mode(on):
    """Exporters only see an Image node wired straight into Base Color."""
    for m, t, mix, bsdf in MATS.values():
        L = m.node_tree.links
        L.new(t.outputs['Color'] if on else mix.outputs[2], bsdf.inputs['Base Color'])

# ----------------------------------------------------------------- mesh builders
def uvpx(tex, rect, u, v):
    _, W, Hh = TEXTURES[tex]; rx, ry, rw, rh = rect
    x = rx + u*rw; y = ry + (1-v)*rh
    return (x / W, 1 - y / Hh)

def finish(bm, name, tex, coll, vc_height=1.75, emission=0.0, repeat=False, vc_min=0.78):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    me.polygons.foreach_set('use_smooth', [False]*len(me.polygons))   # flat / faceted
    col = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    for li, loop in enumerate(me.loops):
        z = me.vertices[loop.vertex_index].co.z
        b = vc_min + (1-vc_min)*max(0.0, min(1.0, z / vc_height))   # baked "gouraud" ground darkening
        col.data[li].color = (b, b, b, 1.0)
    ob = bpy.data.objects.new(name, me); coll.objects.link(ob)
    ob.data.materials.append(mat_for(tex, emission, repeat))
    return ob

def prism(name, prof, rings, tex, side, top=None, bot=None, M=Matrix(), coll=None, **kw):
    """Ring-lofted prism. prof: CCW (from above) unit profile; rings: (z,sx,sy[,dx,dy,tilt]).
    Side UVs wrap around 'side' rect by perimeter, caps planar-mapped."""
    n = len(prof); cum = [0.0]
    for i in range(n):
        a, b = Vector(prof[i]), Vector(prof[(i+1) % n]); cum.append(cum[-1] + (b-a).length)
    U = [c/cum[-1] for c in cum]
    zs = [r[0] for r in rings]; z0, z1 = min(zs), max(zs)
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new('UVMap')
    vs, loc = [], []
    for r in rings:
        z, sx, sy = r[0], r[1], r[2]
        dx = r[3] if len(r) > 3 else 0; dy = r[4] if len(r) > 4 else 0; tilt = r[5] if len(r) > 5 else 0
        ring, lring = [], []
        for px, py in prof:
            x, y = dx + px*sx, dy + py*sy
            ring.append(bm.verts.new(M @ Vector((x, y, z + tilt*y)))); lring.append((x, y))
        vs.append(ring); loc.append(lring)
    V = [(z - z0) / (z1 - z0) for z in zs]
    for j in range(len(rings)-1):
        for i in range(n):
            i2 = (i+1) % n
            f = bm.faces.new([vs[j][i], vs[j][i2], vs[j+1][i2], vs[j+1][i]])
            for lp, (u, v) in zip(f.loops, [(U[i], V[j]), (U[i+1], V[j]), (U[i+1], V[j+1]), (U[i], V[j+1])]):
                lp[uvl].uv = uvpx(tex, side, u, v)
    def cap(ringi, rect, flip):
        pts = loc[ringi]; xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
        mnx, mxx, mny, mxy = min(xs), max(xs), min(ys), max(ys)
        order = list(range(n))[::-1] if flip else list(range(n))
        f = bm.faces.new([vs[ringi][i] for i in order])
        for lp, i in zip(f.loops, order):
            u = (pts[i][0]-mnx)/max(1e-6, mxx-mnx); v = (pts[i][1]-mny)/max(1e-6, mxy-mny)
            lp[uvl].uv = uvpx(tex, rect, u, v)
    if top: cap(len(rings)-1, top, False)
    if bot: cap(0, bot, True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(bm, name, tex, coll, **kw)

def box6(name, size, tex, faces, M=Matrix(), coll=None, back_scale=1.0, **kw):
    """Box centred on origin (local) with a texture rect per face. faces: dict front/back/left/right/top/bottom/all."""
    sx, sy, sz = size[0]/2, size[1]/2, size[2]/2
    def P(x, y, z):
        if y > 0: x, z = x*back_scale, z*back_scale
        return M @ Vector((x*sx, y*sy, z*sz))
    F = {
        'front':  [(-1,-1,-1),(1,-1,-1),(1,-1,1),(-1,-1,1)],
        'back':   [(1,1,-1),(-1,1,-1),(-1,1,1),(1,1,1)],
        'right':  [(1,-1,-1),(1,1,-1),(1,1,1),(1,-1,1)],
        'left':   [(-1,1,-1),(-1,-1,-1),(-1,-1,1),(-1,1,1)],
        'top':    [(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)],
        'bottom': [(-1,1,-1),(1,1,-1),(1,-1,-1),(-1,-1,-1)],
    }
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new('UVMap'); cache = {}
    def gv(c):
        if c not in cache: cache[c] = bm.verts.new(P(*c))
        return cache[c]
    for fn, cs in F.items():
        rect = faces.get(fn, faces.get('all'))
        f = bm.faces.new([gv(c) for c in cs])
        for lp, uv in zip(f.loops, [(0,0),(1,0),(1,1),(0,1)]):
            lp[uvl].uv = uvpx(tex, rect, *uv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(bm, name, tex, coll, **kw)

def quad(name, corners, tex, rep, coll, **kw):
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new('UVMap')
    f = bm.faces.new([bm.verts.new(Vector(c)) for c in corners])
    for lp, uv in zip(f.loops, [(0,0),(rep[0],0),(rep[0],rep[1]),(0,rep[1])]):
        lp[uvl].uv = uv
    return finish(bm, name, tex, coll, repeat=True, **kw)

T = Matrix.Translation
def R(rx=0, ry=0, rz=0): return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'XYZ').to_matrix().to_4x4()
def S(s): return Matrix.Scale(s, 4)

# unit profiles (CCW seen from above, starting at back-centre so the UV seam sits at the back)
HEAD = [(0,1),(-.6,1),(-1,.5),(-1,-.5),(-.6,-1),(.6,-1),(1,-.5),(1,.5),(.6,1)]
TORSO = [(0,1),(-.75,1),(-1,.6),(-1,-.6),(-.75,-1),(.75,-1),(1,-.6),(1,.6),(.75,1)]
LIMB = [(0,1),(-1,1),(-1,-1),(1,-1),(1,1)]
BOX4 = [(-1,1),(-1,-1),(1,-1),(1,1)]
def ngon(k, start=0.0):
    return [(math.cos(start + 2*math.pi*i/k), math.sin(start + 2*math.pi*i/k)) for i in range(k)]

# texture atlas layout (128x128 per character)
R_HEAD=(0,0,128,40); R_HAIRTOP=(0,40,16,16); R_SKINCAP=(16,40,16,16); R_TTOP=(32,40,16,16); R_TBOT=(48,40,16,16)
R_HAIR=(64,40,48,16); R_LENS=(112,40,8,8); R_FRAME=(120,40,8,8); R_PAD=(112,48,16,8)
R_TORSO=(0,56,128,40); R_ARM=(0,96,40,24); R_HAND=(40,96,24,12); R_HANDCAP=(40,108,8,8); R_ARMCAP=(48,108,8,8)
R_LEGCAP=(56,108,8,8); R_LEG=(64,96,40,24); R_SHOE=(104,96,24,12); R_SHOECAP=(104,108,8,8); R_SKIRT=(0,120,64,8)
def SW(k): return (64+8*k, 120, 8, 8)   # 8x8 solid swatches

def hrow(z): return (1.77 - z) / 0.28 * 40            # head rect row for local height z
def trow(z): return 56 + (1.50 - z) / 0.62 * 40       # torso rect row

# ----------------------------------------------------------------- texture painting
def paint_head(cv, P):
    sk, skd, hr, hrd = P['skin'], shade(P['skin'], .82), P['hair'], shade(P['hair'], .7)
    cv.r(0, 0, 128, 40, sk)
    cv.r(0, 32, 128, 8, shade(sk, .9))                         # neck shadow
    cx = 64
    for x in range(128):
        d = abs(x + .5 - cx)
        if d <= 22: hb = P['hairline'] + (1 if (P.get('jag') and x % 3 == 0) else 0)
        elif d <= 41: hb = P['side'] if not (22 < d < 26) else P['side'] + 4
        else: hb = P['back']
        cv.r(x, 0, 1, hb, hr)
        if x % 3 == 0: cv.r(x, 0, 1, max(0, hb-2), hrd)
        cv.p(x, hb-1, hrd)
    if P.get('temples'):
        for ex in (32, 96): cv.r(ex-8, 8, 16, 6, P['temples'])
    for ex in (32, 96):                                        # ears
        cv.r(ex-2, 13, 4, 7, sk); cv.r(ex-2, 13, 1, 7, skd); cv.r(ex+1, 13, 1, 7, skd); cv.p(ex, 15, skd); cv.p(ex, 16, skd)
        if P.get('earring'): cv.r(ex-1, 20, 2, 2, H('#f2c94c'))
    for sgn in (-1, 1):
        def X(o): return cx - 1 + sgn*o if sgn > 0 else cx - sgn*0 - o - 1 + 1
        e0 = cx + 4 if sgn > 0 else cx - 9
        if P.get('shadow'): cv.r(e0, 13, 5, 1, P['shadow'])
        cv.r(e0, 14, 5, 1, P.get('lash', (30, 20, 20)))
        cv.r(e0, 15, 5, 1, (240, 240, 235)); cv.r(e0+1 if sgn < 0 else e0+2, 15, 2, 1, P['iris'])
        cv.r(e0 - (1 if sgn < 0 else 0), 11, 6, 1 + P.get('thickbrow', 0), P.get('brow', hrd))
        if P.get('blush'): cv.r(e0 + (0 if sgn < 0 else 1), 21, 4, 1, P['blush'])
    cv.r(cx-1, 17, 1, 3, skd); cv.p(cx-2, 20, skd); cv.p(cx+1, 20, skd); cv.r(cx-1, 20, 2, 1, shade(sk, .9))
    m = P.get('mouth', 'flat')
    lips = P.get('lips', shade(sk, .65))
    if m == 'flat': cv.r(cx-3, 26, 6, 1, lips)
    if m == 'smile': cv.r(cx-3, 26, 6, 1, lips); cv.p(cx-4, 25, lips); cv.p(cx+3, 25, lips)
    if m == 'frown': cv.r(cx-3, 26, 6, 1, lips); cv.p(cx-4, 27, lips); cv.p(cx+3, 27, lips)
    if m == 'smirk': cv.r(cx-2, 26, 5, 1, lips); cv.p(cx+3, 25, lips)
    if m == 'lipstick': cv.r(cx-3, 26, 6, 1, lips); cv.r(cx-2, 27, 4, 1, shade(lips, 1.15)); cv.r(cx-2, 25, 4, 1, shade(lips, .85))
    if P.get('mustache'): cv.r(cx-4, 23, 8, 2, hrd)
    if P.get('stubble'):
        for y in range(22, 32):
            for x in range(cx-14, cx+14):
                if (x + y) % 2 == 0 and not (25 <= y <= 27 and abs(x-cx) < 4): cv.p(x, y, shade(sk, .78))
    cv.r(cx-8, 31, 16, 1, skd)                                 # chin line
    # caps + hair shell
    cv.r(*R_HAIRTOP, hr); cv.dith(*R_HAIRTOP, hrd, 1); cv.r(*R_SKINCAP, shade(sk, .85))
    x0, y0, w, h = R_HAIR
    cv.r(x0, y0, w, h, hr)
    rng = np.random.RandomState(int(sum(hr)))
    cv.dith(x0, y0+3, w, 3, shade(hr, 1.35), 0)                # glossy highlight band
    for x in range(x0, x0+w):                                  # irregular strands, swept at an angle
        if rng.rand() < .45:
            L = rng.randint(4, h); y1 = rng.randint(0, h - L + 1)
            for k in range(L): cv.p(x + k // 4, y0 + y1 + k, hrd)
        if rng.rand() < .2:
            L = rng.randint(3, 8); y1 = rng.randint(6, h - L + 1)
            for k in range(L): cv.p(x + k // 4, y0 + y1 + k, shade(hr, 1.2))
    for x in range(x0, x0+w, 2):                               # ragged fringe/ends
        cv.r(x, y0 + h - 1 - rng.randint(0, 3), 1, 3, shade(hr, .85))
    if P.get('temples'):
        for xx in (x0+9, x0+33):
            for k in range(0, 6, 2): cv.r(xx+k, y0+9, 1, 5, P['temples'])

def paint_common(cv, P):
    # arms, hands, legs, shoes, caps
    sl, slx = P['sleeve'], shade(P['sleeve'], .8)
    cv.r(*R_ARM, sl); cv.dith(*R_ARM, slx, 2); cv.r(0, 108, 40, 1, slx)
    if P.get('cuff'): cv.r(0, 117, 40, 3, P['cuff'])
    if P.get('cufflink'): cv.p(20, 118, P['cufflink'])
    cv.r(*R_ARMCAP, P.get('cuff', sl))
    sk = P['skin']; cv.r(*R_HAND, sk); cv.r(*R_HANDCAP, shade(sk, .85))
    for x in range(40, 64, 3): cv.r(x, 104, 1, 4, shade(sk, .78))
    if P.get('nails'):
        for x in range(41, 64, 3): cv.r(x, 106, 2, 2, P['nails'])
    if P.get('watch'): cv.r(40, 96, 24, 2, P['watch'])
    pt, ptd = P['pants'], shade(P['pants'], .78)
    cv.r(*R_LEG, pt); cv.dith(*R_LEG, shade(pt, .9), 2); cv.r(84, 96, 1, 24, ptd); cv.r(64, 119, 40, 1, ptd)
    cv.r(*R_LEGCAP, pt)
    so = P['shoe']; cv.r(*R_SHOE, so); cv.r(104, 97, 24, 1, shade(so, 1.6)); cv.r(104, 106, 24, 2, P.get('sole', shade(so, .5)))
    if P.get('stripe'): cv.r(104, 101, 24, 2, P['stripe'])
    cv.r(*R_SHOECAP, P.get('sole', shade(so, .5)))
    cv.r(*R_PAD, sl); cv.dith(*R_PAD, slx, 2)

def pinstripes(cv, rect, c, step=4):
    x0, y0, w, h = rect
    for x in range(x0, x0+w, step): cv.r(x, y0, 1, h, c)

def tex_worker():
    cv = Cv(128, 128)
    paint_head(cv, dict(skin=H('#e2ad86'), hair=H('#4a3020'), iris=H('#3a5a9a'), hairline=6, side=12, back=24, mouth='smile'))
    jk, jkd = H('#2e3a5c'), H('#232c47')
    cv.r(*R_TORSO, jk); cv.dith(*R_TORSO, jkd, 2)
    cv.r(0, 56, 128, 2, (235, 235, 230)); cv.r(*R_TTOP, (235, 235, 230))
    for row in range(58, 76):                                   # shirt V + tie
        w = int(10 * (76 - row) / 18) + 1
        cv.r(64-w, row, 2*w, 1, (236, 236, 228)); cv.p(64-w-1, row, H('#1a2036')); cv.p(64+w, row, H('#1a2036'))
    cv.r(62, 58, 4, 3, H('#b02a2a'))
    for row in range(61, 77):
        cv.r(63, row, 2, 1, H('#c03030'))
        if row % 3 == 0: cv.p(63 + (row // 3) % 2, row, H('#e8c24a'))
    cv.r(64, 76, 1, 16, H('#1a2036'))
    for by in (79, 85): cv.p(65, by, H('#c9b27a'))
    cv.r(70, 67, 5, 1, H('#1a2036')); cv.r(71, 66, 2, 1, (240, 240, 240))       # breast pocket + square
    cv.r(52, 86, 6, 1, H('#1a2036')); cv.r(70, 86, 6, 1, H('#1a2036'))
    cv.r(0, 92, 128, 1, H('#1a2036')); cv.r(0, 93, 128, 3, H('#3b3f4a'))       # jacket hem / trousers
    cv.r(0, 80, 1, 12, H('#1a2036')); cv.r(127, 80, 1, 12, H('#1a2036'))       # back vent
    cv.r(*R_TBOT, H('#3b3f4a'))
    paint_common(cv, dict(sleeve=jk, cuff=(236, 236, 228), skin=H('#e2ad86'), pants=H('#3b3f4a'), shoe=H('#2a1a12')))
    cv.r(*SW(0), H('#6b3e1e')); cv.dith(*SW(0), H('#5a3216'), 1); cv.r(*SW(1), H('#c9b27a')); cv.r(*SW(2), H('#3a2414'))
    return save_tex('tex_office_worker', cv)

def tex_secretary():
    cv = Cv(128, 128)
    paint_head(cv, dict(skin=H('#f0c39e'), hair=H('#8a3b1c'), iris=H('#2f6b3a'), hairline=5, side=40, back=40,
                        mouth='lipstick', lips=H('#c8203c'), shadow=H('#5a8ad6'), blush=H('#e89a8e'), earring=True,
                        lash=(20, 10, 10), brow=H('#5a2a14')))
    bl, bld = H('#f2a7c0'), H('#d987a2')
    cv.r(*R_TORSO, bl); cv.dith(*R_TORSO, bld, 2)
    cv.r(0, 56, 128, 3, (250, 248, 240)); cv.r(*R_TTOP, (250, 248, 240))
    for k in range(6):                                          # big pointed collar
        cv.r(64-12+k, 59+k, 10-k, 1, (250, 248, 240)); cv.r(64+2, 59+k, 10-k, 1, (250, 248, 240))
    cv.r(61, 59, 6, 3, H('#c2406e')); cv.r(62, 62, 1, 4, H('#c2406e')); cv.r(65, 62, 1, 4, H('#c2406e'))   # bow
    for by in range(67, 86, 4): cv.p(64, by, (255, 255, 250))
    cv.r(56, 66, 1, 18, bld); cv.r(72, 66, 1, 18, bld)          # darts
    cv.r(0, 86, 128, 2, (20, 20, 24)); cv.r(62, 86, 4, 2, H('#e8c24a'))   # belt
    sk = H('#283a6b'); cv.r(0, 88, 128, 8, sk); cv.r(*R_TBOT, shade(sk, .6))
    paint_common(cv, dict(sleeve=bl, cuff=(250, 248, 240), skin=H('#f0c39e'), pants=H('#c9967a'), shoe=H('#15121a'),
                          nails=H('#d0203a')))
    cv.r(64, 96, 40, 24, H('#d1a080')); cv.dith(64, 96, 40, 24, H('#c29072'), 1)   # sheer stockings
    x0, y0, w, h = R_SKIRT
    cv.r(x0, y0, w, h, sk); cv.dith(x0, y0, w, h, shade(sk, .85), 2); cv.r(x0, y0+h-1, w, 1, shade(sk, .6))
    cv.r(x0, y0+3, 1, 5, (15, 15, 25)); cv.r(x0+w-1, y0+3, 1, 5, (15, 15, 25))
    cv.r(*SW(0), H('#15121a'))
    return save_tex('tex_secretary', cv)

def tex_boss():
    cv = Cv(128, 128)
    paint_head(cv, dict(skin=H('#d8957a'), hair=H('#1c1a1e'), iris=H('#3a2a1a'), hairline=4, side=11, back=22,
                        mouth='frown', mustache=True, thickbrow=1, temples=H('#6e6e78'), blush=H('#d07560'), brow=H('#2a2428')))
    jk = H('#3b3b44')
    cv.r(*R_TORSO, jk); pinstripes(cv, R_TORSO, H('#6e6e7c'))
    cv.r(0, 56, 128, 2, (245, 245, 245)); cv.r(*R_TTOP, (245, 245, 245))
    for row in range(58, 73):                                   # shallow double-breasted V, blue shirt
        w = int(9 * (73 - row) / 15) + 1
        cv.r(64-w, row, 2*w, 1, H('#b9cde6')); cv.p(64-w-1, row, H('#22222a')); cv.p(64+w, row, H('#22222a'))
    cv.r(61, 58, 6, 3, H('#d9a520'))
    for row in range(61, 74):
        cv.r(62, row, 4, 1, H('#e0b030'))
        if row % 3 == 1: cv.p(63, row, H('#b0202a')); cv.p(64, row+1, H('#b0202a'))
    cv.r(52, 74, 26, 1, H('#22222a'))
    for bx in (58, 70):
        for by in (77, 84): cv.r(bx, by, 2, 2, H('#e8c24a'))
    cv.r(71, 66, 3, 2, H('#d02030'))                              # pocket square
    cv.r(0, 92, 128, 1, H('#22222a')); cv.r(0, 93, 128, 3, jk)
    cv.r(*R_TBOT, jk)
    paint_common(cv, dict(sleeve=jk, cuff=(245, 245, 245), cufflink=H('#e8c24a'), skin=H('#d8957a'), pants=jk,
                          shoe=H('#3a1414'), watch=H('#e8c24a')))
    pinstripes(cv, R_ARM, H('#6e6e7c')); pinstripes(cv, R_LEG, H('#6e6e7c')); pinstripes(cv, R_PAD, H('#6e6e7c'))
    cv.r(0, 117, 40, 3, (245, 245, 245)); cv.p(20, 118, H('#e8c24a'))
    return save_tex('tex_boss', cv)

def tex_itguy():
    cv = Cv(128, 128)
    paint_head(cv, dict(skin=H('#c48a5c'), hair=H('#7a5a30'), iris=H('#3a2a1a'), hairline=6, side=13, back=24,
                        mouth='smirk', stubble=True, jag=True))
    base = H('#4b1f7a'); cv.r(*R_TORSO, base)
    def memphis(rect, seed):
        x0, y0, w, h = rect; rng = np.random.RandomState(seed)
        for yy in range(y0+3, y0+h, 8):                          # yellow zigzags
            for x in range(x0, x0+w):
                cv.p(x, yy + (1 if (x // 2) % 2 else 0), H('#f4d03f'))
        for _ in range(w*h // 40):                              # pink triangles + teal dots
            x, y = x0 + rng.randint(w), y0 + rng.randint(h)
            if rng.rand() < .5:
                cv.p(x, y, H('#ff4fa0')); cv.p(x-1, y+1, H('#ff4fa0')); cv.p(x, y+1, H('#ff4fa0')); cv.p(x+1, y+1, H('#ff4fa0'))
            else:
                cv.r(x, y, 2, 2, H('#28d0c8'))
    memphis(R_TORSO, 3)
    cv.r(0, 56, 128, 3, H('#6a3a9a')); cv.r(*R_TTOP, (240, 240, 240))
    cv.r(60, 56, 8, 5, (240, 240, 240)); cv.r(61, 61, 6, 1, (240, 240, 240))   # white tee in open collar
    for by in range(63, 90, 5): cv.p(64, by, (230, 230, 230))
    cv.r(68, 66, 6, 7, (215, 225, 230)); cv.p(69, 65, H('#d02020')); cv.p(71, 65, H('#2040d0')); cv.p(72, 64, (20, 20, 20))  # pocket protector + pens
    for k in range(13):                                         # lanyard + badge
        cv.p(58 + k//3, 60 + k, H('#2050c0')); cv.p(66 - k//3, 60 + k, H('#2050c0'))
    cv.r(60, 73, 5, 6, (245, 245, 245)); cv.r(61, 74, 2, 2, H('#c48a5c')); cv.r(61, 77, 3, 1, (60, 60, 60))
    cv.r(0, 90, 128, 2, H('#5a3a1e')); cv.r(63, 90, 2, 2, H('#c0c0c0'))
    cv.r(44, 88, 4, 4, (25, 25, 25)); cv.p(45, 89, H('#70d070'))  # pager
    kh = H('#c8b48a'); cv.r(0, 92, 128, 4, kh); cv.r(*R_TBOT, kh)
    paint_common(cv, dict(sleeve=base, skin=H('#c48a5c'), pants=kh, shoe=(236, 236, 236), sole=(150, 150, 160),
                          stripe=H('#2a6ad0')))
    memphis((0, 96, 40, 12), 7); cv.r(0, 107, 40, 1, H('#2c0f4a'))
    cv.r(0, 108, 40, 12, H('#c48a5c')); cv.r(0, 117, 40, 2, (20, 20, 20)); cv.r(18, 117, 3, 2, H('#8aa08a'))  # forearm + digital watch
    cv.r(*R_ARMCAP, base); memphis(R_PAD, 9)
    cv.r(*R_LENS, (25, 20, 18)); cv.r(113, 41, 6, 6, H('#b8d4e8'))
    cv.r(114, 43, 4, 1, (30, 20, 20)); cv.r(114, 44, 4, 1, (245, 245, 240)); cv.r(115, 44, 2, 1, (40, 30, 20)); cv.p(114, 41, (255, 255, 255))
    cv.r(*R_FRAME, (25, 20, 18))
    cv.r(*SW(0), H('#7a5a30'))
    return save_tex('tex_it_guy', cv)

# ----------------------------------------------------------------- character builder
def build_character(key, label, tex, cfg):
    coll = bpy.data.collections.new(label); CHAR_ROOT.children.link(coll)
    root = bpy.data.objects.new(label + '_ROOT', None); root.empty_display_type = 'PLAIN_AXES'; coll.objects.link(root)
    s = cfg['scale']; C = S(s); hs = cfg['head']
    parts = []
    def add(ob): ob.parent = root; parts.append(ob); return ob
    # head (pivot scaling around neck)
    Hm = C @ T((0, 0, 1.62)) @ S(hs) @ T((0, 0, -1.62))
    add(prism(label+'_Head', HEAD, [(1.49,.052,.055,0,.005),(1.55,.068,.075,0,-.012),(1.60,.093,.100,0,-.004),
              (1.68,.100,.110,0,0),(1.77,.084,.094,0,.004)], tex, R_HEAD, R_HAIRTOP, R_SKINCAP, M=Hm, coll=coll))
    add(prism(label+'_Hair', HEAD, cfg['hair'], tex, R_HAIR, R_HAIRTOP, None, M=Hm, coll=coll))
    add(prism(label+'_Torso', TORSO, cfg['torso'], tex, R_TORSO, R_TTOP, R_TBOT, M=C, coll=coll))
    ax, aw, ang = cfg['arm']
    for side, sg in (('R', -1), ('L', 1)):          # character's right arm is at -X
        Am = C @ T((sg*ax, 0, 1.455)) @ R(ry=-sg*ang) @ S(1) 
        Aw = Matrix.Diagonal((aw, aw, 1, 1))
        if cfg.get('short_sleeve'):
            pass
        add(prism(f'{label}_Arm_{side}', LIMB, [(0,.055,.06),(-.05,.062,.066),(-.30,.05,.054),(-.555,.042,.046)],
                  tex, R_ARM, R_ARMCAP, R_ARMCAP, M=Am @ Aw, coll=coll))
        add(prism(f'{label}_Hand_{side}', LIMB, [(-.545,.034,.044),(-.63,.040,.05,0,-.005),(-.72,.024,.034,0,-.01)],
                  tex, R_HAND, R_HANDCAP, R_HANDCAP, M=Am, coll=coll))
        lx, lrings, lw = cfg['leg']
        Lm = C @ T((sg*lx, 0, 0)) @ Matrix.Diagonal((lw, lw, 1, 1))
        add(prism(f'{label}_Leg_{side}', LIMB, lrings, tex, R_LEG, R_LEGCAP, R_LEGCAP, M=Lm, coll=coll))
        add(prism(f'{label}_Shoe_{side}', BOX4, cfg['shoe'], tex, R_SHOE, R_SHOECAP, R_SHOECAP, M=C @ T((sg*lx, 0, 0)), coll=coll))
        if cfg.get('heel'):
            add(box6(f'{label}_Heel_{side}', (.026, .026, .05), tex, {'all': SW(0)}, M=C @ T((sg*lx, .03, .025)), coll=coll))
        if cfg.get('pad'):
            px, pz, psz, prot = cfg['pad']
            add(box6(f'{label}_ShoulderPad_{side}', psz, tex, {'all': R_PAD}, M=C @ T((sg*px, 0, pz)) @ R(ry=-sg*prot), coll=coll))
    if cfg.get('skirt'):
        add(prism(label+'_Skirt', TORSO, cfg['skirt'], tex, R_SKIRT, R_TBOT, R_TBOT, M=C, coll=coll))
    if cfg.get('glasses'):
        G = Hm
        for sg in (-1, 1):
            add(box6(f'{label}_GlassLens_{sg:+d}', (.05, .008, .036), tex, {'front': R_LENS, 'all': R_FRAME}, M=G @ T((sg*.038, -.117, 1.668)), coll=coll))
            add(box6(f'{label}_GlassEnd_{sg:+d}', (.034, .006, .007), tex, {'all': R_FRAME}, M=G @ T((sg*.079, -.117, 1.678)), coll=coll))
            add(box6(f'{label}_GlassTemple_{sg:+d}', (.006, .125, .007), tex, {'all': R_FRAME}, M=G @ T((sg*.0985, -.055, 1.678)), coll=coll))
        add(box6(f'{label}_GlassBridge', (.028, .006, .007), tex, {'all': R_FRAME}, M=G @ T((0, -.118, 1.678)), coll=coll))
    if cfg.get('cowlick'):
        add(box6(label+'_Cowlick', (.045, .07, .05), tex, {'all': SW(0)}, M=Hm @ T((.012, .05, 1.81)) @ R(rx=35, rz=15), coll=coll))
    if cfg.get('briefcase'):
        bx = -1 * (ax + .72*math.sin(math.radians(ang))) - .012
        add(box6(label+'_Briefcase', (.09, .42, .30), tex, {'all': SW(0), 'top': SW(2)}, M=C @ T((bx, 0, .57)), coll=coll))
        add(box6(label+'_BriefcaseHandle', (.02, .13, .04), tex, {'all': SW(2)}, M=C @ T((bx, 0, .735)), coll=coll))
        add(box6(label+'_BriefcaseLatch', (.094, .03, .03), tex, {'all': SW(1)}, M=C @ T((bx, -.12, .68)), coll=coll))
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in parts)
    return dict(key=key, label=label, root=root, coll=coll, parts=parts, tris=tris, objects=len(parts))

CHAR_ROOT = bpy.data.collections.new('PS1_Characters'); bpy.context.scene.collection.children.link(CHAR_ROOT)

def worker_cfg():
    return dict(scale=.975, head=1.0,
        hair=[(1.655,.107,.119,0,.004,-.466),(1.745,.105,.117,0,.004),(1.795,.078,.088,0,.008)],
        torso=[(0.88,.175,.115),(1.05,.165,.110),(1.30,.205,.125),(1.44,.235,.120),(1.50,.085,.075)],
        arm=(.262, 1.0, 7), leg=(.095, [(0.93,.085,.09),(0.50,.062,.068,0,.005),(0.10,.048,.052)], 1.0),
        shoe=[(0.0,.056,.125,0,-.05),(0.05,.056,.12,0,-.048),(0.10,.048,.06,0,-.005)], briefcase=True)
def secretary_cfg():
    return dict(scale=.94, head=.95,
        hair=[(1.5816,.13,.135,0,.01,-.907),(1.73,.136,.142,0,.01),(1.79,.12,.13,0,.012),(1.845,.08,.095,0,.012)],
        torso=[(0.88,.165,.11),(1.05,.135,.095),(1.30,.18,.12,0,-.005),(1.44,.205,.105),(1.50,.075,.065)],
        arm=(.226, .85, 7), leg=(.08, [(0.58,.058,.062),(0.33,.052,.06,0,.006),(0.09,.036,.040)], 1.0),
        shoe=[(0.0368,.040,.095,0,-.045,.263),(0.075,.040,.08,0,-.04,.2),(0.105,.037,.045,0,-.004)], heel=True,
        skirt=[(0.98,.16,.11),(0.85,.19,.125),(0.52,.175,.12)][::-1],
        pad=(.195, 1.448, (.11, .17, .045), 10))
def boss_cfg():
    return dict(scale=.99, head=1.05,
        hair=[(1.67,.104,.116,0,.006,-.42),(1.75,.102,.114,0,.008),(1.79,.07,.085,0,.014)],
        torso=[(0.88,.19,.13),(1.05,.205,.15,0,-.02),(1.30,.235,.14),(1.44,.27,.13),(1.50,.095,.08)],
        arm=(.30, 1.15, 7), leg=(.105, [(0.93,.09,.095),(0.50,.068,.072,0,.005),(0.10,.052,.056)], 1.08),
        shoe=[(0.0,.06,.13,0,-.05),(0.05,.06,.125,0,-.048),(0.10,.052,.064,0,-.005)],
        pad=(.24, 1.462, (.16, .22, .06), 10))
def it_cfg():
    return dict(scale=.97, head=1.0,
        hair=[(1.66,.108,.12,0,.004,-.44),(1.75,.108,.12,0,.004),(1.81,.085,.095,-.01,0)],
        torso=[(0.88,.17,.115),(1.05,.17,.115),(1.30,.20,.12),(1.44,.22,.115),(1.50,.082,.072)],
        arm=(.25, .95, 7), leg=(.095, [(0.93,.088,.093),(0.50,.07,.075,0,.005),(0.11,.058,.062)], 1.0),
        shoe=[(0.0,.062,.13,0,-.05),(0.06,.062,.125,0,-.048),(0.11,.052,.068,0,-.005)],
        glasses=True, cowlick=True)

CHARS = [
    build_character('01_office_worker', 'OfficeWorker', tex_worker(), worker_cfg()),
    build_character('02_secretary', 'Secretary', tex_secretary(), secretary_cfg()),
    build_character('03_boss', 'Boss', tex_boss(), boss_cfg()),
    build_character('04_it_guy', 'ITGuy', tex_itguy(), it_cfg()),
]
for c in CHARS:
    zs = [(o.matrix_world @ v.co).z for o in c['parts'] for v in o.data.vertices]
    c['height'] = round(max(zs), 3)
    print('CHAR', c['label'], 'tris', c['tris'], 'objects', c['objects'], 'height', c['height'])

# ----------------------------------------------------------------- render setup
scn = bpy.context.scene
scn.render.engine = 'CYCLES'; scn.cycles.device = 'CPU'
scn.cycles.samples = 160; scn.cycles.use_denoising = False   # denoiser smears texels
scn.cycles.filter_width = 0.01                      # no anti-aliasing -> PS1 jaggies
scn.cycles.max_bounces = 4
scn.render.resolution_x, scn.render.resolution_y, scn.render.resolution_percentage = 320, 240, 100
scn.view_settings.view_transform = 'Standard'; scn.view_settings.look = 'None'
scn.render.image_settings.file_format = 'PNG'; scn.render.image_settings.color_mode = 'RGB'

world = bpy.data.worlds.new('PS1_World'); scn.world = world; world.use_nodes = True
wn = world.node_tree.nodes; wl = world.node_tree.links
bg_amb = wn['Background']; bg_amb.inputs['Strength'].default_value = 0.55; bg_amb.inputs['Color'].default_value = (0.55, 0.6, 0.75, 1)
bg_cam = wn.new('ShaderNodeBackground'); bg_cam.inputs['Color'].default_value = (0.05, 0.12, 0.2, 1)
lp = wn.new('ShaderNodeLightPath'); mixw = wn.new('ShaderNodeMixShader')
wl.new(lp.outputs['Is Camera Ray'], mixw.inputs[0]); wl.new(bg_amb.outputs[0], mixw.inputs[1]); wl.new(bg_cam.outputs[0], mixw.inputs[2])
wl.new(mixw.outputs[0], wn['World Output'].inputs['Surface'])

STUDIO = bpy.data.collections.new('Studio'); scn.collection.children.link(STUDIO)
cv = Cv(16, 16, H('#55607a')); cv.dith(0, 0, 16, 16, H('#4d5770'), 1); save_tex('tex_studio_floor', cv)
quad('StudioFloor', [(-6,-6,0),(6,-6,0),(6,6,0),(-6,6,0)], 'tex_studio_floor', (24, 24), STUDIO, vc_min=1.0)
sun = bpy.data.lights.new('KeySun', 'SUN'); sun.energy = 3.2; sun.angle = math.radians(3); sun.color = (1, .96, .9)
sun_ob = bpy.data.objects.new('KeySun', sun); STUDIO.objects.link(sun_ob); sun_ob.rotation_euler = Euler((math.radians(50), 0, math.radians(-35)))
fill = bpy.data.lights.new('RimSun', 'SUN'); fill.energy = 1.2; fill.color = (.7, .8, 1)
fill_ob = bpy.data.objects.new('RimSun', fill); STUDIO.objects.link(fill_ob); fill_ob.rotation_euler = Euler((math.radians(60), 0, math.radians(150)))

cam_data = bpy.data.cameras.new('Cam'); cam_data.lens = 35; cam_data.sensor_width = 36; cam_data.sensor_fit = 'HORIZONTAL'
cam = bpy.data.objects.new('Camera', cam_data); scn.collection.objects.link(cam); scn.camera = cam
def look(pos, target):
    cam.location = Vector(pos); d = Vector(target) - Vector(pos)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()

# ----------------------------------------------------------------- post: PS1 15-bit colour + ordered dither + nearest upscale
BAYER = (np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]]) / 16.0 - 0.5)
def load_px(path):
    im = bpy.data.images.load(path); w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4); bpy.data.images.remove(im)
    return np.flipud(a)      # top-down
def ps1_post(a):
    h, w = a.shape[:2]
    d = np.tile(BAYER, (h//4+1, w//4+1))[:h, :w][..., None]
    c = np.clip(a[..., :3]*255 + d*8, 0, 255)
    q = np.floor(c / 8); out = a.copy(); out[..., :3] = (q*8 + q//4) / 255.0; out[..., 3] = 1
    return out
def save_px(a, path):
    h, w = a.shape[:2]
    im = bpy.data.images.new('post', w, h, alpha=True)
    im.pixels.foreach_set(np.flipud(a).astype(np.float32).ravel())
    im.filepath_raw = path; im.file_format = 'PNG'; im.save(); bpy.data.images.remove(im)
def up(a, k): return a.repeat(k, 0).repeat(k, 1)

RAW = os.path.join(ROOT, 'renders', 'raw'); os.makedirs(RAW, exist_ok=True)
POST = {}
def render(name):
    raw = os.path.join(RAW, name + '_320x240.png')
    scn.render.filepath = raw; bpy.ops.render.render(write_still=True)
    small = ps1_post(load_px(raw)); POST[name] = small
    save_px(up(small, 3), os.path.join(REN, name + '.png'))
    print('RENDERED', name)

# ----------------------------------------------------------------- solo renders
VIEWS = [('front', 0), ('side', 90), ('3q', 45)]
for c in CHARS:
    for o in CHARS:
        o['coll'].hide_render = (o is not c)
    for vname, ang in VIEWS:
        a = math.radians(ang); d = 2.75
        look((d*math.sin(a), -d*math.cos(a), 1.05), (0, 0, 0.88))
        render(f"{c['key']}_{vname}")
    cam_data.lens = 85
    hz = max((o.matrix_world @ v.co).z for o in c['parts'] for v in o.data.vertices) - .13
    look((.55, -1.25, hz + .05), (0, 0, hz)); render(f"{c['key']}_face_closeup")
    cam_data.lens = 35

# ----------------------------------------------------------------- exports per character
def select_only(objs):
    for o in bpy.context.view_layer.objects: o.select_set(False)
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
for o in CHARS: o['coll'].hide_render = False
export_mode(True)
for c in CHARS:
    objs = [c['root']] + c['parts']; select_only(objs)
    bpy.ops.export_scene.fbx(filepath=os.path.join(EXP, 'fbx', c['key'] + '.fbx'), use_selection=True, object_types={'EMPTY', 'MESH'},
                             path_mode='COPY', embed_textures=True, use_triangles=True, colors_type='SRGB', mesh_smooth_type='FACE')
    bpy.ops.wm.obj_export(filepath=os.path.join(EXP, 'obj', c['key'] + '.obj'), export_selected_objects=True,
                          export_triangulated_mesh=True, path_mode='COPY', export_materials=True, export_colors=True,
                          export_smooth_groups=False)
# lineup (all-in-one)
for i, c in enumerate(CHARS): c['root'].location = (-1.35 + .9*i, 0, 0)
bpy.context.view_layer.update()
allobjs = [x for c in CHARS for x in [c['root']] + c['parts']]; select_only(allobjs)
bpy.ops.export_scene.fbx(filepath=os.path.join(EXP, 'fbx', 'ps1_office_characters_all.fbx'), use_selection=True, object_types={'EMPTY', 'MESH'},
                         path_mode='COPY', embed_textures=True, use_triangles=True, colors_type='SRGB', mesh_smooth_type='FACE')
bpy.ops.wm.obj_export(filepath=os.path.join(EXP, 'obj', 'ps1_office_characters_all.obj'), export_selected_objects=True,
                      export_triangulated_mesh=True, path_mode='COPY', export_materials=True, export_colors=True, export_smooth_groups=False)
export_mode(False)
cam_data.lens = 28
look((0.4, -4.6, 1.2), (0, 0, 0.9)); render('lineup')
cam_data.lens = 35

# ----------------------------------------------------------------- office scene
OFF = bpy.data.collections.new('Office_90s'); scn.collection.children.link(OFF)
def t_carpet():
    cv = Cv(64, 64, H('#4a5468')); cv.noise(0, 0, 64, 64, H('#3c4558'), .25, 2); cv.noise(0, 0, 64, 64, H('#5d6880'), .12, 3)
    for k in range(0, 64, 16):
        for i in range(64): cv.p((i + k) % 64, i, H('#6a4a6a')); cv.p((k - i) % 64, i, H('#3a6a6a'))
    return save_tex('tex_carpet', cv)
def t_wall():
    cv = Cv(32, 32, H('#d8cfae')); cv.dith(0, 0, 32, 32, H('#cfc6a4'), 1)
    for x in range(0, 32, 8): cv.r(x, 0, 1, 32, H('#c4b996'))
    return save_tex('tex_wallpaper', cv)
def t_ceiling():
    cv = Cv(64, 64, H('#e6e3da')); cv.noise(0, 0, 64, 64, H('#b8b4aa'), .18, 5)
    for k in (0, 32): cv.r(k, 0, 1, 64, H('#a8a8a8')); cv.r(0, k, 64, 1, H('#a8a8a8'))
    return save_tex('tex_drop_ceiling', cv)
def t_light():
    cv = Cv(16, 16, (255, 255, 245)); cv.r(0, 0, 16, 1, (180, 180, 180)); cv.r(0, 15, 16, 1, (180, 180, 180))
    for x in range(0, 16, 4): cv.r(x, 0, 1, 16, (225, 225, 220))
    return save_tex('tex_fluoro_panel', cv)
def t_wood():
    cv = Cv(32, 32, H('#8a5a32'))
    for y in range(0, 32, 3): cv.r(0, y, 32, 1, H('#7a4c28'))
    cv.noise(0, 0, 32, 32, H('#9a6a3e'), .1, 4)
    return save_tex('tex_wood', cv)
def t_drawers():
    cv = Cv(32, 32, H('#8a5a32')); cv.dith(0, 0, 32, 32, H('#7a4c28'), 2)
    for y in (0, 10, 21, 31): cv.r(0, y, 32, 1, H('#4a2c14'))
    for y in (5, 15, 26): cv.r(13, y, 6, 1, H('#d4b060'))
    return save_tex('tex_desk_drawers', cv)
def t_beige():
    cv = Cv(16, 16, H('#d9d0b6')); cv.dith(0, 0, 16, 16, H('#cdc3a6'), 1); return save_tex('tex_beige_plastic', cv)
def t_crt():
    cv = Cv(32, 32, H('#d9d0b6'))
    cv.r(3, 3, 26, 22, (40, 40, 40)); cv.r(4, 4, 24, 20, H('#008080'))
    cv.r(9, 7, 15, 11, (192, 192, 192)); cv.r(9, 7, 15, 2, H('#000080')); cv.r(22, 7, 2, 2, (192, 192, 192))
    cv.r(11, 11, 9, 1, (60, 60, 60)); cv.r(11, 13, 7, 1, (60, 60, 60)); cv.r(11, 15, 10, 1, (60, 60, 60))
    cv.r(5, 6, 2, 2, (255, 255, 0)); cv.r(5, 10, 2, 2, (255, 255, 255)); cv.r(5, 14, 2, 2, (200, 200, 255))
    cv.r(4, 22, 24, 2, (192, 192, 192)); cv.r(5, 22, 4, 2, (0, 128, 0))
    cv.p(26, 28, (40, 220, 40)); cv.r(4, 28, 8, 1, H('#a49a80'))
    return save_tex('tex_crt_front', cv)
def t_keys():
    cv = Cv(32, 16, H('#d9d0b6'))
    for y in range(2, 14, 3):
        for x in range(1 + (y % 2), 31, 2): cv.p(x, y, H('#9a927a')); cv.p(x, y+1, H('#b0a88e'))
    cv.r(8, 14, 14, 1, H('#9a927a'))
    return save_tex('tex_keyboard', cv)
def t_tower():
    cv = Cv(16, 32, H('#d9d0b6')); cv.r(2, 3, 12, 3, (60, 60, 60)); cv.r(2, 8, 12, 3, (60, 60, 60))
    cv.r(3, 14, 10, 1, (40, 40, 40)); cv.p(3, 18, (40, 220, 40)); cv.p(5, 18, (230, 120, 0)); cv.r(9, 17, 4, 3, (150, 140, 120))
    for y in range(23, 30, 2): cv.r(3, y, 10, 1, H('#b0a88e'))
    return save_tex('tex_pc_tower', cv)
def t_cabinet():
    cv = Cv(32, 64, H('#9a9c94')); cv.dith(0, 0, 32, 64, H('#8e9088'), 1)
    for k in range(4):
        y = k*16; cv.r(0, y, 32, 1, H('#5a5c56')); cv.r(10, y+7, 12, 2, H('#c8c8c0')); cv.r(13, y+3, 6, 3, (240, 240, 230))
    return save_tex('tex_filing_cabinet', cv)
def t_metal():
    cv = Cv(16, 16, H('#9a9c94')); cv.dith(0, 0, 16, 16, H('#8e9088'), 1); return save_tex('tex_grey_metal', cv)
def t_fabric():
    cv = Cv(16, 16, H('#2e3f66')); cv.dith(0, 0, 16, 16, H('#24335a'), 0); return save_tex('tex_chair_fabric', cv)
def t_dark():
    cv = Cv(8, 8, (35, 35, 38)); return save_tex('tex_black_plastic', cv)
def t_jug():
    cv = Cv(16, 32, H('#7ab8e8')); cv.r(3, 0, 2, 32, H('#cfe8fa')); cv.r(0, 10, 16, 1, H('#5a98d0')); cv.r(0, 0, 16, 10, H('#a8d4f2'))
    return save_tex('tex_water_jug', cv)
def t_cooler():
    cv = Cv(16, 32, (225, 225, 220)); cv.r(3, 6, 10, 6, (60, 60, 60)); cv.r(5, 8, 2, 3, H('#3060e0')); cv.r(9, 8, 2, 3, H('#e03030'))
    cv.r(2, 28, 12, 2, (180, 180, 180)); return save_tex('tex_water_cooler', cv)
def t_pot():
    cv = Cv(16, 16, H('#b5562e')); cv.r(0, 0, 16, 3, H('#c9683a')); cv.dith(0, 3, 16, 13, H('#a04a26'), 1)
    return save_tex('tex_pot', cv)
def t_soil():
    cv = Cv(8, 8, H('#4a3020')); cv.dith(0, 0, 8, 8, H('#3a2416'), 0); return save_tex('tex_soil', cv)
def t_leaf():
    cv = Cv(16, 16, H('#2e7a32')); cv.r(7, 0, 2, 16, H('#5aa850')); cv.dith(0, 0, 16, 16, H('#256a2a'), 2)
    return save_tex('tex_leaf', cv)
def t_poster():
    cv = Cv(32, 48, (20, 20, 20)); cv.r(2, 2, 28, 32, H('#f0a050'))
    for y in range(2, 34): cv.r(2, y, 28, 1, (int(60 + 5*y), int(40 + 3*y), int(140 - 2*y)))
    cv.r(10, 18, 12, 6, H('#f8d040'))
    for x in range(2, 30):
        hgt = 10 + abs((x % 12) - 6)
        cv.r(x, 34 - hgt, 1, hgt, H('#2a2a4a'))
    text(cv.a, 1, 38, 'TEAMWORK', (240, 240, 230)); cv.r(4, 45, 24, 1, (120, 120, 120))
    return save_tex('tex_poster', cv)
def t_clock():
    cv = Cv(16, 16, (245, 245, 240)); cv.r(0, 0, 16, 1, (30, 30, 30)); cv.r(0, 15, 16, 1, (30, 30, 30))
    cv.r(0, 0, 1, 16, (30, 30, 30)); cv.r(15, 0, 1, 16, (30, 30, 30))
    for (x, y) in ((8, 2), (13, 8), (8, 13), (2, 8)): cv.p(x, y, (30, 30, 30))
    cv.r(8, 4, 1, 4, (20, 20, 20)); cv.r(8, 8, 3, 1, (20, 20, 20)); cv.p(6, 10, (200, 30, 30))
    return save_tex('tex_clock', cv)
def t_blinds():
    cv = Cv(32, 32, H('#e8e4d8'))
    for y in range(0, 32, 3): cv.r(0, y, 32, 1, H('#a8c8e8'))
    cv.r(0, 0, 32, 1, (150, 150, 150)); cv.r(0, 31, 32, 1, (150, 150, 150)); cv.r(15, 0, 1, 32, (180, 180, 180))
    return save_tex('tex_window_blinds', cv)
def t_board():
    cv = Cv(64, 32, (245, 245, 245)); cv.r(0, 0, 64, 2, (160, 160, 165)); cv.r(0, 30, 64, 2, (160, 160, 165))
    cv.r(0, 0, 2, 32, (160, 160, 165)); cv.r(62, 0, 2, 32, (160, 160, 165))
    text(cv.a, 5, 4, 'Q3 SYNERGY!', H('#2040c0'))
    pts = [(6, 26), (16, 22), (26, 24), (36, 16), (46, 18), (56, 9)]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for t in range(12):
            cv.p(x0 + (x1 - x0)*t/12, y0 + (y1 - y0)*t/12, H('#d02020'))
    cv.r(5, 12, 1, 16, (40, 40, 40)); cv.r(5, 27, 54, 1, (40, 40, 40))
    return save_tex('tex_whiteboard', cv)
def t_paper():
    cv = Cv(16, 16, (245, 245, 238))
    for y in range(3, 14, 2): cv.r(2, y, 11, 1, (170, 170, 190))
    return save_tex('tex_paper', cv)
def t_mug():
    cv = Cv(16, 16, (240, 240, 235)); cv.r(0, 5, 16, 4, H('#c02030')); text(cv.a, 2, 10, '#1', (40, 40, 40))
    return save_tex('tex_mug', cv)
def t_base():
    cv = Cv(8, 8, H('#5a3a20')); return save_tex('tex_baseboard', cv)

for f in (t_carpet, t_wall, t_ceiling, t_light, t_wood, t_drawers, t_beige, t_crt, t_keys, t_tower, t_cabinet, t_metal,
          t_fabric, t_dark, t_jug, t_cooler, t_pot, t_soil, t_leaf, t_poster, t_clock, t_blinds, t_board, t_paper, t_mug, t_base):
    f()
FULL = lambda n: (0, 0, TEXTURES[n][1], TEXTURES[n][2])
VCH = 2.7
def ob_box(name, size, center, tex, faces=None, rot=(0, 0, 0), **kw):
    faces = faces or {'all': FULL(tex)}
    return box6(name, size, tex, faces, M=T(center) @ R(*rot), coll=OFF, vc_height=VCH, **kw)

W, D0, D1, CH = 3.5, -5.0, 3.0, 2.7
quad('Office_Floor', [(-W, D0, 0), (W, D0, 0), (W, D1, 0), (-W, D1, 0)], 'tex_carpet', (7, 6), OFF, vc_height=VCH, vc_min=.85)
quad('Office_WallBack', [(-W, D1, 0), (W, D1, 0), (W, D1, CH), (-W, D1, CH)], 'tex_wallpaper', (7, 2), OFF, vc_height=VCH, vc_min=.8)
quad('Office_WallLeft', [(-W, D0, 0), (-W, D1, 0), (-W, D1, CH), (-W, D0, CH)], 'tex_wallpaper', (8, 2), OFF, vc_height=VCH, vc_min=.8)
quad('Office_WallRight', [(W, D1, 0), (W, D0, 0), (W, D0, CH), (W, D1, CH)], 'tex_wallpaper', (8, 2), OFF, vc_height=VCH, vc_min=.8)
quad('Office_DropCeiling', [(-W, D1, CH), (W, D1, CH), (W, D0, CH), (-W, D0, CH)], 'tex_drop_ceiling', (5.8, 6.7), OFF, vc_height=VCH, vc_min=1.0)
ob_box('Baseboard_Back', (2*W, .03, .1), (0, D1 - .015, .05), 'tex_baseboard')
ob_box('Baseboard_Left', (.03, D1 - D0, .1), (-W + .015, (D0 + D1)/2, .05), 'tex_baseboard')
ob_box('Baseboard_Right', (.03, D1 - D0, .1), (W - .015, (D0 + D1)/2, .05), 'tex_baseboard')
for i, (lx, ly) in enumerate([(-1.4, .6), (1.4, .6), (-1.4, -2.2), (1.4, -2.2)]):
    ob_box(f'FluoroPanel_{i}', (1.2, .6, .03), (lx, ly, CH - .015), 'tex_fluoro_panel', emission=2.0)
# desk
ob_box('Desk_Top', (1.6, .8, .05), (1.05, 1.5, .735), 'tex_wood')
ob_box('Desk_Pedestal', (.42, .72, .71), (1.6, 1.5, .355), 'tex_desk_drawers', {'front': FULL('tex_desk_drawers'), 'all': (1, 1, 8, 8)})
ob_box('Desk_SidePanel', (.04, .72, .71), (0.28, 1.5, .355), 'tex_wood')
ob_box('Desk_ModestyPanel', (1.2, .03, .5), (0.95, 1.85, .45), 'tex_wood')
ob_box('CRT_Monitor', (.40, .40, .37), (1.27, 1.62, .76 + .07 + .185), 'tex_crt_front', {'front': FULL('tex_crt_front'), 'all': (0, 0, 2, 2)}, rot=(0, 0, 8), back_scale=.62)
ob_box('CRT_Stand', (.22, .2, .07), (1.27, 1.64, .795), 'tex_beige_plastic', rot=(0, 0, 8))
ob_box('Keyboard', (.42, .15, .025), (1.25, 1.25, .772), 'tex_keyboard', {'top': FULL('tex_keyboard'), 'all': (0, 0, 1, 1)}, rot=(4, 0, 4))
ob_box('Mouse', (.05, .08, .025), (1.55, 1.27, .772), 'tex_beige_plastic')
ob_box('PC_Tower', (.19, .42, .42), (0.65, 1.62, .76 + .21), 'tex_pc_tower', {'front': FULL('tex_pc_tower'), 'all': (0, 0, 2, 2)})
ob_box('PaperStack', (.22, .30, .04), (1.7, 1.35, .78), 'tex_paper', rot=(0, 0, -12))
prism('CoffeeMug', ngon(6), [(.76, .04, .04), (.86, .04, .04)], 'tex_mug', FULL('tex_mug'), FULL('tex_mug'), FULL('tex_mug'), M=T((.87, 1.3, 0)), coll=OFF, vc_height=VCH)
# chair behind desk
CHm = T((1.2, 2.3, 0)) @ R(rz=12)
box6('Chair_Seat', (.48, .46, .08), 'tex_chair_fabric', {'all': FULL('tex_chair_fabric')}, M=CHm @ T((0, 0, .48)), coll=OFF, vc_height=VCH)
box6('Chair_Back', (.46, .07, .56), 'tex_chair_fabric', {'all': FULL('tex_chair_fabric')}, M=CHm @ T((0, .24, .86)) @ R(rx=-8), coll=OFF, vc_height=VCH)
box6('Chair_Post', (.05, .05, .40), 'tex_black_plastic', {'all': FULL('tex_black_plastic')}, M=CHm @ T((0, 0, .25)), coll=OFF, vc_height=VCH)
for k in range(5):
    box6(f'Chair_Leg_{k}', (.05, .30, .04), 'tex_black_plastic', {'all': FULL('tex_black_plastic')}, M=CHm @ R(rz=72*k) @ T((0, .15, .05)), coll=OFF, vc_height=VCH)
# filing cabinet, water cooler, plant, trash can
ob_box('FilingCabinet', (.46, .62, 1.32), (-2.95, 2.55, .66), 'tex_filing_cabinet', {'front': FULL('tex_filing_cabinet'), 'all': (0, 1, 8, 6)})
ob_box('WaterCooler_Base', (.32, .32, .95), (-3.0, 1.3, .475), 'tex_water_cooler', {'front': FULL('tex_water_cooler'), 'all': (0, 14, 16, 2)})
prism('WaterCooler_Jug', ngon(8, math.pi/8), [(.95, .06, .06), (1.0, .06, .06), (1.04, .14, .14), (1.36, .14, .14), (1.41, .09, .09)],
      'tex_water_jug', FULL('tex_water_jug'), (0, 0, 16, 10), (0, 0, 16, 10), M=T((-3.0, 1.3, 0)), coll=OFF, vc_height=VCH)
prism('Plant_Pot', ngon(8, math.pi/8), [(0, .15, .15), (.38, .2, .2), (.42, .21, .21)], 'tex_pot', FULL('tex_pot'), FULL('tex_soil') if False else (0, 0, 16, 3), (0, 0, 16, 3), M=T((3.0, 2.5, 0)), coll=OFF, vc_height=VCH)
box6('Plant_Soil', (.36, .36, .02), 'tex_soil', {'all': FULL('tex_soil')}, M=T((3.0, 2.5, .40)), coll=OFF, vc_height=VCH)
for k in range(9):
    tilt = 38 if k < 6 else 12; L_ = .55 if k < 6 else .75
    Mleaf = T((3.0, 2.5, .40)) @ R(rz=k*67) @ R(ry=tilt) @ T((0, 0, L_/2))
    box6(f'Plant_Leaf_{k}', (.12, .02, L_), 'tex_leaf', {'all': FULL('tex_leaf')}, M=Mleaf, coll=OFF, vc_height=VCH)
prism('TrashCan', ngon(8, math.pi/8), [(0, .12, .12), (.34, .14, .14)], 'tex_grey_metal', FULL('tex_grey_metal'), None, FULL('tex_grey_metal'), M=T((2.1, 1.75, 0)), coll=OFF, vc_height=VCH)
# wall dressing
ob_box('Poster_Teamwork', (.6, .02, .9), (-1.3, D1 - .011, 1.6), 'tex_poster', {'front': FULL('tex_poster'), 'all': (0, 0, 2, 2)})
prism('WallClock', ngon(8, math.pi/8), [(0, .16, .16), (.04, .16, .16)], 'tex_clock', (0, 0, 16, 1), FULL('tex_clock'), FULL('tex_clock'),
      M=T((1.0, D1 - .04, 2.15)) @ R(rx=90), coll=OFF, vc_height=VCH)
ob_box('Window_Blinds', (.04, 1.5, 1.05), (-W + .02, .4, 1.5), 'tex_window_blinds', {'right': FULL('tex_window_blinds'), 'all': (0, 0, 2, 2)})
ob_box('Whiteboard', (.03, 1.6, .9), (W - .016, .4, 1.45), 'tex_whiteboard', {'left': FULL('tex_whiteboard'), 'all': (0, 0, 2, 2)})

office_objs = [o for o in OFF.objects]
office_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in office_objs if o.type == 'MESH')
print('OFFICE tris', office_tris)
for i, (lx, ly) in enumerate([(-1.4, .6), (1.4, .6), (0, -2.0)]):
    al = bpy.data.lights.new(f'FluoroArea_{i}', 'AREA'); al.shape = 'RECTANGLE'; al.size, al.size_y = 1.2, .6
    al.energy = 95; al.color = (1, 1, .95)
    ao = bpy.data.objects.new(f'FluoroArea_{i}', al); OFF.objects.link(ao); ao.location = (lx, ly, CH - .05)

# place characters
PLACES = {'01_office_worker': ((-.95, -.15, 0), 18), '02_secretary': ((-2.05, .75, 0), 32),
          '03_boss': ((.1, .05, 0), -4), '04_it_guy': ((2.2, .55, 0), -30)}
for c in CHARS:
    p, rz = PLACES[c['key']]; c['root'].location = p; c['root'].rotation_euler = (0, 0, math.radians(rz))
STUDIO.hide_render = True
world_amb_old = bg_amb.inputs['Strength'].default_value; bg_amb.inputs['Strength'].default_value = 0.25
cam_data.lens = 24
look((0.3, -3.3, 1.55), (0.1, 1.0, 0.95)); scn.cycles.samples = 256
render('group_shot')

# scene export (office + characters in place)
export_mode(True)
select_only([o for o in scn.objects if o.type in ('MESH', 'EMPTY')])
bpy.ops.export_scene.fbx(filepath=os.path.join(EXP, 'fbx', 'ps1_90s_office_scene.fbx'), use_selection=True, object_types={'EMPTY', 'MESH'},
                         path_mode='COPY', embed_textures=True, use_triangles=True, colors_type='SRGB', mesh_smooth_type='FACE')
for o in bpy.context.view_layer.objects: o.select_set(False)
for o in STUDIO.objects: pass
select_only([o for o in scn.objects if o.type == 'MESH' and o.name != 'StudioFloor'])
bpy.ops.wm.obj_export(filepath=os.path.join(EXP, 'obj', 'ps1_90s_office_scene.obj'), export_selected_objects=True,
                      export_triangulated_mesh=True, path_mode='COPY', export_materials=True, export_colors=True, export_smooth_groups=False)
export_mode(False)

# ----------------------------------------------------------------- contact sheet (4 rows x 3 views, labelled)
cw, ch, lab = 320, 240, 14
sheet = np.zeros((lab + len(CHARS)*(ch + lab), 3*cw, 4), np.float32); sheet[..., :3] = (0.06, 0.08, 0.12); sheet[..., 3] = 1
lbl = np.zeros((sheet.shape[0], sheet.shape[1], 4), np.uint8)
names = {'01_office_worker': 'OFFICE WORKER', '02_secretary': 'SECRETARY', '03_boss': 'THE BOSS', '04_it_guy': 'IT GUY'}
for j, (vn, _) in enumerate(VIEWS):
    text(lbl, j*cw + 6, 3, {'front': 'FRONT', 'side': 'SIDE', '3q': '3/4 VIEW'}[vn], (255, 230, 120), 2)
for i, c in enumerate(CHARS):
    y = lab + i*(ch + lab)
    text(lbl, 6, y + 2, f"{names[c['key']]}  -  {c['tris']} TRIS", (255, 255, 255), 2)
    for j, (vn, _) in enumerate(VIEWS):
        sheet[y + lab:y + lab + ch, j*cw:(j+1)*cw] = POST[f"{c['key']}_{vn}"]
m = lbl[..., 0] + lbl[..., 1] + lbl[..., 2] > 0
sheet[m, :3] = lbl[m, :3] / 255.0
save_px(up(sheet, 2), os.path.join(REN, 'contact_sheet.png'))

# ----------------------------------------------------------------- pack + save
bpy.ops.file.pack_all()
blend = os.path.join(ROOT, 'PS1_90s_Office_Characters.blend')
bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
report = dict(blender=bpy.app.version_string, blend=blend,
              characters={c['label']: dict(triangles=c['tris'], objects=c['objects'], height_m=c['height']) for c in CHARS},
              office_props_triangles=office_tris)
json.dump(report, open(os.path.join(ROOT, 'report.json'), 'w'), indent=2)
print('REPORT', json.dumps(report))
