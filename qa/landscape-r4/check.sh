#!/usr/bin/env bash
# Linux x86_64. Run from a clean QA checkout containing the matching R4 tree.
set -euo pipefail
: "${GODOT:=godot}"
qa="$(cd "$(dirname "$0")" && pwd)"
cd "$qa/../.."
(cd godot-pre/assets/packs/shanhe && sha256sum -c SHA256SUMS.txt)
cargo build --locked --release -p civ-gdext
d="$(mktemp -d)"
trap 'rm -rf -- "$d"' EXIT
export XDG_DATA_HOME="$d/profile" XDG_CONFIG_HOME="$d/config" XDG_CACHE_HOME="$d/cache" HTM_ISOLATED_QA=1
git archive HEAD godot-pre | tar -x -C "$d"
p="$d/godot-pre"
cp "${CARGO_TARGET_DIR:-target}/release/libciv_gdext.so" "$p/bin/"
cp "$qa/atlas_probe.gd" "$p/qa/"
cp "$qa/session_probe.gd" "$p/qa/"
mkdir -p "$p/.godot"
printf '%s\n' res://science.gdextension >"$p/.godot/extension_list.cfg"
run() {
  local log="$1"; shift
  "$GODOT" --headless --path "$p" "$@" >"$d/$log" 2>&1 || { cat "$d/$log"; return 1; }
  if grep -E 'ERROR:|FAIL |instances were leaked' "$d/$log"; then return 1; fi
}
run import --import
run capture --script res://qa/front_render.gd --check-only
run probe --script res://qa/atlas_probe.gd
cat "$d/probe"
grep -q 'checks=6524 failures=0' "$d/probe"
run live --script res://qa/session_probe.gd
cat "$d/live"
grep -q "hover quarters=16 quality cycles=24 failures=0" "$d/live"
for window in 1366x768 1440x900 1920x1080 2560x1440 3840x2160; do
  export HTM_TEST_SIZE="$window" XDG_DATA_HOME="$d/$window.profile"
  run "$window" --script res://qa/front_check.gd -- --native
  grep 'LAYOUT' "$d/$window"
  grep -q 'failures=0' "$d/$window"
  test "$(grep -c '^PASS ' "$d/$window")" = 81
done
if test -n "${QA_LOG_DIR:-}"; then
  mkdir "$QA_LOG_DIR"
  cp "$d/probe" "$d/live" "$QA_LOG_DIR/"
  for file in "$d"/[1-3]*x[0-9]*; do
    if test -f "$file"; then cp "$file" "$QA_LOG_DIR/layout-${file##*/}.txt"; fi
  done
fi
