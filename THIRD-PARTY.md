# N01 第三方来源与许可

| 组件 | 当前来源与范围 |
| --- | --- |
| NumPy 2.1.3 | SeedSequence、PCG64、Normal、Binomial 与 Poisson 的协议依据。Normal 的 Ziggurat 常量来自原版 `ziggurat_constants.h`。独立 oracle 链接的 NumPy C 库只用于验证。保留 BSD 与 PCG 原许可。 [NumPy 发行源码](https://github.com/numpy/numpy/tree/v2.1.3/numpy/random) |
| PCG64 | PCG 128-bit XSL RR 公式及 NumPy 绑定中的种子字序。版权 Melissa O'Neill、Robert Kern，NumPy 文件列明 Apache-2.0 和追加的 MIT 授权。附录保留原头与版权声明。 [PCG64 源码](https://github.com/numpy/numpy/blob/v2.1.3/numpy/random/src/pcg64/pcg64.h) |
| Godot 4.7.2 | MIT。Windows 候选随附官方 Release 导出模板生成的程序。许可证及上游 COPYRIGHT 清单见 `licenses/`。 [官方版本](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable) |
| godot-cpp 10.0.0 | MIT。C++ 桥链接固定版本静态库，附原许可。 [锁定源码](https://github.com/godotengine/godot-cpp/tree/507ed9d840c01a3c5b2a39af8bb4000bfac30bf5) |
| godot-rust 0.5.6 | MPL-2.0，使用未修改的 crate。可从锁定的 crates.io 版本取相同源代码。精确依赖与校验和见 `Cargo.lock`，新增科学候选许可链见 `licenses/science-dependencies.json`。 [godot-rust](https://crates.io/crates/godot/0.5.6) |
| SQLite、Zstandard | 事务样例经锁定的 `libsqlite3-sys` 与 `zstd-sys` 构建。SQLite 原版 public-domain 声明及 Zstandard 许可证随包。 |
| Rust std、LLVM-MinGW | Rust 1.100.1 与 LLVM-MinGW 20261202 的许可证文本随候选保留。Windows 二进制使用系统 UCRT。 |
| .NET SDK 10.0.404 | .NET 的运行时和 SDK 许可由 Microsoft 发布。对照的 `win-x64` 自包含目录包含 Microsoft.NETCore.App 10.0.15 的运行时。Windows Godot Mono 与托管扩展尚待平台验证。 [官方发行元数据](https://builds.dotnet.microsoft.com/dotnet/release-metadata/10.0/releases.json) |

冻结研究素材通过单独的权威交接包获取。内部原包、源数据库和未清理的第三方文献数据继续维持私有。此包中的测试向量随项目验收流转。

- `civ-math` includes a Rust adaptation of the Sun fdlibm log1p computation. The retained notice and attribution are in [licenses/Sun-fdlibm.txt](licenses/Sun-fdlibm.txt).

- `civ-math` includes Arm `exp` range-reduction data from Optimized Routines v25.01 under the MIT option. [License](licenses/Arm-optimized-routines.txt).

Valley R15 experimental client only. The river_15 pack includes three CC0
Poly Haven textures by Rob Tuytel, four Kenney CC0 UI sounds, and selected
MIT Tabler icons. See godot-pre/assets/packs/river_15/credits.json for the
original URLs, hashes, changes and individual authors. Retain Tabler.txt,
Kenney.txt and credits.json with each experimental distribution.

## V2.0 Custom Audio Slot

Custom music, biome ambience, and event cues placed under
`godot-pre/assets/packs/custom_audio/` are governed by the license and
attribution supplied with each user-provided audio asset listed in
`manifest.json`. Empty or missing slots fall back automatically to the built-in
`valley_012` and `river_a04` packs.


## 山水人家 / V4.1519 R4

Kenney Nature Kit, Creative Commons Zero 1.0. We used the following four meshes from [the CC0 distribution](https://github.com/syuhei176/ai-game-assets/tree/ebfd758dea8db5793c765cc72564efadb36a4ed0/models/environment), with the [distributor's provenance and licensing record](https://github.com/syuhei176/ai-game-assets/blob/ebfd758dea8db5793c765cc72564efadb36a4ed0/README.md). [Creator](https://kenney.nl/assets/nature-kit) · [CC0](https://creativecommons.org/publicdomain/zero/1.0/).

- tree_oak.glb, tree_pine.glb, rock_medium.glb, rock_large.glb. Source meshes preserved at godot-pre/assets/packs/shanhe. For the new scenes the meshes were rescaled, recolored and grouped with project assets.
- Village scenes and their rendered representations use original game models from valley_012 and v3_models. R4 adds procedural thatch, grain plots, vegetation, pottery and woodwork. Run blender -b -t 6 -noaudio --python-exit-code 1 -P tools/sculpt_shanhe.py with Blender 4.3.2. The generator and glTF meshes are the editable source. Lighting noise and exported object ordering may differ between rebuilds.
- Map relief uses project campaign masks plus artistic detail. Run python tools/bake_shanhe_landscape.py with NumPy, Pillow and SciPy. No external terrain service, network fetch or third-party game artwork is required at runtime.
