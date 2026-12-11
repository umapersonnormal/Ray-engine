"""
Procedural test world + texture atlas + mesher for the offline Iris-pipeline harness.

The textures are generated here (pixel-art style noise); no Mojang assets are used or needed.
The mesher outputs per-vertex attributes in the same form Minecraft/Iris provide them:
position, normal, colour (rgb tint + separate AO in alpha), texcoord, lightmap (0..240 like
Minecraft's UV2), mc_Entity, mc_midTexCoord, at_tangent.
"""
import numpy as np

T = 16          # texel size of a tile
ATLAS_TILES = 16
ATLAS = T * ATLAS_TILES

# ---------------------------------------------------------------- blocks
AIR, GRASS, DIRT, STONE, SAND, WATER, LOG, LEAVES, PLANKS, COBBLE, GLASS, TORCH, GLOWSTONE, SNOW, ICE, \
    TALLGRASS, IRON, BRICKS, FLOWER, GRAVEL, STAINED, LAVA = range(22)

OPAQUE = {GRASS, DIRT, STONE, SAND, LOG, PLANKS, COBBLE, GLOWSTONE, SNOW, IRON, BRICKS, GRAVEL, LAVA}
CUTOUT_CUBE = {LEAVES}
CROSS = {TALLGRASS, FLOWER, TORCH}
TRANSLUCENT = {WATER, GLASS, ICE, STAINED}

# material ids (mc_Entity.x) - must match block.properties / materials.glsl
MAT = {GRASS: 10020, DIRT: 10019, STONE: 10017, SAND: 10016, WATER: 10008, LOG: 10018, LEAVES: 10004,
       PLANKS: 10018, COBBLE: 10017, GLASS: 10014, TORCH: 10011, GLOWSTONE: 10010, SNOW: 10021, ICE: 10013,
       TALLGRASS: 10001, IRON: 10015, BRICKS: 10017, FLOWER: 10001, GRAVEL: 10016, STAINED: 10028, LAVA: 10009}
EMIT = {TORCH: 14, GLOWSTONE: 15, LAVA: 15}

# tile indices in the atlas
TILE = dict(grass_top=0, grass_side=1, dirt=2, stone=3, sand=4, water=5, log_side=6, log_top=7, leaves=8,
            planks=9, cobble=10, glass=11, torch=12, glowstone=13, snow=14, ice=15, tallgrass=16, iron=17,
            bricks=18, flower=19, gravel=20, stained=21, rain=22, lava=23, flame=24, smoke=25, crack=26,
            skin=27, eyes=28, beam=29, sleeve=30)


def block_tiles(b):
    """(top, side, bottom) tile for a cube block."""
    m = {GRASS: ("grass_top", "grass_side", "dirt"), DIRT: ("dirt",) * 3, STONE: ("stone",) * 3,
         SAND: ("sand",) * 3, WATER: ("water",) * 3, LOG: ("log_top", "log_side", "log_top"),
         LEAVES: ("leaves",) * 3, PLANKS: ("planks",) * 3, COBBLE: ("cobble",) * 3, GLASS: ("glass",) * 3,
         GLOWSTONE: ("glowstone",) * 3, SNOW: ("snow",) * 3, ICE: ("ice",) * 3, IRON: ("iron",) * 3,
         BRICKS: ("bricks",) * 3, LAVA: ("lava",) * 3, GRAVEL: ("gravel",) * 3, STAINED: ("stained",) * 3,
         TALLGRASS: ("tallgrass",) * 3, FLOWER: ("flower",) * 3, TORCH: ("torch",) * 3}[b]
    return tuple(TILE[x] for x in m)


# ---------------------------------------------------------------- textures
def _noise(rng, scale=1.0):
    return rng.random((T, T)) * scale


