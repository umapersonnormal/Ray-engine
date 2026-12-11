"""
Offline emulation of the Iris/OptiFine shaderpack pipeline on a real OpenGL driver (Mesa).

Implements the parts of Iris the pack relies on:
  * colortex0-15 with the formats/clear flags/clear colours declared by the pack, each with a
    main and an alternate texture. Deferred/composite passes write the alternate texture and flip
    after the pass (so a pass can read the previous contents of the buffer it writes);
    gbuffers passes write the main textures directly. Buffers with Clear=false persist.
  * depthtex0 (all geometry), depthtex1 (before translucents), shadowtex0/shadowtex1 (opaque
    only)/shadowcolor0, colortexNMipmapEnabled, RENDERTARGETS parsing.
  * program order: shadow -> prepare -> gbuffers (opaque) -> deferred* -> gbuffers_water,
    gbuffers_weather -> composite* -> final.
  * the standard uniforms, computed from the scene description.
"""
import ctypes
import math
import os
import sys
import time

import numpy as np
from OpenGL import GL

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import irispack  # noqa: E402

FORMATS = {
    "RGBA8": (GL.GL_RGBA8, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE),
    "RGBA16": (GL.GL_RGBA16, GL.GL_RGBA, GL.GL_UNSIGNED_SHORT),
    "RGBA16F": (GL.GL_RGBA16F, GL.GL_RGBA, GL.GL_HALF_FLOAT),
    "RGBA32F": (GL.GL_RGBA32F, GL.GL_RGBA, GL.GL_FLOAT),
    "R11F_G11F_B10F": (GL.GL_R11F_G11F_B10F, GL.GL_RGB, GL.GL_FLOAT),
}


# ------------------------------------------------------------------ matrices
def perspective(fovy_deg, aspect, near, far):
    f = 1.0 / math.tan(math.radians(fovy_deg) / 2)
    m = np.zeros((4, 4), np.float64)
    m[0, 0] = f / aspect
    m[1, 1] = f
    m[2, 2] = (far + near) / (near - far)
    m[2, 3] = 2 * far * near / (near - far)
    m[3, 2] = -1
    return m


def ortho(l, r, b, t, n, f):
    m = np.identity(4)
    m[0, 0] = 2 / (r - l)
    m[1, 1] = 2 / (t - b)
    m[2, 2] = -2 / (f - n)
    m[0, 3] = -(r + l) / (r - l)
    m[1, 3] = -(t + b) / (t - b)
    m[2, 3] = -(f + n) / (f - n)
    return m


def look_rotation(forward, up=(0, 1, 0)):
    f = np.array(forward, np.float64)
    f /= np.linalg.norm(f)
    u = np.array(up, np.float64)
    if abs(np.dot(f, u)) > 0.999:
        u = np.array((0, 0, 1.0))
    s = np.cross(f, u)
    s /= np.linalg.norm(s)
    u = np.cross(s, f)
    m = np.identity(4)
    m[0, :3] = s
    m[1, :3] = u
    m[2, :3] = -f
    return m


def translate(v):
    m = np.identity(4)
    m[:3, 3] = v
    return m


def gl_mat(m):
    return np.ascontiguousarray(m.T, dtype=np.float32)  # column-major


# ------------------------------------------------------------------ GL helpers
def make_tex(w, h, fmt, linear=True, mip=False):
    tex = GL.glGenTextures(1)
    GL.glBindTexture(GL.GL_TEXTURE_2D, tex)
    internal, f, t = FORMATS[fmt]
    GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, internal, w, h, 0, f, t, None)
    filt = GL.GL_LINEAR if linear else GL.GL_NEAREST
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, filt)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAG_FILTER, filt)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_WRAP_S, GL.GL_CLAMP_TO_EDGE)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_WRAP_T, GL.GL_CLAMP_TO_EDGE)
    return tex


