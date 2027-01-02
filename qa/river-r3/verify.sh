#!/usr/bin/env bash
# Run from a checkout at the R3 QA commit. Never read or write player records.
set -eu
: "${GODOT:=godot}"
proof="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$proof/../.." && pwd)"
cd "$root"
cargo build --locked --release -p civ-gdext
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export HTM_ISOLATED_QA=1
export XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
cp -R godot-pre "$tmp/game"
cp "${CARGO_TARGET_DIR:-target}/release/libciv_gdext.so" "$tmp/game/bin/"
mkdir -p "$tmp/game/.godot"
printf '%s\n' 'res://science.gdextension' > "$tmp/game/.godot/extension_list.cfg"
cp "$proof"/*.gd "$tmp/game/qa/"
"$GODOT" --headless --import --path "$tmp/game" >"$tmp/import.log" 2>&1 || { cat "$tmp/import.log"; exit 1; }
for probe in compare3 find_route stress3 relief_play; do
  for trial in 1 2; do
    out="$tmp/$probe.$trial"
    XDG_DATA_HOME="$tmp/data-$trial" "$GODOT" --headless --path "$tmp/game" --script "res://qa/$probe.gd" >"$out" 2>&1 || { cat "$out"; exit 1; }
    if grep -E 'ERROR:|FAIL ' "$out"; then exit 1; fi
  done
  diff -u "$tmp/$probe.1" "$tmp/$probe.2"
  cat "$tmp/$probe.1"
done
