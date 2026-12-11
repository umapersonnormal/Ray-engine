#!/usr/bin/env python3
"""
Static validation of the shaderpack metadata (no GPU needed):
  - every option used by a profile exists and its value is one of the option's allowed values
  - every option/screen referenced in shaders.properties exists
  - every option has a name in both lang files; every lang key refers to something real
  - default option values equal the HIGH profile (so Iris shows the HIGH preset on first load)
  - block.properties ids are inside the range decoded by the shaders
  - every program has both stages in all dimension folders and the RENDERTARGETS used are declared formats
Exit code 0 = OK.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import irispack  # noqa: E402

S = irispack.SHADERS
errors = []


def options():
    src = irispack.read(os.path.join(S, "lib", "settings.glsl"))
    opts = {}
    for m in re.finditer(r"^[ \t]*(//)?[ \t]*#define[ \t]+(\w+)(?:[ \t]+([^\s/]+))?[ \t]*(?://[ \t]*\[([^\]]*)\])?", src, re.M):
        commented, name, value, allowed = m.groups()
        if name == "SETTINGS_GLSL":
            continue
        if value is None:
            opts[name] = {"type": "bool", "default": commented is None}
        else:
            opts[name] = {"type": "value", "default": value, "allowed": allowed.split() if allowed else None}
    for m in re.finditer(r"^[ \t]*const[ \t]+\w+[ \t]+(\w+)[ \t]*=[ \t]*([^;]+);[ \t]*//[ \t]*\[([^\]]*)\]", src, re.M):
        opts[m.group(1)] = {"type": "value", "default": m.group(2).strip(), "allowed": m.group(3).split()}
    return opts


def main():
    opts = options()
    props = irispack.parse_properties()
    # profiles
    for prof in ("PERFORMANCE", "HIGH", "ULTRA"):
        for k, v in irispack.profile_options(prof).items():
            if k not in opts:
                errors.append(f"profile {prof}: unknown option {k}")
            elif isinstance(v, bool):
                if opts[k]["type"] != "bool":
                    errors.append(f"profile {prof}: {k} is not a toggle")
            elif opts[k].get("allowed") and v not in opts[k]["allowed"]:
                errors.append(f"profile {prof}: {k}={v} not in {opts[k]['allowed']}")
    # defaults == HIGH
    for k, v in irispack.profile_options("HIGH").items():
        d = opts.get(k, {}).get("default")
        if isinstance(v, bool):
            if d != v:
                errors.append(f"default of {k} ({d}) differs from HIGH ({v})")
        elif d != v:
            errors.append(f"default of {k} ({d}) differs from HIGH ({v})")
    # screens / sliders
    screens = {k[7:] for k in props if k.startswith("screen.") and k != "screen.columns"}
    for key in [k for k in props if k == "screen" or (k.startswith("screen.") and k != "screen.columns")]:
        for tok in props[key].split():
            if tok in ("<profile>", "<empty>", "*"):
                continue
            if tok.startswith("["):
                if tok[1:-1] not in screens:
                    errors.append(f"{key}: unknown screen {tok}")
            elif tok not in opts:
                errors.append(f"{key}: unknown option {tok}")
    for tok in props.get("sliders", "").split():
        if tok not in opts:
            errors.append(f"sliders: unknown option {tok}")
        elif opts[tok]["type"] != "value":
            errors.append(f"sliders: {tok} is a toggle")
    in_screens = set()
    for key in [k for k in props if k.startswith("screen")]:
        in_screens.update(props[key].split())
    for k in opts:
        if k not in in_screens:
            errors.append(f"option {k} is not reachable from any screen")
    # lang
    for lang in ("en_us", "pt_br"):
        keys = {}
        for line in irispack.read(os.path.join(S, "lang", f"{lang}.lang")).splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                keys[k] = v
        for k in opts:
            if f"option.{k}" not in keys:
                errors.append(f"{lang}: missing option.{k}")
        for s in screens:
            if f"screen.{s}" not in keys:
                errors.append(f"{lang}: missing screen.{s}")
        for k in keys:
            if k.startswith("option.") and k.split(".")[1] not in opts:
                errors.append(f"{lang}: stale key {k}")
    # block ids
    for line in irispack.read(os.path.join(S, "block.properties")).splitlines():
        m = re.match(r"block\.(\d+)=", line)
        if m and not (10000 <= int(m.group(1)) < 10256):
            errors.append(f"block id {m.group(1)} outside 10000..10255")
    # programs
    fmt, _, _ = irispack.buffer_settings([irispack.read(os.path.join(S, "lib", "buffers.glsl"))])
    for folder in ("", "world-1", "world1"):
        d = os.path.join(S, folder)
        names = {f.rsplit(".", 1)[0] for f in os.listdir(d) if f.endswith((".vsh", ".fsh"))}
        for n in names:
            for ext in ("vsh", "fsh"):
                if not os.path.exists(os.path.join(d, f"{n}.{ext}")):
                    errors.append(f"{folder or 'root'}: {n}.{ext} missing")
            src = irispack.load_program(folder, n, "fsh", {})
            # Iris reads RENDERTARGETS/DRAWBUFFERS from the program text: exactly one per program
            nrt = len(re.findall(r"/\*\s*(RENDERTARGETS|DRAWBUFFERS)\s*:", src))
            if nrt != 1 and n != "final":
                errors.append(f"{folder or 'root'}/{n}: {nrt} RENDERTARGETS/DRAWBUFFERS directives (need exactly 1)")
            if n.startswith(("composite", "deferred", "prepare")):
                for t in irispack.render_targets(src):
                    if t not in fmt:
                        errors.append(f"{n}: writes colortex{t} without a declared format")
    for e in errors:
        print("ERROR:", e)
    print(f"{len(opts)} options, {len(screens)} screens checked: {'OK' if not errors else str(len(errors)) + ' errors'}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
