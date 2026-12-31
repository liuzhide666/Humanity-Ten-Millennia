"""Compare projected anchors with the actual nearest-sampled RG8 LUT."""
import json
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parents[1]/"godot-pre/assets/packs/china_map"
meta = json.loads((root/"china_216_meta.json").read_text(encoding="utf8"))
with Image.open(root/"province_id_rg8.png") as img:
    assert img.size == (4096,2048)
    wrong = []
    for n in meta["nodes"]:
        r,g,_ = img.getpixel((int(n["u"]*img.width), int(n["v"]*img.height)))
        if r + 256*g != n["id"]:
            wrong.append((n["id"], r + 256*g))
    print(f"anchors={len(meta['nodes'])} mismatches={len(wrong)} examples={wrong[:6]}")
    assert len(meta["nodes"]) == 216 and not wrong
    ids = {r + 256*g for _,(r,g,_) in img.getcolors(65536)}
    assert ids == {0} | {n["id"] for n in meta["nodes"]}
