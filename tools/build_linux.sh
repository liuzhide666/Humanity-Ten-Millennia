#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  printf 'Usage: %s FIXTURES_DIR NEW_BUILD_DIR\n' "$0" >&2
  exit 2
fi

source_dir=$(cd -- "$(dirname -- "$0")/.." && pwd)
fixtures=$(cd -- "$1" && pwd)
mkdir -- "$2"
out=$(cd -- "$2" && pwd)
: "${HTM_GODOT_CPP:?Set HTM_GODOT_CPP to a godot-cpp 10.0.0-stable checkout}"
: "${HTM_GODOT_MONO:?Set HTM_GODOT_MONO to the Godot 4.7.2 Mono executable}"
cpp_revision=507ed9d840c01a3c5b2a39af8bb4000bfac30bf5
[[ $(git -C "$HTM_GODOT_CPP" rev-parse HEAD) == "$cpp_revision" ]]
git -C "$HTM_GODOT_CPP" diff --quiet HEAD --
[[ $(rustc --version) == 'rustc 1.100.1 '* ]]
[[ $("$HTM_GODOT_MONO" --version) == 4.7.2.stable.mono.* ]]
[[ $(godot --version) == 4.7.2.stable.official.* ]]
[[ $(cd "$source_dir/csharp" && dotnet --version) == 10.0.404 ]]
scons=${HTM_SCONS:-scons}
cxx=${CXX:-c++}
jobs=${HTM_BUILD_JOBS:-3}
target_dir=${CARGO_TARGET_DIR:-"$out/rust-target"}

mkdir "$out/cpp" "$out/rust" "$out/csharp" "$out/godot"
"$cxx" -std=c++20 -O3 -DNDEBUG -fno-fast-math -ffp-contract=off -Wall -Wextra -Werror \
  "$source_dir/cpp/probe.cpp" "$source_dir/cpp/cli.cpp" -o "$out/cpp/civ-probe"
cargo build --manifest-path "$source_dir/rust/Cargo.toml" --release --locked --target-dir "$target_dir" -j "$jobs"
cp "$target_dir/release/civ-probe" "$out/rust/civ-probe"
for profile in --release ''; do
  cargo build --manifest-path "$source_dir/rust-bridge/Cargo.toml" ${profile:+"$profile"} --locked --target-dir "$target_dir" -j "$jobs"
done
(cd "$source_dir/csharp" && dotnet restore Cli/CivProbe.Cli.csproj --locked-mode && \
  dotnet build Cli/CivProbe.Cli.csproj --configuration Release --no-restore --output "$out/csharp")

for lane in rust cpp csharp rust-strict; do
  project="$out/godot/$lane"
  mkdir -p "$project/fixtures" "$project/bin" "$project/.godot"
  cp "$source_dir/godot/"* "$project/"
  cp "$fixtures/"*.probe "$project/fixtures/"
done

write_extension() {
  local path="$1" entry="$2" library="$3"
  cat > "$path/bridge.gdextension" <<EOF
[configuration]
entry_symbol = "$entry"
compatibility_minimum = "4.7"
reloadable = false

[libraries]
linux.x86_64 = "res://bin/$library"
EOF
  # Asset-free prototype: Godot's editor normally writes this index during import.
  printf 'res://bridge.gdextension\n' > "$path/.godot/extension_list.cfg"
}

for pair in rust:release rust-strict:debug; do
  lane=${pair%%:*}
  profile=${pair##*:}
  cp "$target_dir/$profile/libciv_probe_gdext.so" "$out/godot/$lane/bin/"
  write_extension "$out/godot/$lane" gdext_rust_init libciv_probe_gdext.so
done

(cd "$HTM_GODOT_CPP" && "$scons" platform=linux arch=x86_64 target=template_release api_version=4.7 \
  build_profile="$source_dir/cpp/godot-profile.json" -j "$jobs")
"$cxx" -std=c++20 -O3 -DNDEBUG -fno-fast-math -ffp-contract=off -fPIC -shared \
  -isystem "$HTM_GODOT_CPP/include" -isystem "$HTM_GODOT_CPP/gen/include" \
  "$source_dir/cpp/probe.cpp" "$source_dir/cpp/gdextension.cpp" \
  "$HTM_GODOT_CPP/bin/libgodot-cpp.linux.template_release.x86_64.a" -o "$out/godot/cpp/bin/civ_probe_cpp.so"
write_extension "$out/godot/cpp" htm_cpp_init civ_probe_cpp.so

project="$out/godot/csharp"
mkdir "$out/godot/Core"
cp "$source_dir/csharp/Core/"{*.cs,*.csproj,packages.lock.json} "$out/godot/Core/"
cp "$source_dir/csharp/Godot/"{*.cs,*.csproj,packages.lock.json} "$project/"
cp "$source_dir/csharp/global.json" "$project/"
sdk_packages=$(dirname -- "$HTM_GODOT_MONO")/GodotSharp/Tools/nupkgs
python3 - "$sdk_packages" "$project/NuGet.Config" <<'PY'
import sys
import xml.etree.ElementTree as ET

root = ET.Element('configuration')
sources = ET.SubElement(root, 'packageSources')
ET.SubElement(sources, 'clear')
ET.SubElement(sources, 'add', key='Godot bundled', value=sys.argv[1])
ET.ElementTree(root).write(sys.argv[2], encoding='utf-8', xml_declaration=True)
PY
(cd "$project" && dotnet restore HtmProbeGodot.csproj -p:Configuration=Release --locked-mode && \
  dotnet build HtmProbeGodot.csproj --configuration Release --no-restore)
# Opening an unexported Godot scene loads the Debug assembly directory.
# For this comparison, run the actual Release bytes via that loader location.
assembly="$project/.godot/mono/temp/bin"
mkdir "$assembly/Debug"
cp -a "$assembly/Release/." "$assembly/Debug/"
cmp "$assembly/Release/HtmProbeGodot.dll" "$assembly/Debug/HtmProbeGodot.dll"