def make_depth(w, h, linear=False):
    tex = GL.glGenTextures(1)
    GL.glBindTexture(GL.GL_TEXTURE_2D, tex)
    GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, GL.GL_DEPTH_COMPONENT32F, w, h, 0, GL.GL_DEPTH_COMPONENT, GL.GL_FLOAT, None)
    filt = GL.GL_LINEAR if linear else GL.GL_NEAREST
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, filt)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAG_FILTER, filt)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_WRAP_S, GL.GL_CLAMP_TO_EDGE)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_WRAP_T, GL.GL_CLAMP_TO_EDGE)
    GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_COMPARE_MODE, GL.GL_NONE)
    return tex


def compile_program(vs, fs, name):
    def comp(src, kind):
        sh = GL.glCreateShader(kind)
        GL.glShaderSource(sh, src)
        GL.glCompileShader(sh)
        if not GL.glGetShaderiv(sh, GL.GL_COMPILE_STATUS):
            raise RuntimeError(f"{name}: {GL.glGetShaderInfoLog(sh)}")
        return sh
    p = GL.glCreateProgram()
    GL.glAttachShader(p, comp(vs, GL.GL_VERTEX_SHADER))
    GL.glAttachShader(p, comp(fs, GL.GL_FRAGMENT_SHADER))
    GL.glLinkProgram(p)
    if not GL.glGetProgramiv(p, GL.GL_LINK_STATUS):
        raise RuntimeError(f"{name}: link {GL.glGetProgramInfoLog(p)}")
    return p


class Program:
    def __init__(self, folder, name, options):
        self.name = name
        self.vs = irispack.load_program(folder, name, "vsh", options)
        self.fs = irispack.load_program(folder, name, "fsh", options)
        self.id = compile_program(self.vs, self.fs, name)
        self.targets = irispack.render_targets(self.fs)
        self.mips = irispack.mipmapped(self.fs)
        self.locs = {}
        n = GL.glGetProgramiv(self.id, GL.GL_ACTIVE_UNIFORMS)
        self.active = set()
        for i in range(n):
            nm, size, typ = GL.glGetActiveUniform(self.id, i)
            nm = nm.decode() if isinstance(nm, bytes) else nm
            self.active.add(nm.split("[")[0])

    def loc(self, name):
        if name not in self.locs:
            self.locs[name] = GL.glGetUniformLocation(self.id, name)
        return self.locs[name]


class Mesh:
    """Legacy (compatibility profile) vertex arrays: built-in + generic attributes."""

    def __init__(self, arrays, primitive=GL.GL_TRIANGLES):
        self.primitive = primitive
        self.count = len(arrays["pos"])
        self.vbos = {}
        for k, a in arrays.items():
            vbo = GL.glGenBuffers(1)
            GL.glBindBuffer(GL.GL_ARRAY_BUFFER, vbo)
            GL.glBufferData(GL.GL_ARRAY_BUFFER, a.nbytes, np.ascontiguousarray(a), GL.GL_STATIC_DRAW)
            self.vbos[k] = (vbo, a.shape[1])

    def draw(self, program):
        def bind(k):
            vbo, n = self.vbos[k]
            GL.glBindBuffer(GL.GL_ARRAY_BUFFER, vbo)
            return n
        n = bind("pos")
        GL.glEnableClientState(GL.GL_VERTEX_ARRAY)
        GL.glVertexPointer(n, GL.GL_FLOAT, 0, None)
        bind("normal")
        GL.glEnableClientState(GL.GL_NORMAL_ARRAY)
        GL.glNormalPointer(GL.GL_FLOAT, 0, None)
        n = bind("color")
        GL.glEnableClientState(GL.GL_COLOR_ARRAY)
        GL.glColorPointer(n, GL.GL_FLOAT, 0, None)
        for unit, key in ((0, "uv"), (1, "lm")):
            n = bind(key)
            GL.glClientActiveTexture(GL.GL_TEXTURE0 + unit)
            GL.glEnableClientState(GL.GL_TEXTURE_COORD_ARRAY)
            GL.glTexCoordPointer(n, GL.GL_FLOAT, 0, None)
        enabled = []
        for attr, key in (("mc_Entity", "ent"), ("mc_midTexCoord", "mid"), ("at_tangent", "tangent")):
            loc = GL.glGetAttribLocation(program.id, attr)
            if loc >= 0 and key in self.vbos:
                n = bind(key)
                GL.glEnableVertexAttribArray(loc)
                GL.glVertexAttribPointer(loc, n, GL.GL_FLOAT, GL.GL_FALSE, 0, None)
                enabled.append(loc)
        GL.glDrawArrays(self.primitive, 0, self.count)
        for loc in enabled:
            GL.glDisableVertexAttribArray(loc)
        for unit in (0, 1):
            GL.glClientActiveTexture(GL.GL_TEXTURE0 + unit)
            GL.glDisableClientState(GL.GL_TEXTURE_COORD_ARRAY)
        GL.glDisableClientState(GL.GL_VERTEX_ARRAY)
        GL.glDisableClientState(GL.GL_NORMAL_ARRAY)
        GL.glDisableClientState(GL.GL_COLOR_ARRAY)
        GL.glBindBuffer(GL.GL_ARRAY_BUFFER, 0)


