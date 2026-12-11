#!/usr/bin/env python3
"""
Renders the 12 required test scenarios through the real shaderpack with an emulated Iris
pipeline on Mesa (llvmpipe), and measures temporal stability and relative cost.

Usage:
  xvfb-run -a -s "-screen 0 1920x1080x24" python3 tools/harness/run_tests.py \
      --profile HIGH --width 960 --height 540 --frames 24 --out test-results/HIGH [--scenes 01,03]

Outputs one PNG per scene plus report.json (per-pass timings, flicker metric, NaN checks).
"""
import argparse
import json
import os
import sys
import time

import glfw
import numpy as np
from OpenGL import GL
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import irispack  # noqa: E402
import world as W  # noqa: E402
from pipeline import Mesh, Pipeline  # noqa: E402
from scene import scenes, weather_mesh  # noqa: E402


def context():
    if not glfw.init():
        raise SystemExit("glfw init failed")
    glfw.window_hint(glfw.VISIBLE, glfw.FALSE)
    glfw.window_hint(glfw.CONTEXT_VERSION_MAJOR, 4)
    glfw.window_hint(glfw.CONTEXT_VERSION_MINOR, 5)
    glfw.window_hint(glfw.OPENGL_PROFILE, glfw.OPENGL_COMPAT_PROFILE)
    win = glfw.create_window(64, 64, "harness", None, None)
    glfw.make_context_current(win)
    return win


def load_world(cache):
    if os.path.exists(cache):
        d = np.load(cache, allow_pickle=True)
        return d["world"], d["sky"], d["block"], d["info"].item(), d["solid"].item(), d["trans"].item()
    t = time.time()
    world, h, info = W.generate_world()
    sky, block = W.compute_light(world)
    mesh = W.build_mesh(world, sky, block)
    info = {k: v for k, v in info.items() if k != "trees"}
    np.savez(cache, world=world, sky=sky, block=block, info=np.array(info, dtype=object),
             solid=np.array(mesh["solid"], dtype=object), trans=np.array(mesh["translucent"], dtype=object))
    print(f"world generated in {time.time() - t:.1f}s: {len(mesh['solid']['pos']) // 3} solid tris, "
          f"{len(mesh['translucent']['pos']) // 3} translucent tris")
    return world, sky, block, info, mesh["solid"], mesh["translucent"]


def sort_translucent(arr, cam):
    """Back-to-front sort of translucent triangles (Minecraft sorts translucent quads)."""
    tri = arr["pos"].reshape(-1, 3, 3).mean(axis=1)
    order = np.argsort(-np.linalg.norm(tri - cam, axis=1))
    idx = (order[:, None] * 3 + np.arange(3)[None]).reshape(-1)
    return {k: v[idx] for k, v in arr.items()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile", default="HIGH")
    ap.add_argument("--width", type=int, default=960)
    ap.add_argument("--height", type=int, default=540)
    ap.add_argument("--frames", type=int, default=24)
    ap.add_argument("--out", default="test-results")
    ap.add_argument("--scenes", default="")
    ap.add_argument("--dump", action="store_true")
    ap.add_argument("--append", action="store_true", help="merge into an existing report.json")
    ap.add_argument("--dimension", default="", help="'' (overworld), world-1 (nether), world1 (end)")
    ap.add_argument("--set", default="", help="extra options NAME=VALUE,NAME2,!NAME3")
    args = ap.parse_args()

    context()
    opts = irispack.profile_options(args.profile)
    for tok in filter(None, args.set.split(",")):
        if tok.startswith("!"):
            opts[tok[1:]] = False
        elif "=" in tok:
            k, v = tok.split("=", 1)
            opts[k] = v
        else:
            opts[tok] = True
    os.makedirs(args.out, exist_ok=True)
    cache = os.path.join(os.environ.get("HARNESS_CACHE", "/tmp"), "reality_world.npz")
    world, sky, block, info, solid, trans = load_world(cache)
    atlas = W.make_atlas()
    pipe = Pipeline(args.width, args.height, opts, folder=args.dimension, atlas=atlas)
    print(f"[{args.profile}] {len(pipe.programs)} programs compiled in {pipe.compile_time:.1f}s; "
          f"shadow map {pipe.shadow_res}^2, distance {pipe.shadow_dist}")
    solid_mesh = Mesh(solid)
    wanted = [s.strip() for s in args.scenes.split(",") if s.strip()]
    report = {"profile": args.profile, "resolution": [args.width, args.height], "frames": args.frames,
              "renderer": GL.glGetString(GL.GL_RENDERER).decode(), "scenes": {}}
    for sc in scenes(info, world):
        if wanted and not any(sc.name.startswith(w) for w in wanted):
            continue
        sc.set_world(world, sky, block)
        sc.has_shadows = args.dimension == ""
        pipe.first_frame = True
        pipe.timings = {}
        trans_mesh = Mesh(sort_translucent(trans, sc.camera_pos))
        weather = Mesh(weather_mesh(sc.camera_pos, 0.0, "snow" if sc.snow else "rain")) if sc.rain > 0 else None
        extras = None
        if sc.extras:
            import extras as X
            ex = X.build(info, world, sc.camera_pos, sc.target, sc.eye[0] // 16, sc.eye[1] // 16)
            ex["entity_color"] = sc.entity_color
            extras = ex
        frames = []
        t0 = time.time()
        for f in range(args.frames):
            pipe.dump = os.path.join(args.out, "dump_" + sc.name) if (args.dump and f == args.frames - 1) else None
            pipe.render(sc, [solid_mesh], [trans_mesh], weather, extras)
            if f >= args.frames - 6:
                frames.append(pipe.read_output().astype(np.float32))
        elapsed = time.time() - t0
        img = frames[-1].astype(np.uint8)
        Image.fromarray(img).save(os.path.join(args.out, f"{sc.name}.png"))
        hdr = pipe.read_buffer(5)
        nan = int(np.isnan(hdr).sum() + np.isinf(hdr).sum())
        diffs = [float(np.abs(frames[i + 1] - frames[i]).mean()) for i in range(len(frames) - 1)]
        p99 = [float(np.percentile(np.abs(frames[i + 1] - frames[i]).max(axis=2), 99.5)) for i in range(len(frames) - 1)]
        timings = {k: float(np.median(v[2:] if len(v) > 4 else v)) for k, v in pipe.timings.items()}
        report["scenes"][sc.name] = {
            "description": sc.desc, "seconds_total": elapsed, "nan_or_inf_texels": nan,
            "mean_luma": float(img.mean()), "flicker_mean_abs_diff_8bit": float(np.mean(diffs)),
            "flicker_p99_5_8bit": float(np.mean(p99)), "pass_ms_llvmpipe": timings,
        }
        print(f"  {sc.name}: {elapsed:.1f}s, mean {img.mean():.1f}, flicker {np.mean(diffs):.2f}, NaN/Inf {nan}")
        sys.stdout.flush()
    path = os.path.join(args.out, "report.json")
    if args.append and os.path.exists(path):
        old = json.load(open(path))
        old["scenes"].update(report["scenes"])
        report = old
    with open(path, "w") as fh:
        json.dump(report, fh, indent=2)


if __name__ == "__main__":
    main()
