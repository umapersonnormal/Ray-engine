"""
Extra geometry for the harness, exercising programs the voxel world alone does not reach:
entities (gbuffers_entities, with a hurt flash), glowing eyes (gbuffers_spidereyes, additive),
beacon beam (gbuffers_beaconbeam), block-breaking cracks (gbuffers_damagedblock, multiplicative),
particles (gbuffers_textured), block outline (gbuffers_basic, GL_LINES), the player's hand holding
a torch (gbuffers_hand) and a stained-glass block held in the hand (gbuffers_hand_water).
"""
import numpy as np
from OpenGL import GL

import world as W
from pipeline import Mesh


class Builder:
    def __init__(self):
        self.v = {k: [] for k in ("pos", "normal", "color", "uv", "lm", "mid", "ent", "tangent")}

    def quad(self, corners, normal, tile, color=(1, 1, 1, 1), lm=(0, 240), ent=0.0, uv_rect=None):
        u0, v0, s = W.tile_uv(W.TILE[tile])
        if uv_rect:
            a, b, c, d = uv_rect
            uvs = [(u0 + a * s, v0 + b * s), (u0 + a * s, v0 + d * s), (u0 + c * s, v0 + d * s), (u0 + c * s, v0 + b * s)]
        else:
            uvs = [(u0, v0), (u0, v0 + s), (u0 + s, v0 + s), (u0 + s, v0)]
        t = np.subtract(corners[3], corners[0])
        t = tuple(t / (np.linalg.norm(t) + 1e-9)) + (1.0,)
        for i in (0, 1, 2, 0, 2, 3):
            self.v["pos"].append(corners[i]); self.v["normal"].append(normal); self.v["color"].append(color)
            self.v["uv"].append(uvs[i]); self.v["lm"].append(lm); self.v["mid"].append((u0 + s / 2, v0 + s / 2))
            self.v["ent"].append((ent, 0, 0, 0)); self.v["tangent"].append(t)

    def box(self, lo, hi, tile, color=(1, 1, 1, 1), lm=(0, 240), ent=0.0, faces="all"):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        F = {
            "+y": ([(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)], (0, 1, 0)),
            "-y": ([(x0, y0, z1), (x0, y0, z0), (x1, y0, z0), (x1, y0, z1)], (0, -1, 0)),
            "+x": ([(x1, y1, z1), (x1, y0, z1), (x1, y0, z0), (x1, y1, z0)], (1, 0, 0)),
            "-x": ([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], (-1, 0, 0)),
            "+z": ([(x0, y1, z1), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1)], (0, 0, 1)),
            "-z": ([(x1, y1, z0), (x1, y0, z0), (x0, y0, z0), (x0, y1, z0)], (0, 0, -1)),
        }
        for k, (c, n) in F.items():
            if faces == "all" or k in faces:
                self.quad(c, n, tile, color, lm, ent)

    def lines(self, lo, hi, color=(0, 0, 0, 0.4)):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        pts = [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]
        for a, b in ((0, 1), (1, 2), (2, 3), (3, 0), (4, 5), (5, 6), (6, 7), (7, 4), (0, 4), (1, 5), (2, 6), (3, 7)):
            for p in (pts[a], pts[b]):
                self.v["pos"].append(p); self.v["normal"].append((0, 1, 0)); self.v["color"].append(color)
                self.v["uv"].append((0, 0)); self.v["lm"].append((0, 240)); self.v["mid"].append((0, 0))
                self.v["ent"].append((0, 0, 0, 0)); self.v["tangent"].append((1, 0, 0, 1))

    def mesh(self, primitive=GL.GL_TRIANGLES):
        return Mesh({k: np.array(v, np.float32) for k, v in self.v.items()}, primitive)


