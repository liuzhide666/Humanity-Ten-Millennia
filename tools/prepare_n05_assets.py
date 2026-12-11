"""Build the original N05-PRE SVG atlas and package the licensed Chinese font subsets."""

import argparse
import hashlib
import json
from pathlib import Path

ICONS = {
    "people": '<circle cx="9" cy="7" r="3"/><path d="M3 20v-2q0-4 6-4t6 4v2m1-15a3 3 0 0 1 0 6m1 3q4 0 4 4v2"/>',
    "grain": '<path d="M12 21V4m0 15C6 19 5 16 5 14c5 0 7 2 7 5Zm0-5c6 0 7-3 7-5-5 0-7 2-7 5Zm0-5C8 9 7 6 7 4c4 0 5 2 5 5Z"/>',
    "granary": '<path d="m3 10 9-6 9 6M5 11v9h14v-9M9 20v-6h6v6M3 20h18"/>',
    "wood": '<path d="m6 8 11-4q4 0 4 4l-10 7M3 15c0-3 2-5 5-5s5 2 5 5-2 5-5 5-5-2-5-5Z"/><circle cx="8" cy="15" r="2"/>',
    "stone": '<path d="m3 17 4-9 6-3 6 5 2 8-7 2-11-3Zm4-9 6 5 6-3m-6 3 1 7"/>',
    "tools": '<path d="m5 20 10-11M4 8l5-5 5 2 6-1-1 6-5 3L4 8Z"/>',
    "forest": '<path d="m9 3 5 8h-3l5 6H2l5-6H4l5-8Zm0 14v4m7-15 5 8h-3l4 5h-5"/>',
    "field": '<path d="m3 13 9-8 9 8-9 8-9-8Zm4-3 10 8m-6-12 9 8m-15 1 9-8"/>',
    "food": '<path d="M3 12h18c0 5-4 8-9 8s-9-3-9-8Zm5-3c0-2 2-3 2-5m4 5c0-2 2-3 2-5"/>',
    "climate": '<path d="M4 16a4 4 0 0 1 3-7 5 5 0 0 1 10 1 3 3 0 1 1 2 6ZM10 19l-1 2m6-2-1 2"/>',
    "labor": '<path d="m3 14 6 5h6l6-5m-18-4 6-5h6l6 5m-15 1 4 3 4-4 4 1"/>',
    "works": '<path d="M4 20h16M6 20V9h12v11M3 9l9-5 9 5M10 20v-5h4v5"/>',
    "knowledge": '<path d="M3 5q5-1 9 3v12q-4-4-9-3Zm18 0q-5-1-9 3v12q4-4 9-3Z"/>',
    "institution": '<path d="M12 3v17m-6 0h12M3 8h18M6 8l-3 6h6l-3-6Zm12 0-3 6h6l-3-6Z"/>',
    "migration": '<path d="M3 7h16m-4-4 4 4-4 4m6 6H5m4-4-4 4 4 4"/>',
    "build": '<path d="M3 20h18M5 16h14v4M7 11h10v5M9 6h6v5"/>',
    "history": '<circle cx="12" cy="12" r="8"/><path d="M12 7v5l4 2m-9 7 1-2"/>',
    "lab": '<path d="M9 3h6m-5 0v7L4 19q-1 2 2 2h12q3 0 2-2l-6-9V3M7 16h10"/>',
    "compass": '<circle cx="12" cy="12" r="8"/><path d="m16 8-2 6-6 2 2-6Z"/>',
    "play": '<path d="m8 4 12 8-12 8Z"/>',
    "pause": '<path d="M8 5v14m8-14v14"/>',
    "step": '<path d="m5 5 10 7-10 7Zm14 0v14"/>',
    "layers": '<path d="m3 9 9-5 9 5-9 5-9-5Zm0 4 9 5 9-5M3 17l9 5 9-5"/>',
    "sound": '<path d="M3 10h4l5-4v12l-5-4H3Zm13-1q5 3 0 6m2-9q7 6 0 12"/>',
    "contrast": '<circle cx="12" cy="12" r="8"/><path fill="currentColor" d="M12 4a8 8 0 0 1 0 16Z"/>',
    "export": '<path d="M12 3v11m-4-4 4 4 4-4M4 15v5h16v-5"/>',
    "alert": '<path d="m12 3 10 17H2Zm0 6v4m0 3v1"/>',
    "info": '<circle cx="12" cy="12" r="8"/><path d="M12 8v1m0 3v5"/>',
    "spring": '<path d="M12 21v-8C5 13 4 8 4 6c6 0 8 4 8 7m0 0c7 0 8-5 8-7-6 0-8 4-8 7"/>',
    "summer": '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l2 2m10 10 2 2m0-14-2 2M7 17l-2 2"/>',
    "autumn": '<path d="M4 17c0-8 8-11 16-13-1 9-4 16-12 16l-4-3Zm0 4L15 9m-7 8v-5m0 5h5"/>',
    "winter": '<path d="M12 3v18M4 7l16 10M4 17 20 7M8 5l4 3 4-3M8 19l4-3 4 3"/>',
    "plus": '<path d="M5 12h14m-7-7v14"/>',
    "minus": '<path d="M5 12h14"/>',
    "focus": '<path d="M8 4H4v4m0 8v4h4m8 0h4v-4m0-8V4h-4"/><circle cx="12" cy="12" r="3"/>',
    "society-0": '<path d="M3 19h18M5 17V9m5 8V9m4 8V9m5 8V9M3 8l9-5 9 5"/>',
    "society-1": '<path d="M7 10h10l-1 10H8Zm4-6h2m-6 6 5-5 5 5m-8 5h6"/>',
    "society-2": '<circle cx="12" cy="7" r="3"/><circle cx="6" cy="16" r="3"/><circle cx="18" cy="16" r="3"/><path d="m8 12 2-3m6 3-2-3m-5 7h6"/>',
    "society-3": '<path d="M4 19v-7l4-4 4 4v7m0 0v-7l4-4 4 4v7M2 19h20"/>',
    "society-4": '<path d="M12 3 21 9v6l-9 6-9-6V9Zm0 0v18M3 9l18 6m0-6L3 15"/>',
}
FONTS = {
    "Sans": "b76b0433203017ca80401b2ee0dd69350349871c4b19d504c34dbdd80541690a",
    "Serif": "5d9c31a059600193c9d7968a998bde886ccdc77e934006ad243b41794c496a7d",
}


