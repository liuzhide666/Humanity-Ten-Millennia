#!/usr/bin/env bash
# Reproducible candidate stage from a named, clean source tree. No writes in the original project.
set -euo pipefail
: "${HTM_GODOT:?Godot 4.7.2 editor required}"
root=$(git rev-parse --show-toplevel)
out=${1:?new absolute output directory}
[[ "$out" = /* && ! -e "$out" && "$out" != *..* ]] || { echo "Use a fresh absolute output"; exit 2; }
linux_bin=${2:?directory with four release binaries}
win_bin=${3:-}
editor="$HTM_GODOT"
mkdir -p "$out"/{source,linux,logs}
git -C "$root" archive HEAD godot-pre | tar -x -C "$out/source"
src="$out/source/godot-pre"
mkdir -p "$src"/{bin,.godot}
echo res://science.gdextension > "$src/.godot/extension_list.cfg"
cp "$linux_bin/libciv_gdext.so" "$src/bin/"
cp "$linux_bin/civ-proto-sim" "$src/"
if [[ -n "$win_bin" ]];then
 mkdir "$out/windows"
 cp "$win_bin/civ_gdext.dll" "$src/bin/"
fi
run(){
 local name=$1;shift
 timeout 270 "$editor" --headless --path "$src" "$@" > "$out/logs/$name.log" 2>&1 || { tail -32 "$out/logs/$name.log"; exit 4; }
 if grep -E 'SCRIPT ERROR:|^ERROR:|ObjectDB instances were leaked|^FAIL ' "$out/logs/$name.log"; then exit 5;fi
}
run import --import
for probe in wire_probe council_full docket_probe chapter_probe landscape_probe proto_interaction audio_probe playtest;do
 if [[ -e "$src/qa/$probe.gd" ]];then run "$probe" --script "res://qa/$probe.gd";fi
done
if [[ -e "$src/qa/chapter_archive.gd" ]];then
 HTM_ISOLATED_QA=1 XDG_DATA_HOME="$out/archive-proof" run chapter_archive --script res://qa/chapter_archive.gd
fi
if [[ "$(uname -s)" = Linux && -e "$src/qa/chapter_rootlink.gd" ]];then
 HTM_ISOLATED_QA=1 XDG_DATA_HOME="$out/rootlink-proof" run chapter_rootlink --script res://qa/chapter_rootlink.gd
fi
run linux --export-release "Linux Desktop" "$out/linux/Humanity"
cp "$linux_bin"/{civ-proto-sim,civ-headless,civ-vault} "$out/linux/"
test -s "$out/linux/libciv_gdext.so"
if [[ -n "$win_bin" ]];then
 run windows --export-release "Windows Desktop" "$out/windows/Humanity.exe"
 cp "$win_bin"/{civ-proto-sim.exe,civ-headless.exe,civ-vault.exe} "$out/windows/"
 test -s "$out/windows/civ_gdext.dll"
fi
git -C "$root" log -1 --format='%H %T' > "$out/logs/source-identity.txt"
export XDG_DATA_HOME="$out/isolated-data"
timeout 185 "$out/linux/Humanity" --headless --audio-driver Dummy -- --htm-qa-export > "$out/logs/linux-package.log" 2>&1 || { head -25 "$out/logs/linux-package.log"; exit 7; }
if grep -E 'SCRIPT ERROR:|^ERROR:|ObjectDB instances were leaked' "$out/logs/linux-package.log";then exit 8;fi
grep -F '"pass":true' "$out/logs/linux-package.log"
