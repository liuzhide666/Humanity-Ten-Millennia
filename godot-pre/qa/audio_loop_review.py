#!/usr/bin/env python3
"""Check real Godot decoder captures, create a listening reel, and verify master/asset links."""
import argparse
import csv
import hashlib
import json
import re
import subprocess
from pathlib import Path

import numpy as np
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parents[1]/"assets"/"packs"
SR = 44100
PAD = round(SR*.65)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_csv(path, rows):
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=rows[0].keys())
        w.writeheader()
        w.writerows(rows)


def assets(dest):
    old = ROOT / "valley_012"
    new = ROOT / "river_a04"
    legacy = json.loads((old/"audio_manifest.json").read_text())
    additions = json.loads((new/"audio"/"manifest.json").read_text())
    index = []
    for folder, track in ([(old,t) for t in legacy["tracks"]] + [(new,t) for t in additions["tracks"]]):
        file = folder/"audio"/track["file"]
        sha = digest(file)
        assert sha == track["sha256"], file
        source = folder/("audio_src/compose_valley_audio.py" if folder == old else "compose_river.py")
        if track.get("midi_source"):
            assert (old/"audio_src"/"masters"/track["midi_source"]).exists()
        data = subprocess.run(["ffmpeg","-nostats","-i",file,"-af","ebur128=peak=true","-f","null","-"],
                              check=True,capture_output=True,text=True).stderr
        lufs = float(re.findall(r"I:\s*([-\d.]+)\s*LUFS",data)[-1])
        true_peak = float(re.findall(r"Peak:\s*([-\d.]+)\s*dBFS",data)[-1])
        assert true_peak < -1, file
        index.append(dict(file=str(file.relative_to(ROOT)), sha256=sha, lufs=lufs, true_peak_dbtp=true_peak,
                          source=str(source.relative_to(ROOT)), source_sha256=digest(source),
                          midi=track.get("midi_source",""), master_recipe_output=file.stem+".wav",
                          marks="recipe; WAV not shipped", credits=("valley_012/audio_manifest.json (CC0-1.0)" if folder==old else "river_a04/CREDITS.md")))
        print(file.stem, lufs, "LUFS", true_peak, "dBTP")
    write_csv(dest/"assets.csv",index)
    return [Path(i["file"]).stem for i in index if not Path(i["file"]).stem.startswith("sfx_")]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("captures",type=Path)
    parser.add_argument("output",type=Path)
    args = parser.parse_args()
    args.output.mkdir(exist_ok=True,parents=True)
    loops = assets(args.output)
    rows, reel = [], []
    for key in loops:
        for i in range(1,4):
            path = args.captures/(key+"_"+str(i)+".f32")
            x = np.fromfile(path,dtype="<f4").reshape(-1,2)
            assert x.shape == (2*PAD,2) and np.isfinite(x).all()
            # Examine ±5 ms, allowing for the decoder's resampling latency.
            dx = np.abs(np.diff(x,axis=0)).max(axis=1)
            first = PAD-1-220
            last = PAD+220
            peak_at = first + np.argmax(dx[first:last])
            background = np.concatenate([dx[:first],dx[last:]])
            p999 = np.quantile(background,.999)
            ratio = dx[peak_at] / p999
            flagged = bool(ratio>1.5 or np.abs(x).max() >= 1)
            rows.append(dict(track=key,wrap=i,nominal_reel_second=round(1.5*len(rows)+.65,2),
                             max_step_offset_ms=round(float(peak_at-PAD+1)/SR*1000,4),
                             max_step=round(float(dx[peak_at]),7),outside_p999=round(float(p999),7),
                             ratio=round(float(ratio),5),peak=round(float(np.abs(x).max()),5),flagged=flagged,
                             raw_capture_sha256=digest(path)))
            # Taper the outer edges of listening excerpts only. Leave the entire seam untouched.
            taper = np.sin(np.linspace(0,np.pi/2,441))[:,None]**2
            x[:441]*=taper
            x[-441:]*=taper[::-1]
            reel.extend([x,np.zeros((SR//5,2))])
    write_csv(args.output/"seams.csv",rows)
    wavfile.write(args.output/"seams.wav",SR,np.rint(np.concatenate(reel)*32767).clip(-32768,32767).astype("<i2"))
    flagged = [r for r in rows if r["flagged"]]
    print(len(loops),"loops",len(rows),"wraps",len(flagged),"flagged; max ratio",max(r["ratio"] for r in rows))
    if flagged:
        raise SystemExit(str(flagged))


if __name__ == "__main__":
    main()
