#!/usr/bin/env python3
"""
Collects test-results/<PROFILE>/report.json into docs/TEST_RESULTS.md, writes JPEG screenshots for the
README/docs (docs/screenshots/) and a side-by-side profile comparison sheet.
Usage: python3 tools/harness/make_report.py
"""
import json
import os

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RES = os.path.join(ROOT, "test-results")
PROFILES = ["PERFORMANCE", "HIGH", "ULTRA"]
GEOMETRY = {"shadow", "gbuffers_terrain", "gbuffers_water+weather", "clear"}


def main():
    reports = {}
    for p in PROFILES:
        path = os.path.join(RES, p, "report.json")
        if os.path.exists(path):
            reports[p] = json.load(open(path))
    if not reports:
        raise SystemExit("no reports")
    first = next(iter(reports.values()))
    scenes = list(first["scenes"].keys())
    lines = ["# Resultados dos testes (gerado por `tools/harness/make_report.py`)", "",
             f"Renderizador: `{first['renderer']}` — resolução {first['resolution'][0]}×{first['resolution'][1]}, "
             f"{first['frames']} quadros por cenário (acumulação temporal), câmera estática.", "",
             "* **NaN/Inf**: texels não finitos no buffer HDR final (deve ser 0).",
             "* **Cintilação**: diferença média absoluta (0–255) entre quadros consecutivos já convergidos "
             "(inclui o jitter do TAA e animações reais: vento, ondas, nuvens).",
             "* **Custo de fragmento**: soma das passagens de tela cheia (deferred/composite/final/prepare) em ms no "
             "llvmpipe (CPU). Serve apenas para comparar perfis/passagens entre si; não é FPS de GPU.", ""]
    lines.append("| Cenário | Descrição | " + " | ".join(f"{p}: NaN · cintilação · custo" for p in reports) + " |")
    lines.append("|---|---|" + "---|" * len(reports))
    for s in scenes:
        cells = []
        for p, r in reports.items():
            d = r["scenes"].get(s)
            if not d:
                cells.append("—")
                continue
            frag = sum(v for k, v in d["pass_ms_llvmpipe"].items() if k not in GEOMETRY)
            cells.append(f"{d['nan_or_inf_texels']} · {d['flicker_mean_abs_diff_8bit']:.2f} · {frag:.0f} ms")
        lines.append(f"| `{s}` | {first['scenes'][s]['description']} | " + " | ".join(cells) + " |")
    # per pass average
    lines += ["", "## Custo médio por passagem (ms no llvmpipe, média dos cenários)", ""]
    passes = sorted({k for r in reports.values() for d in r["scenes"].values() for k in d["pass_ms_llvmpipe"]})
    lines.append("| Passagem | " + " | ".join(reports) + " |")
    lines.append("|---|" + "---|" * len(reports))
    for k in passes:
        row = []
        for p, r in reports.items():
            vals = [d["pass_ms_llvmpipe"].get(k, 0.0) for d in r["scenes"].values()]
            row.append(f"{sum(vals) / len(vals):.1f}")
        tag = " *(geometria, CPU)*" if k in GEOMETRY else ""
        lines.append(f"| {k}{tag} | " + " | ".join(row) + " |")
    # other dimensions (same test world rendered with the world-1 / world1 programs)
    dims = [("DIMENSION_world-1", "Nether (world-1)"), ("DIMENSION_world1", "End (world1)")]
    dim_lines = []
    for folder, label in dims:
        path = os.path.join(RES, folder, "report.json")
        if not os.path.exists(path):
            continue
        r = json.load(open(path))
        for s, d in r["scenes"].items():
            dim_lines.append(f"| {label} | `{s}` | {d['nan_or_inf_texels']} | {d['flicker_mean_abs_diff_8bit']:.2f} |")
            png = os.path.join(RES, folder, f"{s}.png")
            if os.path.exists(png):
                tag = "nether" if "-1" in folder else "end"
                os.makedirs(os.path.join(ROOT, "docs", "screenshots"), exist_ok=True)
                Image.open(png).convert("RGB").save(os.path.join(ROOT, "docs", "screenshots", f"{tag}_{s}.jpg"), quality=88)
    if dim_lines:
        lines += ["", "## Dimensões (programas `world-1/` e `world1/`, perfil HIGH)", "",
                  "| Dimensão | Cenário | NaN/Inf | Cintilação |", "|---|---|---|---|"] + dim_lines
    with open(os.path.join(ROOT, "docs", "TEST_RESULTS.md"), "w") as fh:
        fh.write("\n".join(lines) + "\n")

    # screenshots for docs (HIGH if available)
    shots = os.path.join(ROOT, "docs", "screenshots")
    os.makedirs(shots, exist_ok=True)
    src = "HIGH" if "HIGH" in reports else next(iter(reports))
    for s in scenes:
        png = os.path.join(RES, src, f"{s}.png")
        if os.path.exists(png):
            Image.open(png).convert("RGB").save(os.path.join(shots, f"{s}.jpg"), quality=90)
    # profile comparison sheet
    tiles = []
    for s in scenes:
        row = []
        for p in reports:
            png = os.path.join(RES, p, f"{s}.png")
            row.append(Image.open(png).convert("RGB").resize((480, 270)) if os.path.exists(png) else None)
        tiles.append(row)
    sheet = Image.new("RGB", (480 * len(reports), 270 * len(tiles) + 24), (16, 16, 16))
    draw = ImageDraw.Draw(sheet)
    for j, p in enumerate(reports):
        draw.text((480 * j + 8, 6), p, fill=(255, 255, 255))
    for i, row in enumerate(tiles):
        for j, im in enumerate(row):
            if im is not None:
                sheet.paste(im, (480 * j, 24 + 270 * i))
    sheet.save(os.path.join(shots, "profiles_comparison.jpg"), quality=85)
    print("docs/TEST_RESULTS.md and docs/screenshots/ written")


if __name__ == "__main__":
    main()
