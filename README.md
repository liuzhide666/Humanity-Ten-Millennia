# Humanity: Ten Millennia · N02 原生候选工程

ADR-001-SUPP-01 批准 Godot + Rust 有条件启动 N02。纯计算核心从冻结初态、配置和种子开始，自行执行 S0–S6。[执行端承接回执](docs/governance/ADR-001-SUPP-01-execution-ack.md)。

| 目录 | 用途 |
| --- | --- |
| `cpp/` | GCC C++20 纯核心，Linux CLI 和 godot-cpp 扩展 |
| `rust/`、`rust-bridge/` | 零 Godot 依赖的 Rust 核心、CLI 与 godot-rust GDExtension |
| `csharp/` | .NET 10 纯核心、CLI 和 Godot 托管桥接 |
| `godot/` | 共享场景、原生控件与年龄分布渲染 |
| `crates/civ-protocol` | 冻结模型身份、工作负载、快照及输入命令 |
| `crates/civ-core` | 季度计算、随机流及世界运行时 |
| `crates/civ-headless` | 独立科学计算、无画面复验和基准 CLI |
| `crates/civ-gdext`、`godot-client` | Godot 主线程桥及原生交互工程 |
| `crates/civ-storage`、`crates/civ-lab` | 候选 SQLite/Zstd 基准事务及确定性基准分支调度。产品存档、恢复及实验功能留在相应阶段验收。 |
| `tests/`、`tools/` | 独立 oracle、对照测试、锁定构建、图形与过程采样 |

## 全季度候选

`civ-headless` 使用冻结 QA1 初始快照和 MODEL V2.5.1 配置，自行派生 BLAKE2b 种子、初始化 PCG64、抽样 Normal、向量 Binomial、Poisson，并生成 Hamilton 平局键。S2 与 S5 仍按冻结顺序进行全局核算。原始时间步长为 0.25 年。并行只用于独立阶段或互相隔离的世界。

使用 Rust 1.100.1 和 Cargo.lock。安装已锁定的依赖需要首次取得 crate。Python 对照需要 CPython 3.11.2、NumPy 2.1.3、C 编译器及独立恢复的 QA1 工作树。

```sh
cargo test --locked --workspace
cargo test --locked --release --workspace
cargo build --locked --release --workspace

bin=./target/release/civ-headless
work=/path/to/bench-workloads/bench-02.json
"$bin" --trace "$work" native-trace
"$bin" --bench BENCH-02 --settlements 6 --quarters 2000 --worlds 1 --threads 1 --workload "$work"
python -B tools/compare_quarters.py --qa1 /path/to/qa1-source --workload "$work" --native native-trace --output compare-quarter
python -B tools/compare_random_v1.py --binary "$bin" --out compare-rng
python -B tools/measure_native_matrix.py --binary "$bin" \
  --harness /path/to/qa-h1/03_tools/bench_runner.py \
  --fixtures /path/to/bench-workloads --oracle /path/to/bench-oracles/summary.json \
  --out matrix --threads 1 4
```

复制 `godot-client` 至新工作目录，在 `bin/` 放入 `libciv_gdext.so`。在 `cases/` 放入原始 `bench-02.json` 和 `bench-03-n1024.json`，目标名称分别为 `bench-02.dat` 和 `bench-03-n1024.dat`。使用 Godot 4.7.2 导入工程并运行。无画面验证使用 `godot --headless --path PROJECT -- --capture RESULT.json`。图形采样使用 `tools/sample_science_gui.py` 在本机 X11 环境记录实际按钮交互。

Windows 正式生效门禁要求 Windows x64 的 MSVC 工具链，并使用同版官方 Godot x64 Release 模板。在具备 SDK 的 Windows 环境，用上述 cargo 构建命令加上 `--target x86_64-pc-windows-msvc`。在 Godot 测量副本的 `bin/` 放入构建出的 `civ_gdext.dll`，再用 `--export-release "Windows Desktop" OUTPUT.exe`。保留导出到同目录的 EXE、PCK 和 DLL。历史 GNU 交叉构建见 N01-C 归档。当前原型的 SQLite/Zstd 事务用于负载测量，正式 SAVE V2 恢复协议在 N04 实施。

## N01 初始有限探针

