#!/usr/bin/env python3
"""Compare shipped assets, isolated regeneration and decoded cyclic joins. Not an ear test."""
from __future__ import annotations
import argparse, hashlib, json, subprocess, sys
from pathlib import Path
import numpy as np

def digest(b):
    return hashlib.sha256(b).hexdigest()

def decode(path):
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path),
                                   "-ar", "44100", "-ac", "2", "-f", "f32le", "-"])
    data = np.frombuffer(raw, dtype="<f4").reshape((-1, 2)).astype(np.float64)
    if not np.isfinite(data).all():
        raise ValueError("invalid samples")
    return data, digest(raw)

def seam(data):
    # Compare the real wrap between final and first frames against independently sampled
    # non-wrapping 100ms neighborhoods, per stereo channel (not the global song peak).
    n = 4410
    parts = [data[-n:], data[:n]]
    d1 = np.concatenate([np.diff(part, axis=0) for part in parts])
    d2 = np.concatenate([np.diff(part, n=2, axis=0) for part in parts])
    join = np.concatenate([data[-2:], data[:2]])
    step = np.abs(join[2] - join[1])
    bend = np.abs(np.diff(join, n=2, axis=0)).max(axis=0)
    rms_delta = np.abs(np.sqrt(np.mean(parts[0]**2, axis=0))-np.sqrt(np.mean(parts[1]**2, axis=0)))
    p1, p2 = np.quantile(np.abs(d1),.999,axis=0),np.quantile(np.abs(d2),.999,axis=0)
    # An engineering screen only. Absolute floor -60 dBFS prevents an all-silent false alarm.
    passed = np.all(step <= np.maximum(.001, p1*1.5)) and np.all(bend <= np.maximum(.001, p2*1.5))
    return {"wrap_step":step.tolist(), "neighbors_step_p999":p1.tolist(),
            "wrap_curvature":bend.tolist(), "neighbors_curvature_p999":p2.tolist(),
            "100ms_rms_difference":rms_delta.tolist(), "transient_screen":bool(passed)}

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--regenerated", type=Path)
    ap.add_argument("--out", type=Path, required=True)
    a = ap.parse_args()
    base = Path(__file__).resolve().parents[1]/"godot-pre/assets/packs/valley_012"
    checks = []
    for name, entries, where in (("manifest","assets","models"),("audio_manifest","tracks","audio")):
        for spec in json.loads((base/(name+".json")).read_text(encoding="utf-8"))[entries]:
            source = base/where/spec["file"]
            data = source.read_bytes()
            assert digest(data) == spec["sha256"] and len(data)==spec["bytes"], source
            row = {"file":source.name, "sha256":digest(data), "bytes":len(data), "category":spec["category"]}
            if entries=="tracks":
                x, ph = decode(source)
                row.update(decoded_f32_sha256=ph, frames=len(x), rate=44100, peak=float(np.abs(x).max()))
                if spec["category"].endswith("_loop"):
                    row.update(seam(x))
                if a.regenerated:
                    y, py = decode(a.regenerated/where/source.name)
                    assert py == ph and np.array_equal(x,y), source
                    row["regenerated_pcm_matches"] = True
                    master = (a.regenerated/"audio_src/masters"/spec["wav_master"])
                    row["reconstructed_master_sha256"] = digest(master.read_bytes())
                    if spec.get("midi_source"):
                        original = base/"audio_src/masters"/spec["midi_source"]
                        assert original.read_bytes() == (master.parent/original.name).read_bytes()
                        row["regenerated_midi_matches"]=True
                        row["midi_sha256"]=digest(original.read_bytes())
            checks.append(row)
    loops = [x for x in checks if "transient_screen" in x]
    failures = [x["file"] for x in loops if not x["transient_screen"]]
    assert len(checks)==32 and len(loops)==9
    print("VERIFIED files", len(checks), "loops", len(loops), "threshold review", failures)
    a.out.write_text(json.dumps({"human_listening":"PENDING", "test":"100ms local p99.9 x 1.5 or 0.001 peak floor; decoded stereo boundary step and curvature", "files":checks}, indent=2)+"\n", encoding="utf-8")
    return 1 if failures else 0
if __name__ == "__main__":
    sys.exit(main())