def make_atlas(seed=7):
    rng = np.random.default_rng(seed)
    atlas = np.zeros((ATLAS, ATLAS, 4), np.float32)

    def put(name, img):
        i = TILE[name]
        x, y = (i % ATLAS_TILES) * T, (i // ATLAS_TILES) * T
        atlas[y:y + T, x:x + T] = img

    def rgb(base, var, alpha=1.0, n=None):
        n = _noise(rng) if n is None else n
        img = np.zeros((T, T, 4), np.float32)
        img[..., :3] = np.clip(np.array(base)[None, None] * (1 - var + 2 * var * n[..., None]), 0, 1)
        img[..., 3] = alpha
        return img

    put("grass_top", rgb((0.36, 0.60, 0.22), 0.22))
    side = rgb((0.47, 0.33, 0.22), 0.2)
    g = rgb((0.36, 0.60, 0.22), 0.2)
    fringe = 3 + (rng.random(T) * 3).astype(int)
    for x in range(T):
        side[:fringe[x], x] = g[:fringe[x], x]
    put("grass_side", side)
    put("dirt", rgb((0.47, 0.33, 0.22), 0.22))
    st = rgb((0.50, 0.50, 0.50), 0.18)
    for _ in range(6):
        x, y = rng.integers(0, T, 2)
        st[y, x:x + 3, :3] *= 0.7
    put("stone", st)
    put("sand", rgb((0.86, 0.80, 0.60), 0.08))
    w = rgb((0.75, 0.75, 0.78), 0.12, alpha=0.72)
    put("water", w)
    ls = rgb((0.40, 0.30, 0.18), 0.15)
    for x in range(0, T, 3):
        ls[:, x, :3] *= 0.72
    put("log_side", ls)
    lt = rgb((0.66, 0.52, 0.32), 0.08)
    yy, xx = np.mgrid[0:T, 0:T]
    r = np.sqrt((xx - 7.5) ** 2 + (yy - 7.5) ** 2)
    lt[..., :3] *= (0.85 + 0.15 * np.cos(r * 1.6))[..., None]
    lt[r > 6.8, :3] = ls[r > 6.8, :3]
    put("log_top", lt)
    lv = rgb((0.22, 0.48, 0.14), 0.3)
    lv[..., 3] = (rng.random((T, T)) > 0.32).astype(np.float32)
    put("leaves", lv)
    pl = rgb((0.64, 0.50, 0.31), 0.08)
    for y in range(3, T, 4):
        pl[y, :, :3] *= 0.7
    put("planks", pl)
    cb = rgb((0.48, 0.48, 0.48), 0.25)
    cb[(xx + yy * 3) % 5 == 0, :3] *= 0.65
    put("cobble", cb)
    gl = np.zeros((T, T, 4), np.float32)
    gl[..., :3] = (0.80, 0.88, 0.92)
    frame = (xx == 0) | (yy == 0) | (xx == T - 1) | (yy == T - 1) | ((xx == yy) & (xx > 3) & (xx < 7))
    gl[..., 3] = np.where(frame, 0.85, 0.0)
    put("glass", gl)
    tc = np.zeros((T, T, 4), np.float32)
    tc[6:16, 7:9] = (0.45, 0.32, 0.18, 1)
    tc[3:6, 7:9] = (1.0, 0.85, 0.35, 1)
    tc[4:6, 6:10] = (1.0, 0.65, 0.20, 1)
    put("torch", tc)
    gs = rgb((0.95, 0.78, 0.45), 0.2)
    put("glowstone", gs)
    put("snow", rgb((0.95, 0.97, 1.0), 0.03))
    put("ice", rgb((0.62, 0.76, 0.98), 0.05, alpha=0.72))
    tg = np.zeros((T, T, 4), np.float32)
    for x in range(1, T, 2):
        h = rng.integers(6, 15)
        tg[T - h:, x] = (0.33, 0.60, 0.20, 1)
    put("tallgrass", tg)
    ir = rgb((0.82, 0.82, 0.84), 0.04)
    ir[(xx % 8 == 0) | (yy % 8 == 0), :3] *= 0.85
    put("iron", ir)
    br = rgb((0.58, 0.30, 0.25), 0.12)
    br[(yy % 4 == 0) | (((xx + (yy // 4) * 4) % 8) == 0), :3] = (0.70, 0.67, 0.62)
    put("bricks", br)
    fl = np.zeros((T, T, 4), np.float32)
    fl[8:16, 7:9] = (0.25, 0.55, 0.18, 1)
    fl[4:8, 5:11] = (0.85, 0.12, 0.10, 1)
    fl[5:7, 7:9] = (1.0, 0.85, 0.2, 1)
    put("flower", fl)
    put("gravel", rgb((0.52, 0.49, 0.47), 0.3))
    sg = np.zeros((T, T, 4), np.float32)
    sg[..., :3] = (0.75, 0.30, 0.25)
    sg[..., 3] = np.where(frame, 0.9, 0.55)
    put("stained", sg)
    rn = np.zeros((T, T, 4), np.float32)
    for x in range(0, T, 3):
        y0 = rng.integers(0, T)
        for k in range(6):
            rn[(y0 + k) % T, x] = (0.8, 0.85, 0.95, 0.6)
    put("rain", rn)
    lv2 = rgb((0.95, 0.42, 0.08), 0.35)
    lv2[rng.random((T, T)) > 0.8, :3] = (1.0, 0.85, 0.35)
    put("lava", lv2)
    fl2 = np.zeros((T, T, 4), np.float32)
    rr = np.sqrt((xx - 7.5) ** 2 + ((yy - 9.0) * 0.7) ** 2)
    fl2[rr < 6] = (1.0, 0.75, 0.30, 1.0)
    fl2[rr < 3] = (1.0, 0.95, 0.70, 1.0)
    put("flame", fl2)
    sm = np.zeros((T, T, 4), np.float32)
    sm[..., :3] = 0.35
    sm[..., 3] = np.clip(1 - np.sqrt((xx - 7.5) ** 2 + (yy - 7.5) ** 2) / 7.5, 0, 1) * 0.6
    put("smoke", sm)
    ck = np.zeros((T, T, 4), np.float32)
    ck[..., :3] = 1.0
    ck[..., 3] = 1.0
    for _ in range(5):
        x, y = rng.integers(0, T, 2)
        for k in range(8):
            ck[(y + k) % T, (x + (k * 3) // 4) % T, :3] = 0.25
    put("crack", ck)
    put("skin", rgb((0.33, 0.52, 0.30), 0.15))
    ey = np.zeros((T, T, 4), np.float32)
    ey[6:8, 3:6] = (1.0, 0.2, 0.2, 1.0)
    ey[6:8, 10:13] = (1.0, 0.2, 0.2, 1.0)
    put("eyes", ey)
    bm = np.ones((T, T, 4), np.float32)
    bm[..., :3] = (0.75, 0.95, 1.0)
    put("beam", bm)
    put("sleeve", rgb((0.20, 0.35, 0.65), 0.1))
    # convert sRGB -> stored as 8-bit sRGB values
    return (np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8)


def tile_uv(i):
    u0 = (i % ATLAS_TILES) * T / ATLAS
    v0 = (i // ATLAS_TILES) * T / ATLAS
    s = T / ATLAS
    return u0, v0, s


# ---------------------------------------------------------------- world
SX, SY, SZ = 192, 128, 192


def value_noise2(x, z, scale, seed):
    rng = np.random.default_rng(seed)
    gx = int(SX / scale) + 3
    gz = int(SZ / scale) + 3
    grid = rng.random((gx, gz))
    fx, fz = x / scale, z / scale
    ix, iz = np.floor(fx).astype(int), np.floor(fz).astype(int)
    tx, tz = fx - ix, fz - iz
    tx, tz = tx * tx * (3 - 2 * tx), tz * tz * (3 - 2 * tz)
    a, b = grid[ix, iz], grid[ix + 1, iz]
    c, d = grid[ix, iz + 1], grid[ix + 1, iz + 1]
    return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz


def generate_world(seed=3):
    rng = np.random.default_rng(seed)
    w = np.zeros((SX, SY, SZ), np.uint8)
    xs, zs = np.meshgrid(np.arange(SX), np.arange(SZ), indexing="ij")
    h = 66 + 6 * value_noise2(xs, zs, 32, seed) + 3 * value_noise2(xs, zs, 12, seed + 1)
    # lake + ocean basin (south-east), hill with a cave (north-west), snowy plateau (north-east)
    lake = np.exp(-(((xs - 96) / 22.0) ** 2 + ((zs - 112) / 16.0) ** 2))
    ocean = np.clip((xs + zs - 250) / 40.0, 0, 1)
    hill = 16 * np.exp(-(((xs - 46) / 18.0) ** 2 + ((zs - 50) / 18.0) ** 2))
    plateau = 10 * np.clip(1 - np.maximum(np.abs(xs - 150) - 22, np.abs(zs - 40) - 22) / 6.0, 0, 1)
    h = h - 9 * lake - 14 * ocean + hill + plateau
    h = np.round(h).astype(int)
    sea = 64
    snowy = (xs > 120) & (zs < 70)
    for x in range(SX):
        for z in range(SZ):
            top = h[x, z]
            w[x, :top - 4, z] = STONE
            w[x, top - 4:top, z] = DIRT
            if top <= sea + 1:
                w[x, top - 4:top, z] = SAND if top >= sea - 3 else GRAVEL
                w[x, top - 1, z] = SAND
            else:
                w[x, top - 1, z] = SNOW if snowy[x, z] else GRASS
            if top < sea:
                w[x, top:sea, z] = ICE if (snowy[x, z]) else WATER
                if snowy[x, z]:
                    w[x, top:sea - 1, z] = WATER
    # cave tunnel into the hill
    for t in np.linspace(0, 1, 120):
        cx, cy, cz = 30 + 34 * t, 70 + 4 * np.sin(t * 3), 40 + 22 * t
        r = 3.2
        x0, x1 = int(cx - r - 1), int(cx + r + 2)
        for x in range(x0, x1):
            for y in range(int(cy - r - 1), int(cy + r + 2)):
                for z in range(int(cz - r - 1), int(cz + r + 2)):
                    if (x - cx) ** 2 + (y - cy) ** 2 * 1.5 + (z - cz) ** 2 < r * r and 0 <= y < SY:
                        w[x, y, z] = AIR
    # torches in the cave
    for (x, z) in ((44, 53), (52, 58), (38, 48)):
        y = next(y for y in range(60, 90) if w[x, y, z] == AIR and w[x, y - 1, z] != AIR)
        w[x, y, z] = TORCH
    # forest (west/south-west)
    trees = []
    for _ in range(140):
        x, z = rng.integers(8, 90), rng.integers(80, 184)
        if lake[x, z] > 0.15 or ocean[x, z] > 0.0:
            continue
        top = h[x, z]
        if top <= sea + 1:
            continue
        trees.append((x, z))
        th = rng.integers(5, 8)
        w[x, top:top + th, z] = LOG
        for dx in range(-3, 4):
            for dz in range(-3, 4):
                for dy in range(th - 3, th + 2):
                    if dx * dx + dz * dz + (dy - th + 1) ** 2 * 1.4 < 9.5 + rng.random() * 2:
                        xx, yy, zz = x + dx, top + dy, z + dz
                        if 0 <= xx < SX and 0 <= zz < SZ and w[xx, yy, zz] == AIR:
                            w[xx, yy, zz] = LEAVES
    # grass and flowers
    for x in range(SX):
        for z in range(SZ):
            top = h[x, z]
            if w[x, top - 1, z] == GRASS and w[x, top, z] == AIR:
                r = rng.random()
                if r < 0.35:
                    w[x, top, z] = TALLGRASS
                elif r < 0.37:
                    w[x, top, z] = FLOWER
    # house by the lake
    hx, hz = 104, 80
    base = max(h[hx:hx + 9, hz:hz + 7].max(), sea + 1)
    w[hx:hx + 9, base - 1, hz:hz + 7] = COBBLE
    for y in range(base, base + 5):
        for x in range(hx, hx + 9):
            for z in range(hz, hz + 7):
                edge = x in (hx, hx + 8) or z in (hz, hz + 6)
                corner = x in (hx, hx + 8) and z in (hz, hz + 6)
                w[x, y, z] = (LOG if corner else (PLANKS if y > base else COBBLE)) if edge else AIR
    for x in range(hx - 1, hx + 10):
        for z in range(hz - 1, hz + 8):
            w[x, base + 5, z] = BRICKS
    # windows (glass + one stained), door, light sources
    for x in (hx + 2, hx + 3, hx + 5, hx + 6):
        w[x, base + 2, hz + 6] = GLASS
        w[x, base + 3, hz + 6] = GLASS
        w[x, base + 2, hz] = GLASS
    w[hx + 8, base + 2, hz + 3] = STAINED
    w[hx + 8, base + 3, hz + 3] = STAINED
    w[hx + 4, base, hz + 6] = AIR
    w[hx + 4, base + 1, hz + 6] = AIR
    w[hx + 2, base, hz + 2] = IRON
    w[hx + 6, base + 4, hz + 3] = GLOWSTONE
    w[hx + 3, base + 2, hz + 7] = TORCH if w[hx + 3, base + 2, hz + 7] == AIR else w[hx + 3, base + 2, hz + 7]
    w[hx + 5, base, hz + 8] = TORCH
    # lava pool and a beacon base next to the house (extra test scenes)
    for x in range(hx - 9, hx - 4):
        for z in range(hz + 2, hz + 6):
            top = h[x, z]
            w[x, top - 1, z] = LAVA
            w[x, top - 2, z] = STONE
            w[x, top:top + 3, z] = 0
    w[hx + 13, base - 1, hz + 3] = IRON
    return w, h, {"house": (hx, base, hz), "trees": trees, "sea": sea,
                  "lava": (hx - 7, int(h[hx - 7, hz + 3]), hz + 3), "beacon": (hx + 13, base, hz + 3)}


def compute_light(w):
    """Minecraft-like sky light / block light flood fill (vectorised relaxation)."""
    opaque = np.isin(w, list(OPAQUE))
    dims = w.shape
    sky = np.zeros(dims, np.int8)
    # direct sky light: full brightness down the column until the first opaque/leaf/water block
    blocked = np.isin(w, list(OPAQUE | {LEAVES, WATER, ICE}))
    first = np.cumsum(blocked[:, ::-1, :], axis=1)[:, ::-1, :] > 0
    sky[~first] = 15
    atten = np.where(np.isin(w, [LEAVES, WATER, ICE]), 2, 1).astype(np.int8)
    block = np.zeros(dims, np.int8)
    for b, lv in EMIT.items():
        block[w == b] = lv

    def relax(L, seed_fixed):
        for _ in range(15):
            n = L.copy()
            for axis in range(3):
                for s in (1, -1):
                    sh = np.roll(L, s, axis=axis)
                    n = np.maximum(n, sh - atten)
            n[opaque & ~seed_fixed] = 0
            n = np.maximum(n, 0)
            L = n
        return L
    sky = relax(sky, np.zeros(dims, bool))
    block = relax(block, np.isin(w, list(EMIT)))
    return sky, block


def build_mesh(w, sky, block):
    """Returns dict of numpy arrays for 'solid' (opaque + cutout) and 'translucent' geometry."""
    SXw, SYw, SZw = w.shape
    out = {"solid": [], "translucent": []}
    faces = [  # normal, 4 corner offsets (ccw seen from outside), uv corners, tangent
        ((0, 1, 0), [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)], (1, 0, 0)),
        ((0, -1, 0), [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)], (1, 0, 0)),
        ((1, 0, 0), [(1, 1, 1), (1, 0, 1), (1, 0, 0), (1, 1, 0)], (0, 0, -1)),
        ((-1, 0, 0), [(0, 1, 0), (0, 0, 0), (0, 0, 1), (0, 1, 1)], (0, 0, 1)),
        ((0, 0, 1), [(0, 1, 1), (0, 0, 1), (1, 0, 1), (1, 1, 1)], (1, 0, 0)),
        ((0, 0, -1), [(1, 1, 0), (1, 0, 0), (0, 0, 0), (0, 1, 0)], (-1, 0, 0)),
    ]

    def light_at(x, y, z):
        if 0 <= x < SXw and 0 <= y < SYw and 0 <= z < SZw:
            return sky[x, y, z], block[x, y, z], (w[x, y, z] in OPAQUE)
        return 15, 0, False

    def emit(kind, pos, normal, color, uv, lm, mid, ent, tangent):
        out[kind].append((pos, normal, color, uv, lm, mid, ent, tangent))

    solid_like = OPAQUE | CUTOUT_CUBE
    opaque_mask = np.isin(w, list(OPAQUE))
    exposed = np.zeros(w.shape, bool)
    for axis in range(3):
        for s in (1, -1):
            exposed |= ~np.roll(opaque_mask, s, axis=axis)
    exposed &= (w != AIR)
    for x, y, z in np.argwhere(exposed):
            b = w[x, y, z]
            ent = MAT[b]
            if b in CROSS:
                top, side, _ = block_tiles(b)
                u0, v0, s = tile_uv(side)
                sl, bl, _ = light_at(x, y, z)
                lm = (int(bl) * 16, int(sl) * 16)
                hgt = 0.9 if b != TORCH else 0.65
                inset = 0.15 if b != TORCH else 0.4
                for (ax, az, bx, bz) in ((inset, inset, 1 - inset, 1 - inset), (inset, 1 - inset, 1 - inset, inset)):
                    quad = [(ax, hgt, az), (ax, 0, az), (bx, 0, bz), (bx, hgt, bz)]
                    uvs = [(u0, v0), (u0, v0 + s), (u0 + s, v0 + s), (u0 + s, v0)]
                    nrm = np.cross(np.subtract(quad[1], quad[0]), np.subtract(quad[2], quad[1]))
                    nrm = tuple(nrm / np.linalg.norm(nrm))
                    tan = tuple(np.subtract(quad[3], quad[0]) / np.linalg.norm(np.subtract(quad[3], quad[0])))
                    for i in (0, 1, 2, 0, 2, 3):
                        p = (x + quad[i][0], y + quad[i][1], z + quad[i][2])
                        emit("solid", p, nrm, (1, 1, 1, 1), uvs[i], lm, (u0 + s / 2, v0 + s / 2), ent, tan + (1,))
                continue
            top, side, bottom = block_tiles(b)
            kind = "translucent" if b in TRANSLUCENT else "solid"
            for fi, (n, corners, tan) in enumerate(faces):
                nx, ny, nz_ = x + n[0], y + n[1], z + n[2]
                nb = w[nx, ny, nz_] if (0 <= nx < SXw and 0 <= ny < SYw and 0 <= nz_ < SZw) else AIR
                if b in TRANSLUCENT:
                    if nb == b or nb in OPAQUE:
                        continue
                elif b in CUTOUT_CUBE:
                    if nb in OPAQUE:
                        continue
                else:
                    if nb in solid_like and nb != LEAVES:
                        continue
                    if nb == LEAVES and b == LEAVES:
                        continue
                tile = top if n[1] == 1 else (bottom if n[1] == -1 else side)
                u0, v0, s = tile_uv(tile)
                if n[1] != 0:
                    uvs = [(u0, v0), (u0, v0 + s), (u0 + s, v0 + s), (u0 + s, v0)]
                else:
                    uvs = [(u0, v0), (u0, v0 + s), (u0 + s, v0 + s), (u0 + s, v0)]
                verts = []
                for ci, c in enumerate(corners):
                    # smooth light + vanilla AO from the voxels around the vertex in the face plane
                    off = [c[k] * 2 - 1 for k in range(3)]
                    samples = []
                    occ = []
                    for da in (0, 1):
                        for db in (0, 1):
                            d = list(n)
                            axes = [k for k in range(3) if n[k] == 0]
                            d[axes[0]] += off[axes[0]] * da
                            d[axes[1]] += off[axes[1]] * db
                            sl, bl, op = light_at(x + d[0], y + d[1], z + d[2])
                            occ.append(op)
                            if not op:
                                samples.append((sl, bl))
                    s1, s2, corner = occ[1], occ[2], occ[3]
                    ao_level = 0 if (s1 and s2) else 3 - (int(s1) + int(s2) + int(corner))
                    ao = [0.5, 0.7, 0.85, 1.0][ao_level]
                    if samples:
                        sl = sum(p[0] for p in samples) / len(samples)
                        bl = sum(p[1] for p in samples) / len(samples)
                    else:
                        sl, bl = 0, 0
                    yo = c[1]
                    if b == WATER and n[1] == 1:
                        yo = 0.875
                    elif b == WATER and c[1] == 1 and (y + 1 < SYw and w[x, y + 1, z] != WATER):
                        yo = 0.875
                    pos = (x + c[0], y + yo, z + c[2])
                    verts.append((pos, (float(bl) * 16, float(sl) * 16), ao))
                tint = (1, 1, 1)
                if b == WATER:
                    tint = (0.247, 0.463, 0.894)
                elif b == LEAVES:
                    tint = (0.9, 1.0, 0.85)
                for i in (0, 1, 2, 0, 2, 3):
                    pos, lm, ao = verts[i]
                    emit(kind, pos, n, tint + (ao,), uvs[i], lm, (u0 + s / 2, v0 + s / 2), MAT[b], tan + (1,))
                if b == WATER and n[1] == 1:
                    # underside of the surface (seen from below)
                    for i in (0, 2, 1, 0, 3, 2):
                        pos, lm, ao = verts[i]
                        emit(kind, pos, (0, -1, 0), tint + (ao,), uvs[i], lm, (u0 + s / 2, v0 + s / 2), MAT[b], tan + (1,))
    arrays = {}
    for kind, vl in out.items():
        if not vl:
            continue
        arrays[kind] = {
            "pos": np.array([v[0] for v in vl], np.float32),
            "normal": np.array([v[1] for v in vl], np.float32),
            "color": np.array([v[2] for v in vl], np.float32),
            "uv": np.array([v[3] for v in vl], np.float32),
            "lm": np.array([v[4] for v in vl], np.float32),
            "mid": np.array([v[5] for v in vl], np.float32),
            "ent": np.array([[v[6], 0, 0, 0] for v in vl], np.float32),
            "tangent": np.array([v[7] for v in vl], np.float32),
        }
    return arrays