初始探针样例包含冻结注册表年龄队列或明确的工程边界态。探针从冻结 Python 接收死亡、出生和 Hamilton 平局键，原生计算开放末槽、人口账本和宽整数 Hamilton 配额。三个候选都从已派生的 128 位熵计算 SeedSequence、PCG64 与小均值泊松。全季度候选的专用 CLI 接收工作负载协议，不读取这些探针答案。

`tools/reference_workloads.py` 为正式矩阵起草九份内容寻址工作负载。BENCH-03 使用带确定性变化的合成聚落、稳定 ID 和两组偏移连边。图用于工程资料，冻结模型的迁移仍按 S5 单目标执行。BENCH-04 各世界由共同初态独立恢复，实验分支可在 q0、q500、q1000 关闭既有的世界级储备参数。原始配置和干预方案随输入记录。这些是 N01 工作负载候选设计，等待与独立验收端会签。

## 有限探针构建与运行

实测工具链为 GCC 14.2.0、Rust 1.100.1、.NET SDK 10.0.404、.NET Runtime 10.0.15、SCons 4.10.1 与标准／Mono Godot 4.7.2。Rust 桥使用 `godot=0.5.6` 和 `api-4-7`；Cargo.lock 同时固定其依赖。C++ 使用干净的 godot-cpp `10.0.0-stable`（`507ed9d840c01a3c5b2a39af8bb4000bfac30bf5`），版本和 API 字段分开检查。C# 以 Godot Mono ZIP 随附本地 NuGet 源构建，三个 `packages.lock.json` 都已记录。未导出的 Godot 编辑运行器从 `Debug` 装载目录查找程序集，构建脚本在测量副本中放置并逐字节核对已经生成的 Release 程序集。

安装上述本地工具后，将标准 `godot`、`rustc`、`cargo` 和 `dotnet` 加入 `PATH`。该脚本接受新输出目录，使用现有锁文件构建，复用已有 Cargo 缓存可通过 `CARGO_TARGET_DIR` 设置。

```sh
export HTM_GODOT_CPP=/path/to/clean/godot-cpp
export HTM_GODOT_MONO=/path/to/Godot_v4.7.2-stable_mono_linux.x86_64
export HTM_SCONS=/path/to/scons
bash tools/build_linux.sh /path/to/evidence/n01-fixtures /path/to/new-build
```

也可以直接测试交付包内已经构建的 x86‑64 Linux 文件。先为 C# 设置其 .NET 10 运行时的 `DOTNET_ROOT`。不需要启动本地服务或访问云端。

```sh
python3 -B tests/check_probe.py --fixtures /path/to/evidence/n01-fixtures \
  --out /path/to/new-results -- /path/to/binaries/cpp/civ-probe
godot --path /path/to/projects/rust
```

Rust 和 C++ Godot 项目使用标准 4.7.2，C# 项目使用同版 Mono。选择样例并点「运行本样例」。无画面测试可用 `--headless --path PROJECT -- --capture OUT --fixture registry-S1`。此参数输出候选内部的探针二进制协议，以便 `cmp` 验证。

重新生成探针 oracle 要求冻结 QA1 源码和 Python 3.11.2／NumPy 2.1.3。

```sh
python -B tools/reference_probe.py --qa1 /path/to/qa1-source --out /path/to/new-fixtures
python -B tools/reference_workloads.py --qa1 /path/to/qa1-source --out /path/to/new-workloads
```

## 探针字节契约

`HTMPROB1` 输入与 `HTMRES01` 输出只用于比较候选。每个字为 little-endian u64。长度上限 39,224 字节，账户字段限于非负 i64，保留 u64 稳定 ID。顺序输入为魔数、熵的低高字、泊松均值的 f64 位型、400 个年龄分桶、400 个死亡抽样值、出生、订单数、供给、每笔订单的 ID／需求／平局摘要高低字。高低字解释为原摘要的 big-endian 数值，以复刻字节字典序。顺序输出为结果魔数、PCG64 初始状态和增量、8 个 raw 值、泊松结果、末状态、400 个更新后年龄分桶、人口总数和原订单顺序的整数配额。完整解析和语义核对后才创建输出文件。测试验证不写现有结果及悬空输出链接。

已有 Linux 有限探针实测。C++ 的 `unsigned __int128` 在 LLVM-MinGW x64 下完成了 Windows 交叉编译，C# 完成了 `win-x64` 自包含候选发布。两条备选的全季度工作量、Windows 运行与正式发行状态以 N01-C 会签材料为准。
