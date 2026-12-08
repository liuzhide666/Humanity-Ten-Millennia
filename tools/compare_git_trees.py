"""Check Git source trees across object formats using path, mode and raw blob SHA-256."""

import argparse
import hashlib
import json
import subprocess
from pathlib import Path


def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args])


def manifest(repo, ref):
    records = []
    for entry in git(repo, "ls-tree", "-r", "-z", ref).split(b"\0"):
        if not entry:
            continue
        metadata, name = entry.split(b"\t", 1)
        mode, kind, oid = metadata.decode("ascii").split()
        if kind != "blob":
            raise ValueError(f"non-blob tree entry requires separate migration: {name!r}")
        digest = hashlib.sha256(git(repo, "cat-file", "blob", oid)).hexdigest()
        records.append({"path": name.decode("utf-8"), "mode": mode, "blob_sha256": digest})
    return records


def text(repo, *args):
    return git(repo, *args).decode("ascii").strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--destination", required=True, type=Path)
    parser.add_argument("--ref", required=True, action="append")
    args = parser.parse_args()
    results = []
    for ref in args.ref:
        original = manifest(args.source, ref)
        adopted = manifest(args.destination, ref)
        if original != adopted:
            raise ValueError(f"blob or file mode mismatch for {ref}")
        results.append({"ref": ref, "source_commit": text(args.source, "rev-parse", ref),
                        "destination_commit": text(args.destination, "rev-parse", ref), "files": original})
    print(json.dumps({"source_format": text(args.source, "rev-parse", "--show-object-format"),
                      "destination_format": text(args.destination, "rev-parse", "--show-object-format"),
                      "refs": results}, ensure_ascii=True, indent=2))


if __name__ == "__main__":
    main()
