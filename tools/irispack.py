#!/usr/bin/env python3
"""
Minimal emulation of how Iris prepares shaderpack sources, used by the test tools:
  - resolves #include "/abs/path" relative to the shaders/ folder (recursively)
  - applies option values (#define NAME VALUE, boolean //#define NAME, const options)
  - parses profiles from shaders.properties
  - extracts RENDERTARGETS / DRAWBUFFERS, colortex formats, clear flags and mipmap flags
"""
import os
import re

SHADERS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders")

INCLUDE_RE = re.compile(r'^\s*#include\s+"([^"]+)"\s*$', re.M)


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def expand_includes(src, base_dir, stack=()):
    def repl(m):
        inc = m.group(1)
        path = os.path.normpath(os.path.join(SHADERS, inc.lstrip("/")) if inc.startswith("/")
                                else os.path.join(base_dir, inc))
        if path in stack:
            raise RuntimeError(f"recursive include {path}")
        return expand_includes(read(path), os.path.dirname(path), stack + (path,))
    return INCLUDE_RE.sub(repl, src)


def apply_options(src, options):
    """options: dict name -> value (bool for toggles, str for values)."""
    for name, value in options.items():
        if isinstance(value, bool):
            if value:
                src = re.sub(rf"^(\s*)//\s*#define\s+{name}\b", r"\1#define " + name, src, flags=re.M)
            else:
                src = re.sub(rf"^(\s*)#define\s+{name}\b", r"\1//#define " + name, src, flags=re.M)
        else:
            src = re.sub(rf"^(\s*#define\s+{name}\s+)(\S+)", lambda m: m.group(1) + str(value), src, flags=re.M)
            src = re.sub(rf"^(\s*const\s+\w+\s+{name}\s*=\s*)([^;]+);",
                         lambda m: m.group(1) + str(value) + ";", src, flags=re.M)
    return src


def parse_properties():
    props = {}
    for line in read(os.path.join(SHADERS, "shaders.properties")).splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        props[k.strip()] = v.strip()
    return props


def profile_options(profile):
    props = parse_properties()
    opts = {}
    for tok in props[f"profile.{profile}"].split():
        if tok.startswith("!"):
            opts[tok[1:]] = False
        elif "=" in tok or ":" in tok:
            k, v = re.split("[=:]", tok, 1)
            opts[k] = v
        else:
            opts[tok] = True
    return opts


IRIS_MACROS = """#define MC_VERSION 12111
#define MC_GL_VERSION 330
#define MC_GLSL_VERSION 330
#define IS_IRIS
#define IRIS_VERSION 11000
#define MC_GL_RENDERER_LLVMPIPE
"""


def load_program(folder, name, stage_ext, options):
    path = os.path.join(SHADERS, folder, f"{name}.{stage_ext}") if folder else os.path.join(SHADERS, f"{name}.{stage_ext}")
    if not os.path.exists(path):
        return None
    src = expand_includes(read(path), os.path.dirname(path))
    src = apply_options(src, options)
    # inject Iris macros right after #version
    lines = src.split("\n", 1)
    return lines[0] + "\n" + IRIS_MACROS + lines[1]


def render_targets(src):
    m = re.search(r"/\*\s*RENDERTARGETS:\s*([\d,\s]+)\*/", src)
    if m:
        return [int(x) for x in m.group(1).replace(" ", "").split(",") if x]
    m = re.search(r"/\*\s*DRAWBUFFERS:\s*(\d+)\s*\*/", src)
    if m:
        return [int(c) for c in m.group(1)]
    return [0]


def buffer_settings(all_sources):
    text = "\n".join(all_sources)
    fmt = {int(n): f for n, f in re.findall(r"const\s+int\s+colortex(\d+)Format\s*=\s*(\w+)\s*;", text)}
    clear = {int(n): v == "true" for n, v in re.findall(r"const\s+bool\s+colortex(\d+)Clear\s*=\s*(\w+)\s*;", text)}
    color = {}
    for n, v in re.findall(r"const\s+vec4\s+colortex(\d+)ClearColor\s*=\s*vec4\(([^)]*)\)\s*;", text):
        color[int(n)] = [float(x) for x in v.split(",")]
    return fmt, clear, color


def mipmapped(src):
    return [int(n) for n, v in re.findall(r"const\s+bool\s+colortex(\d+)MipmapEnabled\s*=\s*(\w+)\s*;", src) if v == "true"]


def program_names(folder=""):
    d = os.path.join(SHADERS, folder) if folder else SHADERS
    return sorted({f[:-4] for f in os.listdir(d) if f.endswith(".fsh")})