def sha(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def put_fonts(root, font_dir, pack):
    from fontTools import subset
    from fontTools.ttLib import TTFont
    code = "".join(file.read_text(encoding="utf-8") for pattern in ("**/*.gd", "data/*.json") for file in root.glob(pattern))
    glyphs = set(range(0x20, 0x7f)) | {ord(c) for c in code if ord(c) > 0x7f}
    for family, expected in FONTS.items():
        original = font_dir / f"Noto{family}CJK-Regular.ttc"
        if sha(original) != expected:
            raise ValueError(f"font digest differs: {original.name}")
        font = TTFont(original, fontNumber=2, recalcTimestamp=False)
        baseline = set(font.getBestCmap())
        needs = glyphs.intersection(baseline)
        options = subset.Options()
        options.layout_features = ["*"]
        options.name_IDs = ["*"]
        builder = subset.Subsetter(options=options)
        builder.populate(unicodes=needs)
        builder.subset(font)
        label = f"HTM Valley {family}"
        for entry in font["name"].names:
            if entry.nameID in (1, 3, 4, 6, 16, 18, 21):
                value = label.replace(" ", "") if entry.nameID == 6 else label
                entry.string = value.encode(entry.getEncoding())
        font.save(pack / "fonts" / f"HTMValley{family}.otf")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project", required=True, type=Path)
    p.add_argument("--font-dir", type=Path)
    args = p.parse_args()
    root = args.project
    pack = root / "assets/packs/neolithic_v01"
    icon_dir = pack / "icons"
    icon_dir.mkdir(parents=True, exist_ok=True)
    for name, paths in ICONS.items():
        svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" color="#ffffff">'
               '<g fill="none" stroke="#ffffff" stroke-width="1.65" stroke-linejoin="round" stroke-linecap="round">'
               f'{paths}</g></svg>\n')
        (icon_dir / f"{name}.svg").write_text(svg, encoding="ascii")
    if args.font_dir:
        put_fonts(root, args.font_dir, pack)
        portable_atlas = {path.stem: path.read_text(encoding="ascii")
                          for path in sorted(icon_dir.glob("*.svg"))}
        (icon_dir / "svg-atlas.json").write_text(
            json.dumps(portable_atlas, ensure_ascii=True) + "\n", encoding="ascii")
    entries = []
    for file in sorted([*pack.rglob("*"), root / "data/map_static.json"]):
        if not file.is_file() or file.name in {"manifest.json", "manifest-build.json"} or file.suffix in {".import", ".uid"}:
            continue
        is_font = file.suffix == ".otf" or "NOTICE" in file.name
        if is_font and file.suffix == ".otf" and not args.font_dir:
            continue
        mode = "24x24 SVG fallbacks and project DPITexture" if file.suffix == ".svg" else "scene resource"
        entries.append({"id": f"neolithic.v01.{file.stem}", "file": file.relative_to(root).as_posix(),
                        "sha256": sha(file), "author": "Noto CJK authors" if is_font else "HTM execution",
                        "source": "https://github.com/notofonts/noto-cjk" if is_font else "Original project asset",
                        "license": "OFL-1.1" if is_font else "HTM project original",
                        "modifications": "SC subset and renamed family" if file.suffix == ".otf" else "as recorded",
                        "render": mode})
    file = "manifest-build.json" if args.font_dir else "manifest.json"
    (pack / file).write_text(json.dumps({"pack": "neolithic.v01", "assets": entries}, indent=2) + "\n", encoding="utf-8")
    print(f"{len(entries)} entries in {file}")


if __name__ == "__main__":
    main()