class Pipeline:
    def __init__(self, width, height, options, folder="", atlas=None):
        self.w, self.h = width, height
        self.options = options
        self.folder = folder
        names = irispack.program_names(folder)
        t0 = time.time()
        self.programs = {n: Program(folder, n, options) for n in names}
        self.compile_time = time.time() - t0
        srcs = [p.fs for p in self.programs.values()] + [p.vs for p in self.programs.values()]
        self.formats, clears, colors = irispack.buffer_settings(srcs)
        self.clear = {i: clears.get(i, True) for i in range(16)}
        self.clear_color = {i: colors.get(i, [0, 0, 0, 0]) for i in range(16)}
        self.ctex = {}
        for i in range(16):
            fmt = self.formats.get(i, "RGBA8")
            self.ctex[i] = [make_tex(width, height, fmt), make_tex(width, height, fmt)]  # [main, alt]
        self.depth0 = make_depth(width, height)
        self.depth1 = make_depth(width, height)
        self.depth2 = make_depth(width, height)
        sres = int(re_value(self.programs["shadow"].vs, "shadowMapResolution"))
        self.shadow_res = sres
        self.shadow_dist = float(re_value(self.programs["shadow"].vs, "shadowDistance"))
        self.shadowtex0 = make_depth(sres, sres, linear=True)
        self.shadowtex1 = make_depth(sres, sres, linear=True)
        self.shadowcolor0 = make_tex(sres, sres, "RGBA8")
        self.fbo = GL.glGenFramebuffers(1)
        self.out_tex = make_tex(width, height, "RGBA8")
        self.atlas = GL.glGenTextures(1)
        GL.glBindTexture(GL.GL_TEXTURE_2D, self.atlas)
        GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, GL.GL_RGBA8, atlas.shape[1], atlas.shape[0], 0, GL.GL_RGBA,
                        GL.GL_UNSIGNED_BYTE, atlas)
        GL.glGenerateMipmap(GL.GL_TEXTURE_2D)
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_NEAREST_MIPMAP_LINEAR)
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAG_FILTER, GL.GL_NEAREST)
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAX_LEVEL, 4)
        self.atlas_size = (atlas.shape[1], atlas.shape[0])
        self.default_normals = self._solid_tex((128, 128, 255, 255))
        self.default_specular = self._solid_tex((0, 0, 0, 0))
        self.frame = 0
        self.prev = None
        self.timings = {}
        self.first_frame = True

    def _solid_tex(self, rgba):
        t = GL.glGenTextures(1)
        GL.glBindTexture(GL.GL_TEXTURE_2D, t)
        GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, GL.GL_RGBA8, 1, 1, 0, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE,
                        np.array(rgba, np.uint8))
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_NEAREST)
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAG_FILTER, GL.GL_NEAREST)
        return t

    # -------------------------------------------------------------- uniforms
    def set_uniforms(self, prog, U):
        GL.glUseProgram(prog.id)
        for name, val in U.items():
            if name not in prog.active:
                continue
            loc = prog.loc(name)
            if loc < 0:
                continue
            if isinstance(val, np.ndarray) and val.shape == (4, 4):
                GL.glUniformMatrix4fv(loc, 1, GL.GL_FALSE, gl_mat(val))
            elif isinstance(val, tuple) and val[0] == "ivec2":
                GL.glUniform2i(loc, *val[1])
            elif isinstance(val, tuple) and val[0] == "ivec3":
                GL.glUniform3i(loc, *val[1])
            elif isinstance(val, int) and not isinstance(val, bool):
                GL.glUniform1i(loc, val)
            elif isinstance(val, (float, np.floating)):
                GL.glUniform1f(loc, float(val))
            elif len(val) == 3:
                GL.glUniform3f(loc, *[float(x) for x in val])
            elif len(val) == 4:
                GL.glUniform4f(loc, *[float(x) for x in val])
            elif len(val) == 2:
                GL.glUniform2f(loc, *[float(x) for x in val])

    def bind_samplers(self, prog, shadow_pass=False):
        unit = 0
        for name in sorted(prog.active):
            tex = None
            if name in ("gtexture", "texture"):
                tex = self.atlas
            elif name.startswith("colortex"):
                tex = self.ctex[int(name[8:])][0]
            elif name == "depthtex0":
                tex = self.depth0
            elif name == "depthtex1":
                tex = self.depth1
            elif name == "depthtex2":
                tex = self.depth2
            elif name == "shadowtex0":
                tex = self.shadowtex0
            elif name == "shadowtex1":
                tex = self.shadowtex1
            elif name == "shadowcolor0":
                tex = self.shadowcolor0
            elif name == "normals":
                tex = self.default_normals
            elif name == "specular":
                tex = self.default_specular
            if tex is None:
                continue
            GL.glActiveTexture(GL.GL_TEXTURE0 + unit)
            GL.glBindTexture(GL.GL_TEXTURE_2D, tex)
            GL.glUniform1i(prog.loc(name), unit)
            unit += 1
        GL.glActiveTexture(GL.GL_TEXTURE0)

    def attach(self, color_textures, depth=None, size=None):
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER, self.fbo)
        for i in range(8):
            GL.glFramebufferTexture2D(GL.GL_FRAMEBUFFER, GL.GL_COLOR_ATTACHMENT0 + i, GL.GL_TEXTURE_2D, 0, 0)
        for i, t in enumerate(color_textures):
            GL.glFramebufferTexture2D(GL.GL_FRAMEBUFFER, GL.GL_COLOR_ATTACHMENT0 + i, GL.GL_TEXTURE_2D, t, 0)
        GL.glFramebufferTexture2D(GL.GL_FRAMEBUFFER, GL.GL_DEPTH_ATTACHMENT, GL.GL_TEXTURE_2D, depth or 0, 0)
        GL.glDrawBuffers(len(color_textures), [GL.GL_COLOR_ATTACHMENT0 + i for i in range(len(color_textures))])
        st = GL.glCheckFramebufferStatus(GL.GL_FRAMEBUFFER)
        if st != GL.GL_FRAMEBUFFER_COMPLETE:
            raise RuntimeError(f"FBO incomplete {st}")
        w, h = size or (self.w, self.h)
        GL.glViewport(0, 0, w, h)

    def fullscreen(self, prog, U):
        """Deferred/composite style pass: write alternates, then flip."""
        for n in prog.mips:
            GL.glBindTexture(GL.GL_TEXTURE_2D, self.ctex[n][0])
            GL.glGenerateMipmap(GL.GL_TEXTURE_2D)
            GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_LINEAR_MIPMAP_LINEAR)
        final = prog.name == "final"
        targets = [self.out_tex] if final else [self.ctex[n][1] for n in prog.targets]
        self.attach(targets)
        GL.glDisable(GL.GL_DEPTH_TEST)
        GL.glDisable(GL.GL_BLEND)
        self.set_uniforms(prog, U)
        self.bind_samplers(prog)
        GL.glMatrixMode(GL.GL_PROJECTION)
        GL.glLoadMatrixf(gl_mat(ortho(0, 1, 0, 1, -1, 1)))
        GL.glMatrixMode(GL.GL_MODELVIEW)
        GL.glLoadIdentity()
        GL.glBegin(GL.GL_QUADS)
        for (x, y) in ((0, 0), (1, 0), (1, 1), (0, 1)):
            GL.glMultiTexCoord2f(GL.GL_TEXTURE0, x, y)
            GL.glVertex3f(x, y, 0)
        GL.glEnd()
        if not final:
            for n in prog.targets:
                self.ctex[n].reverse()
            if getattr(self, "dump", None):
                for n in prog.targets:
                    self.dump_buffer(f"{prog.name}_ct{n}", n)
        for n in prog.mips:
            GL.glBindTexture(GL.GL_TEXTURE_2D, self.ctex[n][1] if n in prog.targets else self.ctex[n][0])
            GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_LINEAR)

    def geometry(self, prog, meshes, U, modelview, projection, blend=False, size=None, targets=None, depth=None,
                 cull=False, blend_func=None):
        tex = targets if targets is not None else [self.ctex[n][0] for n in prog.targets]
        self.attach(tex, depth if depth is not None else self.depth0, size)
        GL.glEnable(GL.GL_DEPTH_TEST)
        GL.glDepthFunc(GL.GL_LEQUAL)
        if cull:
            # Minecraft draws translucent block faces with back-face culling (e.g. the two
            # opposite-facing water surface quads must not z-fight)
            GL.glEnable(GL.GL_CULL_FACE)
            GL.glCullFace(GL.GL_BACK)
            GL.glFrontFace(GL.GL_CCW)
        else:
            GL.glDisable(GL.GL_CULL_FACE)
        if blend:
            GL.glEnable(GL.GL_BLEND)
            if blend_func:
                GL.glBlendFunc(*blend_func)
            else:
                GL.glBlendFuncSeparate(GL.GL_SRC_ALPHA, GL.GL_ONE_MINUS_SRC_ALPHA, GL.GL_ONE, GL.GL_ONE_MINUS_SRC_ALPHA)
        else:
            GL.glDisable(GL.GL_BLEND)
        self.set_uniforms(prog, U)
        self.bind_samplers(prog)
        GL.glMatrixMode(GL.GL_PROJECTION)
        GL.glLoadMatrixf(gl_mat(projection))
        GL.glMatrixMode(GL.GL_MODELVIEW)
        GL.glLoadMatrixf(gl_mat(modelview))
        GL.glActiveTexture(GL.GL_TEXTURE1)
        GL.glMatrixMode(GL.GL_TEXTURE)
        # Minecraft lightmap UV (0..240) -> texture space, like the vanilla texture matrix
        m = np.identity(4)
        m[0, 0] = m[1, 1] = 1.0 / 256.0
        m[0, 3] = m[1, 3] = 8.0 / 256.0
        GL.glLoadMatrixf(gl_mat(m))
        GL.glActiveTexture(GL.GL_TEXTURE0)
        GL.glMatrixMode(GL.GL_TEXTURE)
        GL.glLoadIdentity()
        GL.glMatrixMode(GL.GL_MODELVIEW)
        for mesh in meshes:
            mesh.draw(prog)
        GL.glDisable(GL.GL_BLEND)
        GL.glDisable(GL.GL_CULL_FACE)

    def clear_tex(self, tex, color):
        self.attach([tex])
        GL.glClearColor(*color)
        GL.glClear(GL.GL_COLOR_BUFFER_BIT)

    def copy_depth(self, src, dst, size):
        w, h = size
        GL.glCopyImageSubData(src, GL.GL_TEXTURE_2D, 0, 0, 0, 0, dst, GL.GL_TEXTURE_2D, 0, 0, 0, 0, w, h, 1)

    # -------------------------------------------------------------- frame
    def render(self, scene, solid, translucent, weather=None, extras=None):
        extras = extras or {}
        P = self.programs
        U = scene.uniforms(self)
        timing = {}

        def tick(name, t0):
            GL.glFinish()
            timing[name] = timing.get(name, 0.0) + (time.perf_counter() - t0) * 1000

        t = time.perf_counter()
        for i in range(16):
            if self.clear[i] or self.first_frame:
                c = self.clear_color[i] if self.clear[i] else [0, 0, 0, 0]
                self.clear_tex(self.ctex[i][0], c)
                if self.first_frame:
                    self.clear_tex(self.ctex[i][1], c)
        self.first_frame = False
        tick("clear", t)

        # shadow pass
        t = time.perf_counter()
        sres = self.shadow_res
        self.attach([self.shadowcolor0], self.shadowtex0, (sres, sres))
        GL.glClearColor(1, 1, 1, 1)
        GL.glClearDepth(1.0)
        GL.glClear(GL.GL_COLOR_BUFFER_BIT | GL.GL_DEPTH_BUFFER_BIT)
        if "shadow" in P and scene.has_shadows:
            smv = U["shadowModelView"] @ translate(-np.array(scene.camera_pos))
            self.geometry(P["shadow"], solid, U, smv, U["shadowProjection"], size=(sres, sres),
                          targets=[self.shadowcolor0], depth=self.shadowtex0)
            self.copy_depth(self.shadowtex0, self.shadowtex1, (sres, sres))
            self.geometry(P["shadow"], translucent, U, smv, U["shadowProjection"], size=(sres, sres),
                          targets=[self.shadowcolor0], depth=self.shadowtex0)
        else:
            self.copy_depth(self.shadowtex0, self.shadowtex1, (sres, sres))
        tick("shadow", t)

        t = time.perf_counter()
        if "prepare" in P:
            self.fullscreen(P["prepare"], U)
        tick("prepare", t)

        # opaque gbuffers
        t = time.perf_counter()
        self.attach([], self.depth0)
        GL.glClearDepth(1.0)
        GL.glClear(GL.GL_DEPTH_BUFFER_BIT)
        mv = U["gbufferModelView"] @ translate(-np.array(scene.camera_pos))
        self.geometry(P["gbuffers_terrain"], solid, U, mv, U["gbufferProjection"])
        # Minecraft/Iris: hand geometry uses its own projection with depth compressed by
        # MC_HAND_DEPTH = 0.125 (so hand depth < 0.5625) and a camera-space modelview.
        hand_proj = U["gbufferProjection"].copy()
        hand_proj[2, :] *= 0.125
        eye = np.identity(4)
        prog_for = {"entities": "gbuffers_entities", "beacon": "gbuffers_beaconbeam", "block": "gbuffers_block"}
        for kind, prog in prog_for.items():
            if kind in extras and prog in P:
                Ue = dict(U)
                Ue["entityColor"] = extras.get("entity_color", (0.0, 0.0, 0.0, 0.0))
                self.geometry(P[prog], extras[kind], Ue, mv, U["gbufferProjection"])
        if "damaged" in extras:
            self.geometry(P["gbuffers_damagedblock"], extras["damaged"], U, mv, U["gbufferProjection"], blend=True,
                          blend_func=(GL.GL_DST_COLOR, GL.GL_SRC_COLOR))
        if "eyes" in extras:
            self.geometry(P["gbuffers_spidereyes"], extras["eyes"], U, mv, U["gbufferProjection"], blend=True,
                          blend_func=(GL.GL_ONE, GL.GL_ONE))
        self.copy_depth(self.depth0, self.depth2, (self.w, self.h))  # depthtex2: no hand
        if "hand" in extras:
            self.geometry(P["gbuffers_hand"], extras["hand"], U, eye, hand_proj)
        self.copy_depth(self.depth0, self.depth1, (self.w, self.h))
        tick("gbuffers_terrain", t)

        for name in ("deferred", "deferred1", "deferred2", "deferred3", "deferred4"):
            if name in P:
                t = time.perf_counter()
                self.fullscreen(P[name], U)
                tick(name, t)

        t = time.perf_counter()
        self.geometry(P["gbuffers_water"], translucent, U, mv, U["gbufferProjection"], blend=True, cull=True)
        if weather is not None and "gbuffers_weather" in P:
            self.geometry(P["gbuffers_weather"], [weather], U, mv, U["gbufferProjection"], blend=True)
        if "particles" in extras:
            self.geometry(P["gbuffers_textured"], extras["particles"], U, mv, U["gbufferProjection"], blend=True)
        if "hand_water" in extras:
            self.geometry(P["gbuffers_hand_water"], extras["hand_water"], U, eye, hand_proj, blend=True, cull=True)
        if "lines" in extras:
            self.geometry(P["gbuffers_basic"], extras["lines"], U, mv, U["gbufferProjection"], blend=True)
        tick("gbuffers_water+weather", t)

        for i in [""] + [str(k) for k in range(1, 16)]:
            name = "composite" + i
            if name in P:
                t = time.perf_counter()
                self.fullscreen(P[name], U)
                tick(name, t)
        t = time.perf_counter()
        self.fullscreen(P["final"], U)
        tick("final", t)

        # centre depth for DOF auto-focus (next frame)
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER, self.fbo)
        GL.glFramebufferTexture2D(GL.GL_FRAMEBUFFER, GL.GL_DEPTH_ATTACHMENT, GL.GL_TEXTURE_2D, self.depth0, 0)
        d = GL.glReadPixels(self.w // 2, self.h // 2, 1, 1, GL.GL_DEPTH_COMPONENT, GL.GL_FLOAT)
        scene.center_depth = float(np.frombuffer(d, np.float32)[0])
        for k, v in timing.items():
            self.timings.setdefault(k, []).append(v)
        self.frame += 1
        scene.end_frame(U)

    def read_output(self):
        self.attach([self.out_tex])
        data = GL.glReadPixels(0, 0, self.w, self.h, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE)
        img = np.frombuffer(data, np.uint8).reshape(self.h, self.w, 4)[::-1, :, :3]
        return img.copy()

    def dump_buffer(self, label, n):
        from PIL import Image
        a = self.read_buffer(n)
        os.makedirs(self.dump, exist_ok=True)
        for ch, sl in (("rgb", slice(0, 3)), ("a", slice(3, 4))):
            x = a[..., sl]
            x = np.nan_to_num(x, nan=0.0, posinf=0.0)
            m = np.percentile(np.abs(x), 99.0) + 1e-6
            img = np.clip(x / m, 0, 1) ** (1 / 2.2)
            if img.shape[2] == 1:
                img = np.repeat(img, 3, axis=2)
            Image.fromarray((img * 255).astype(np.uint8)).save(os.path.join(self.dump, f"{label}_{ch}.png"))

    def read_buffer(self, n):
        self.attach([self.ctex[n][0]])
        data = GL.glReadPixels(0, 0, self.w, self.h, GL.GL_RGBA, GL.GL_FLOAT)
        return np.frombuffer(data, np.float32).reshape(self.h, self.w, 4)[::-1].copy()


def re_value(src, name):
    import re
    m = re.search(rf"const\s+\w+\s+{name}\s*=\s*([^;]+);", src)
    return m.group(1).strip()