def build(info, world, cam, target, block_light, sky_light):
    """Meshes for the extras scenes, placed around the house / lava pool / beacon."""
    hx, hy, hz = info["house"]
    bx, by, bz = info["beacon"]
    out = {}
    lm_lit = (block_light * 16, sky_light * 16)

    # entity: a simple humanoid (body + head) standing near the lava, with glowing eyes
    ex, ez = hx - 3.0, hz + 9.0
    ey = float(next(y for y in range(world.shape[1] - 1, 0, -1) if world[int(ex), y, int(ez)] in W.OPAQUE) + 1)
    e = Builder()
    e.box((ex - 0.3, ey, ez - 0.15), (ex + 0.3, ey + 1.4, ez + 0.15), "sleeve", lm=lm_lit)
    e.box((ex - 0.25, ey + 1.4, ez - 0.25), (ex + 0.25, ey + 1.9, ez + 0.25), "skin", lm=lm_lit)
    out["entities"] = [e.mesh()]
    eyes = Builder()
    eyes.quad([(ex - 0.25, ey + 1.9, ez + 0.252), (ex - 0.25, ey + 1.4, ez + 0.252),
               (ex + 0.25, ey + 1.4, ez + 0.252), (ex + 0.25, ey + 1.9, ez + 0.252)], (0, 0, 1), "eyes", lm=lm_lit)
    out["eyes"] = [eyes.mesh()]

    # beacon beam
    b = Builder()
    for (ax, az, cx, cz) in ((bx + 0.3, bz + 0.5, bx + 0.7, bz + 0.5), (bx + 0.5, bz + 0.3, bx + 0.5, bz + 0.7)):
        b.quad([(ax, by + 60, az), (ax, by, az), (cx, by, cz), (cx, by + 60, cz)], (0, 0, 1), "beam",
               color=(0.6, 0.9, 1.0, 1.0), lm=(240, 240))
    out["beacon"] = [b.mesh()]

    # block being broken: crack overlay on the top of the block in front of the house door
    cx_, cz_ = hx + 4, hz + 9
    cy_ = float(next(y for y in range(world.shape[1] - 1, 0, -1) if world[cx_, y, cz_] in W.OPAQUE) + 1)
    d = Builder()
    d.quad([(cx_, cy_ + 0.002, cz_), (cx_, cy_ + 0.002, cz_ + 1), (cx_ + 1, cy_ + 0.002, cz_ + 1),
            (cx_ + 1, cy_ + 0.002, cz_)], (0, 1, 0), "crack")
    out["damaged"] = [d.mesh()]
    ln = Builder()
    ln.lines((cx_ - 0.002, cy_ - 1.002, cz_ - 0.002), (cx_ + 1.002, cy_ + 0.002, cz_ + 1.002))
    out["lines"] = [ln.mesh(GL.GL_LINES)]

    # particles: flames and smoke above the lava pool, camera-facing billboards
    fwd = np.array(target) - np.array(cam)
    fwd /= np.linalg.norm(fwd)
    right = np.cross(fwd, (0, 1, 0))
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    p = Builder()
    rng = np.random.default_rng(3)
    lx, ly, lz = info["lava"]
    for i in range(24):
        c = np.array((lx + rng.uniform(-2, 2), ly + rng.uniform(0.1, 2.5), lz + rng.uniform(-1.5, 1.5)))
        size = rng.uniform(0.08, 0.22)
        kind = "flame" if c[1] < ly + 1.2 else "smoke"
        q = [tuple(c - right * size + up * size), tuple(c - right * size - up * size),
             tuple(c + right * size - up * size), tuple(c + right * size + up * size)]
        p.quad(q, tuple(-fwd), kind, lm=(240, 240) if kind == "flame" else lm_lit)
    out["particles"] = [p.mesh()]

    # hand: arm holding a torch (view space, Minecraft hand placement), and a glass block in the off hand
    h = Builder()
    h.box((0.42, -0.75, -0.95), (0.58, -0.45, -0.55), "sleeve", lm=lm_lit)
    h.box((0.46, -0.47, -0.80), (0.54, -0.25, -0.72), "torch", lm=(240, 240), ent=0.0)
    out["hand"] = [h.mesh()]
    g = Builder()
    g.box((-0.62, -0.62, -0.95), (-0.38, -0.38, -0.71), "stained", lm=lm_lit)
    out["hand_water"] = [g.mesh()]
    return out
