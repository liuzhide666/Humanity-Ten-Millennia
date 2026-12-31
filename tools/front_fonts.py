"""Subset the project's pinned Noto CJK SC faces for the campaign UI, or check coverage."""
import argparse
import json
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from prepare_n05_assets import FONTS, sha

ROOT = Path(__file__).resolve().parents[1] / "godot-pre"


def inventory():
    text = "".join(p.read_text(encoding="utf-8") for p in (ROOT / "front").glob("*.gd"))
    text += (ROOT / "view/china_map_view.gd").read_text(encoding="utf-8")
    meta = json.loads((ROOT / "assets/packs/china_map/china_216_meta.json").read_text(encoding="utf8"))
    text += "".join(n["name_zh"] + n["region_zh"] for n in meta["nodes"])
    text += "".join(p["name_zh"] for p in meta["initial_polities"])
    text += "确定取消关闭确认是是否返回读取保存"
    return {ord(c) for c in text if ord(c) > 127} | set(range(32,127))


def build(source, family, needed, output):
    original = source / f"Noto{family}CJK-Regular.ttc"
    if sha(original) != FONTS[family]:
        raise ValueError(f"Unexpected source for {family}")
    font = TTFont(original, fontNumber=2, recalcTimestamp=False)
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    builder = subset.Subsetter(options=options)
    builder.populate(unicodes=needed)
    builder.subset(font)
    label = "HTM Shanhe " + family
    for entry in font["name"].names:
        if entry.nameID in (1, 3, 4, 6, 16, 18, 21):
            value = label.replace(" ", "") if entry.nameID == 6 else label
            entry.string = value.encode(entry.getEncoding())
    font.save(output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, help="Rebuild from both Noto CJK Regular TTC files")
    args = parser.parse_args()
    required = inventory()
    for name in FONTS:
        target = ROOT / "front" / f"HTMShanhe{name}.otf"
        old = ROOT / "assets/packs/neolithic_v01/fonts" / f"HTMValley{name}.otf"
        legacy = set(TTFont(old).getBestCmap())
        if args.source:
            build(args.source, name, required | legacy, target)
        missing = required - set(TTFont(target).getBestCmap())
        print(f"{name}: required={len(required)} previous_missing={len(required-legacy)} missing={len(missing)}")
        if missing:
            raise ValueError("Missing " + "".join(map(chr, sorted(missing))))
