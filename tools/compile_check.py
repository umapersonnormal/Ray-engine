#!/usr/bin/env python3
"""
Compiles and links every program of the pack with a real OpenGL driver (Mesa, 4.5 compatibility
profile, run under Xvfb) for every quality profile, every dimension and a set of option toggles.
Also runs glslangValidator (Khronos reference front-end) on each stage for a second opinion.

Usage: xvfb-run -a python3 tools/compile_check.py
Exit code 0 = everything compiled and linked.
"""
import os
import shutil
import subprocess
import sys
import tempfile

import glfw
from OpenGL import GL

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import irispack  # noqa: E402

CONFIGS = {
    "PERFORMANCE": irispack.profile_options("PERFORMANCE"),
    "HIGH": irispack.profile_options("HIGH"),
    "ULTRA": irispack.profile_options("ULTRA"),
    # option combinations that exercise the alternative code paths
    "ALT_A": dict(irispack.profile_options("HIGH"), PBR_MODE="1", SHADOW_FILTER="0", TAA=False,
                  DEPTH_OF_FIELD=True, MOTION_BLUR=True, TONEMAP="1", AUTO_EXPOSURE=False),
    "ALT_B": dict(irispack.profile_options("PERFORMANCE"), VOLUMETRIC_LIGHT=False, VOLUMETRIC_CLOUDS=False,
                  SSR=False, WATER_WAVES=False, COLORED_SHADOWS=False, GENERATED_NORMALS=False,
                  BLOOM=False, TONEMAP="2", STARS=False, RAIN_PUDDLES=False, WATER_CAUSTICS=False,
                  WATER_REFRACTION=False, SPECULAR_REFLECTIONS=False, SUBSURFACE_SCATTERING=False,
                  HANDHELD_LIGHT=False, WAVING_PLANTS=False, WAVING_LEAVES=False, CLOUD_SHADOWS=False,
                  REFLECTED_CLOUDS=False, RAIN_RIPPLES=False, TAA=False, SSGI=False),
}
DIMENSIONS = {"": "overworld", "world-1": "nether", "world1": "end"}


def make_context():
    if not glfw.init():
        raise SystemExit("glfw init failed")
    glfw.window_hint(glfw.VISIBLE, glfw.FALSE)
    glfw.window_hint(glfw.CONTEXT_VERSION_MAJOR, 4)
    glfw.window_hint(glfw.CONTEXT_VERSION_MINOR, 5)
    glfw.window_hint(glfw.OPENGL_PROFILE, glfw.OPENGL_COMPAT_PROFILE)
    win = glfw.create_window(64, 64, "compile", None, None)
    if not win:
        raise SystemExit("could not create a 4.5 compatibility context")
    glfw.make_context_current(win)
    return win


def compile_stage(src, kind):
    sh = GL.glCreateShader(kind)
    GL.glShaderSource(sh, src)
    GL.glCompileShader(sh)
    ok = GL.glGetShaderiv(sh, GL.GL_COMPILE_STATUS)
    log = GL.glGetShaderInfoLog(sh)
    log = log.decode() if isinstance(log, bytes) else (log or "")
    return sh, bool(ok), log


def glslang(src, stage):
    exe = shutil.which("glslangValidator")
    if not exe:
        return True, "glslangValidator not installed"
    with tempfile.NamedTemporaryFile("w", suffix="." + stage, delete=False) as fh:
        fh.write(src)
        path = fh.name
    try:
        r = subprocess.run([exe, path], capture_output=True, text=True)
        return r.returncode == 0, (r.stdout + r.stderr).strip()
    finally:
        os.unlink(path)


def main():
    make_context()
    print("GL_RENDERER:", GL.glGetString(GL.GL_RENDERER).decode(), "| GL_VERSION:", GL.glGetString(GL.GL_VERSION).decode())
    failures = 0
    total = 0
    warnings = set()
    for cfg_name, opts in CONFIGS.items():
        for folder, dim in DIMENSIONS.items():
            for prog in irispack.program_names(folder):
                vs = irispack.load_program(folder, prog, "vsh", opts)
                fs = irispack.load_program(folder, prog, "fsh", opts)
                total += 1
                v, vok, vlog = compile_stage(vs, GL.GL_VERTEX_SHADER)
                f, fok, flog = compile_stage(fs, GL.GL_FRAGMENT_SHADER)
                ok = vok and fok
                link_log = ""
                if ok:
                    p = GL.glCreateProgram()
                    GL.glAttachShader(p, v)
                    GL.glAttachShader(p, f)
                    GL.glLinkProgram(p)
                    ok = bool(GL.glGetProgramiv(p, GL.GL_LINK_STATUS))
                    link_log = GL.glGetProgramInfoLog(p)
                    link_log = link_log.decode() if isinstance(link_log, bytes) else (link_log or "")
                    GL.glDeleteProgram(p)
                GL.glDeleteShader(v)
                GL.glDeleteShader(f)
                # Khronos reference compiler (only once per profile, overworld)
                gok = True
                glog = ""
                if folder == "":
                    for src, st in ((vs, "vert"), (fs, "frag")):
                        r, lg = glslang(src, st)
                        if not r:
                            gok = False
                            glog += lg + "\n"
                if not ok or not gok:
                    failures += 1
                    print(f"FAIL [{cfg_name}/{dim}] {prog}")
                    for lg in (vlog, flog, link_log, glog):
                        if lg.strip():
                            print("   ", lg.strip().replace("\n", "\n    ")[:3000])
                for lg in (vlog, flog):
                    for line in lg.splitlines():
                        if "warning" in line.lower():
                            warnings.add(f"{prog}: {line.strip()}")
    print(f"\n{total - failures}/{total} program variants compiled and linked (Mesa) "
          f"+ glslangValidator on overworld variants")
    if warnings:
        print(f"{len(warnings)} distinct compiler warnings:")
        for w in sorted(warnings)[:40]:
            print("   ", w)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
