"""Verify the compiled-workspace dependency boundary for the native engine."""

import json
import subprocess


def main():
    command = ["cargo", "metadata", "--format-version", "1", "--no-deps", "--locked", "--offline"]
    result = subprocess.run(command, capture_output=True, encoding="utf-8")
    if result.returncode:
        print(result.stderr, end="")
        return result.returncode
    metadata = json.loads(result.stdout)
    members = set(metadata["workspace_members"])
    crates = {entry["name"]: entry for entry in metadata["packages"] if entry["id"] in members}
    expected = {
        "civ-protocol": set(),
        "civ-math": set(),
        "civ-core": {"civ-protocol", "civ-math"},
        "civ-gameplay-proto": {"civ-core", "civ-protocol"},
        "civ-storage": {"civ-protocol"},
        "civ-lab": {"civ-core", "civ-protocol"},
        "civ-headless": {"civ-core", "civ-protocol", "civ-storage", "civ-lab"},
        "civ-gdext": {"civ-core", "civ-gameplay-proto", "civ-protocol", "civ-storage"},
    }
    assert crates.keys() == expected.keys(), sorted(crates)
    for name, package in sorted(crates.items()):
        dependencies = {d["name"] for d in package["dependencies"] if d["kind"] != "dev"}
        local = {d["name"] for d in package["dependencies"] if d.get("path") and d["kind"] != "dev"}
        assert local == expected[name], (name, local)
        if name in {"civ-protocol", "civ-core", "civ-gameplay-proto"}:
            assert not {"godot", "rusqlite", "zstd", "civ-probe"} & dependencies, (name, dependencies)
        if name != "civ-gdext":
            assert not {"godot", "godot-core", "godot-ffi"} & dependencies, (name, dependencies)
        else:
            assert not {"rusqlite", "zstd", "zstd-sys"} & dependencies, (name, dependencies)
        print(name, "->", ", ".join(sorted(local)) or "no project dependencies")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
