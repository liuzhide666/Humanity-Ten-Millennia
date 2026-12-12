"""Check exact scientific isolation and derive nearest-rank frame statistics."""
import json
import math
import re
import sys
from pathlib import Path

def stats(values):
    x=sorted(values)
    assert len(x)>=30
    return {"samples":len(x), "max":x[-1], **{f"p{p}":x[math.ceil(p*len(x)/100)-1] for p in (50,95,99)}}

def main(path):
    summary={}
    same=None
    for label in ("before","after"):
        for size in (1920,2560,3840):
            data=json.loads((path/label/f"{size}.json").read_text())
            assert data["audit"]["hashes"]["H_snapshot"]=="862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb"
            same = same or data["audit"]
            assert data["audit"]==same
            assert set(data["samples"])=={"stationary","camera","quarter","fast","mode","panels"}
            assert data["samples"]["quarter"]["end"]>0 and data["samples"]["mode"]["start"]>=1000
            name=f"{label}/{size}"
            record={k:v for k,v in data.items() if k!="samples"}
            record["peak_rss_KiB"]=int(re.search(r"peak_rss_KiB (\d+) exit 0",(path/label/f"{size}.log").read_text()).group(1))
            record["scenarios"]={k:{"ms":stats(v["intervals"]), "draw_calls":stats(v["draws"]),
                                    "handler_us":stats(v["handler_us"]),"start":v["start"],"end":v["end"],"received":v["received"]}
                                 for k,v in data["samples"].items()}
            print(name,record["root"],[f'{k}={v["ms"]["p95"]}' for k,v in record["scenarios"].items()])
            summary[name]=record
    (path/"summary.json").write_text(json.dumps(summary,indent=2)+"\n")
if __name__=="__main__":
    main(Path(sys.argv[1]))
