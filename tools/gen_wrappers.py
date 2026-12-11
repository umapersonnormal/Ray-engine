#!/usr/bin/env python3
"""
Generates the thin program files (.vsh/.fsh) that Iris loads. Every program is a wrapper that
sets the stage (VERTEX/FRAGMENT), the dimension and the program variant, then includes the real
implementation from shaders/program/. One set is written for the overworld (shaders/), one for
the Nether (shaders/world-1/) and one for the End (shaders/world1/).

Usage: python3 tools/gen_wrappers.py
"""
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "shaders")

# program name -> (implementation file, [extra defines])
PROGRAMS = {
    "shadow":                   ("shadow.glsl", []),
    "prepare":                  ("prepare.glsl", []),
    "gbuffers_basic":           ("gbuffers_forward.glsl", ["BASIC"]),
    "gbuffers_textured":        ("gbuffers_forward.glsl", ["PARTICLES"]),
    "gbuffers_textured_lit":    ("gbuffers_forward.glsl", ["PARTICLES"]),
    "gbuffers_weather":         ("gbuffers_forward.glsl", ["WEATHER"]),
    "gbuffers_skybasic":        ("gbuffers_misc.glsl", ["DISCARD"]),
    "gbuffers_skytextured":     ("gbuffers_misc.glsl", ["DISCARD"]),
    "gbuffers_clouds":          ("gbuffers_misc.glsl", ["DISCARD"]),
    "gbuffers_damagedblock":    ("gbuffers_misc.glsl", ["ALBEDO_OVERLAY"]),
    "gbuffers_armor_glint":     ("gbuffers_misc.glsl", ["ALBEDO_OVERLAY"]),
    "gbuffers_spidereyes":      ("gbuffers_misc.glsl", ["EMISSIVE_OVERLAY"]),
    "gbuffers_terrain":         ("gbuffers_solid.glsl", ["TERRAIN"]),
    "gbuffers_block":           ("gbuffers_solid.glsl", ["BLOCK_ENTITIES"]),
    "gbuffers_beaconbeam":      ("gbuffers_solid.glsl", ["BEACON"]),
    "gbuffers_entities":        ("gbuffers_solid.glsl", ["ENTITIES"]),
    "gbuffers_entities_glowing":("gbuffers_solid.glsl", ["ENTITIES"]),
    "gbuffers_hand":            ("gbuffers_solid.glsl", ["HAND"]),
    "gbuffers_water":           ("gbuffers_translucent.glsl", []),
    "gbuffers_hand_water":      ("gbuffers_translucent.glsl", ["HAND"]),
    "deferred":                 ("deferred.glsl", []),
    "deferred1":                ("deferred1.glsl", []),
    "deferred2":                ("deferred2.glsl", []),
    "composite":                ("composite.glsl", []),
    "composite1":               ("composite1.glsl", []),
    "composite2":               ("composite2.glsl", []),
    "composite3":               ("composite3.glsl", []),
    "composite4":               ("bloom_blur.glsl", ["BLUR_HORIZONTAL"]),
    "composite5":               ("bloom_blur.glsl", []),
    "composite6":               ("composite6.glsl", []),
    "final":                    ("final.glsl", []),
}

DIMENSIONS = {"": "OVERWORLD", "world-1": "NETHER", "world1": "END"}

HEADER = "#version 330 compatibility\n"


def main():
    count = 0
    for folder, dim in DIMENSIONS.items():
        out_dir = os.path.join(ROOT, folder) if folder else ROOT
        os.makedirs(out_dir, exist_ok=True)
        for name, (impl, defines) in PROGRAMS.items():
            for stage, ext in (("VERTEX", "vsh"), ("FRAGMENT", "fsh")):
                lines = [HEADER.rstrip("\n"), f"#define {stage}", f"#define {dim}"]
                lines += [f"#define {d}" for d in defines]
                lines.append(f'#include "/program/{impl}"')
                path = os.path.join(out_dir, f"{name}.{ext}")
                with open(path, "w", newline="\n") as fh:
                    fh.write("\n".join(lines) + "\n")
                count += 1
    print(f"wrote {count} program files")


if __name__ == "__main__":
    main()
