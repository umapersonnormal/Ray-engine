#!/usr/bin/env python3
"""
Builds dist/RealityEngine-<version>.zip, ready to drop into .minecraft/shaderpacks/.
Iris recognises a zip whose root contains the "shaders/" folder.

Usage: python3 tools/build_zip.py [version]
"""
import os
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
VERSION = sys.argv[1] if len(sys.argv) > 1 else "v1.0.0"
EXTRA = ["README.md", "LICENSE", "CREDITS.md"]


def main():
    out_dir = os.path.join(ROOT, "dist")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, f"RealityEngine-{VERSION}.zip")
    count = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for base, _, files in os.walk(os.path.join(ROOT, "shaders")):
            for f in sorted(files):
                full = os.path.join(base, f)
                rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
                z.write(full, rel)
                count += 1
        for f in EXTRA:
            if os.path.exists(os.path.join(ROOT, f)):
                z.write(os.path.join(ROOT, f), f)
                count += 1
    with zipfile.ZipFile(out) as z:
        names = z.namelist()
        assert "shaders/shaders.properties" in names, "shaders.properties missing at shaders/"
        assert "shaders/final.fsh" in names and "shaders/gbuffers_terrain.vsh" in names
        assert "shaders/world-1/final.fsh" in names and "shaders/world1/final.fsh" in names
    print(f"wrote {out} ({count} files, {os.path.getsize(out) / 1024:.0f} KiB)")


if __name__ == "__main__":
    main()
