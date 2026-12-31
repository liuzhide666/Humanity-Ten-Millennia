# 博弈立论报告（辩手 1：工程与性能现实派 / `challenger_systems_realist_1`）
## 《人类万年（Humanity: Ten Millennia）》V3.2 底座加固与 6000 BCE–1 CE 中国封建化演进的对抗性工程审查与硬约束决议

- **交接类型**：Hard（任务完成 — 只读研究与实证压力测试）
- **作者角色**：Debater 1 — Systems & Engineering Realist（工程与性能现实派，`challenger_systems_realist_1`）
- **目标基线**：`origin/feat/river-live`（`734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`，基于 `main` `4d23d1b` v3.0.0 的 9 提交线性演进）+ `HTM_V3.2_River_Compact_Evidence.zip`
- **技术栈真值**：`Rust 1.100.1`（`edition = "2024"`, `resolver = "3"`, `[profile.release] overflow-checks = true`）+ `Godot 4.7.2`（`renderer/rendering_method = "gl_compatibility"`）+ `godot-rust 0.5.6`（`api-4-7`）+ `rusqlite 0.37.0` / `zstd 0.13.3`

---

## 1. Observation（直接观测与实证测量基线）

本报告所有攻防论点均基于对仓库源码（`4d23d1b` 与 `734c0766`）、`HTM_V3.2_River_Compact_Evidence.zip` 原始日志以及只读 Python 实证脚本的直接观测，未做任何仓库写入，亦未轻信上游研究报告的未经测算声明：

1. **离线构建、导出超时与 CI 漏检的真实边界**：
   - 执行 `python3 -B tools/check_module_graph.py`（退出码 `0`）：证实 8 个 Workspace Crate 依赖图被脚本第 26 行 `assert crates.keys() == expected.keys()` 与第 31–36 行硬锁定——`civ-gameplay-proto` 仅允许依赖 `{civ-core, civ-protocol}`，禁止直接引入 `godot/rusqlite/zstd`；`civ-gdext` 禁止直接依赖 `rusqlite/zstd`。
   - 检查 `Cargo.lock` 与仓库根目录：`Cargo.lock` 仅锁定 **72 个 Crate**，且仓库内 **不存在 `.cargo/config.toml` 或本地 vendor 目录**；`civ-gameplay-proto/Cargo.toml` 当前**不包含 `rayon`、`toml`、`ron` 或 `bincode`**。这直接解释了 `HTM_V3.2_River_Compact_Evidence.zip/offline-cargo.log` 的失败原文：`error: no matching package named 'serde' found ... required by package 'civ-protocol'`。
   - 检查 `zip/godot.log` 与 `zip/README.md`：导出二进制直跑脚本在加载 `Initialize godot-rust (API v4.7.stable.official, runtime v4.7.2.stable.official, safeguards balanced)` 后触发 **65 秒超时（exit code 124）**，未获任何脚本通过证据。
   - 检查 `734c0766:tools/river_ci_client.py:55`：`BAD = re.compile(r"^(FAIL |SCRIPT ERROR:|ERROR:)|ObjectDB instances were leaked", re.M)`——**正则根本未拦截 `WARNING:`**，致使 `12 × 7 = 84` 条 OBJ/MTL 环境光警告（`resource_importer_obj.cpp:60`）静默穿透 CI。

2. **P0 持久化、跨季账本与摘要盲区的代码真值**：
   - `crates/civ-storage/src/save_v3.rs`（380 LOC）**已实现 `SaveVaultV3`**（SQLite WAL + `PRAGMA synchronous=FULL` + Zstd 压缩 + 不可变 400 季检查点 + `v3_meta`/`v3_checkpoints`/`v3_pinned_refs` + `PRAGMA user_version=3`），但在全库测试外 **0 调用方**；同时其表结构中**尚缺少 `v3_cmd_log`（检查点间增量命令日志表）**，因此 `delta_quarters_to_replay` 仅能重放无指令空转，尚不足以完整复现含玩家指令的跨季续局。
   - `734c0766:crates/civ-gdext/src/world_bridge.rs:28, 42-95, 376-580`：`HtmWorld.vault_start` 仅持久化旧 6 点 `self.worker`（`SAVE V2`），`self.v2_causal: Option<StrategyWorldV2>` 无任何 `save/load/resume` 桥接接口；`map_orders.gd:30, 50, 613-614, 718-729` 将 32 季 `recent` 账本与 80 条 `audit` 回执全存 GDScript 内存，退出即清零。
   - `734c0766:crates/civ-gameplay-proto/src/causal_world.rs:1755-1875`：`run_ai_quarter(self)`（1757 行）执行于守恒括号 `wealth_before`（1762 行）与 `food_book` 期初 `start`（1798 行）**之前**；叠加 `ai_empires.rs:300-314`（AI 每 12 季向 `peer=1` 运粮 `1_000_000g`）与 `v2_mechanics.rs:379,387-391`（河运损耗 `80 bps = 8,000g`），精确制造了 `phase_gaps.csv` 全部 112 行 `+992,000g` 未归因期初跳变，并使 AI 运损脱离 `grain_err` 守恒审计。
   - `734c0766:crates/civ-gameplay-proto/src/causal_world.rs:2199-2283`：`state_digest()` 仅在 `!works.active.is_empty() || !works.finished.is_empty()` 时才哈希 `works`，且完全遗漏 `food_book`、`last_shipments`、`active_event_id`、`focus`、`law_tiers`、明细 `trade_routes`/`wars` 与空工期下的 `kilns`。
   - **2,000 年历法撕裂**：`crates/civ-protocol/src/v2.rs:11` 写死 `START_YEAR = -8_000`，驱动 `causal_world.rs:2176-2177` 的 `EpochId::from_year(year)`；而 `v3_stage1_catalog.rs:68` 写死 `6000_i64.saturating_sub(years_elapsed)`。同一 `Q=0` 在 UI 显示「公元前 6000 年春」，内核纪元引擎却按公元前 8000 年结算。

3. **实测 GDExtension IPC、整世界 Clone、硬编码膨胀与三层割裂 UI**：
   - 从 `zip/replica-600001.log` 提取真实 Q0 `BASE` 快照测得：`64` 节点 / `6` 政权 / `0` 编年的单次 `causal_snapshot_json` 已达 **48,883 字节**（`nodes` 占 `29,747 B` = `464.8 B/节点`，`polities` 占 `19,778 B` = `3,296.3 B/政权`，`edges` 占 `3,032 B` = `33.3 B/边`）。
   - `734c0766:world_bridge.rs:421, 458` 每次 `v2_causal_step` 与 `v2_causal_command` 均执行**整世界深拷贝 `world.clone()`**（每个 `NodeCausalState` 携带 `age_quarters: [i64; 400]` = `3,200 B`，单节点约 `3,600 B`）；`world_bridge.rs:392-409` 的 `map_order_checks` 每次选点都线性遍历全部 540 条动作生成 JSON 字典。
   - `crates/civ-gameplay-proto/src/v3_s1_group_a..d.rs` 共 **12,479 LOC**（`3,084 + 3,360 + 2,949 + 3,086`），`v3_stage1_catalog.rs:39` 的 `find_stage1_action` 为 `O(N)` 线性扫描；`causal_world.rs:2148, 2157` 硬编码 `self.polities.len() < 12` 政权上限。
   - 宿主 Python 环境实测 `Python 3.12.16`，标准库 `tomllib` 可直接离线解析 TOML（无需引入任何新 Rust Crate）。
   - `734c0766` 客户端存在 **三套叠加割裂 UI + 两套 3D 视图**（共计 `4,065 LOC`）：`preview.tscn -> atlas.gd (1,149 LOC)`、`v2_millennia_desk.gd (~990 LOC, 含 legacy TabContainer)`、`map_orders.gd (849 LOC, 启动即 legacy.hide())`，另加离线 `landscape.gd (619 LOC)` 与孤岛博物馆 `v3_model_gallery.gd (458 LOC)`；且 `v2_continent_map.gd:492-518` 的 `bake_cells()` 在 GDScript 中使用 **`O(N²)` 半平面裁剪**。

4. **实测规模推演（IPC / RAM / VRAM / SSP 最小费用流）**：
   - **世界内存与未改造 JSON 膨胀测算**（Python 实算，基于真实 `replica-600001.log` 字段字节数与 `NodeCausalState` 布局）：

| 规模方案 | `StrategyWorldV2` 单次 Clone 内存 | 未改造单季 JSON 快照 | 未改造 `order_checks` JSON | `bake_cells()` GDScript 迭代次数 |
|---|---:|---:|---:|---:|
| 当前 V3.1（`64N / 6P / 540U`） | `295.5 KB` (`0.29 MB`) | `106.6 KB` | `22.1 KB` | `4,096` |
| **现实派中国基线（`180N / 28P / 2,000U`）** | `921.8 KB` (`0.90 MB`) | `325.1 KB` | `82.0 KB` | `32,400` |
| 中等中国方案（`300N / 48P / 2,260U`） | `1,547.0 KB` (`1.51 MB`) | `533.8 KB` | `92.7 KB` | `90,000` |
| Tech-Miner 上限（`1,000N / 80P / 2,260U`） | **`4,530.6 KB` (`4.42 MB`)** | **`1,240.4 KB` (`1.21 MB`)** | `92.7 KB` | **`1,000,000`** |

   - **确定性整数最小费用最大流（SSP + Johnson 势能）实测扩展曲线**（Python 真实运行 `run_ssp_ops`，按保守 `35×` 折算至 `Rust release`）：

| 节点规模 `N`（源/汇） | 单物资增广次数 `augs` | 单物资堆弹出 `heap_pops` | Python 实测 | 折算 Rust（单物资） | 折算 Rust（10 物资独立求流） |
|---|---:|---:|---:|---:|---:|
| `180`（20 源 / 25 汇） | `43` | `13,519` | `13.48 ms` | **`0.385 ms`** | `3.85 ms` |
| `300`（35 源 / 40 汇） | `91` | `44,848` | `41.96 ms` | `1.199 ms` | `11.99 ms` |
| **`1,000`（100 源 / 120 汇）** | **`312`** | **`492,731`** | `497.22 ms` | **`14.206 ms`** | **`142.06 ms`** |

   - **`gl_compatibility` 显存（VRAM）硬核算**：
     - `8192×4096 RG8` ID 图（无损 `2 B/px`）= **`64.0 MB`**；`8192×4096 R16` 高度图 = **`64.0 MB`**；`4096×2048 RGBA8` 水深流场图 = **`32.0 MB`**；JFA `2048×1024` 双缓冲 `RG16F` + `R8` = **`18.0 MB`**。
     - **`30` 套 2K（`2048×2048`）PBR 材质组**（即使启用 BC7/ETC2 压缩 `1 B/px` + 3 张贴图 Albedo/ORM/RGTC Normal + `1.333×` Mipmaps）= **`479.9 MB` 单独吃光显存预算**！叠加上述地图贴图与帧缓冲/字体/网格（`~80 MB`），总显存高达 **`738 MB`**（超出 `512 MB` 上限 **+44%**）。
     - 对比优化配置：`4096×2048 RG8`（`16 MB`）+ `4096×2048 R16`（`16 MB`）+ `2048×1024 RGBA8` 水深流场（`8 MB`）+ 半分辨率 JFA（`4.5 MB`）+ **`16` 套共享 1K（`1024×1024`）PBR 图集**（`64.0 MB`）+ 网格/UI/FBO（`~90 MB`）= **`~198.5 MB`**，在集成显卡上留有 >55% 安全裕度。

---

## 2. Logic Chain（对抗性工程审查 — Challenge Summary）

**总体风险评估**：**CRITICAL（若未经工程裁剪直接照单采纳 Wave 1 愿望清单，必然在 Tick 延迟、CI 浸泡、显存超爆与架构复杂度四条战线全面崩盘）**

### [CRITICAL] 质疑 1：`1,000+` 节点地图 + `< 1 ms` 多物资最小费用流 + `24,000` 季 CI 浸泡的算力崩盘
- **被挑战假设**：`spec_miner_tech_rendering_1` 声称可支撑 `500–1,200` 个中国郡县，且 `1,000+` 节点 SSP 最小费用流 `< 1.0 ms/季`、全季模拟 `<= 15 ms` P50，同时在 CI 跑 `24,000` 季（6,000 年）无头浸泡（Observation 4）。
- **攻击场景与实证反驳**：
  1. **SSP 复杂度误判**：SSP 算法复杂度为 $O(A \cdot (V+E)\log V)$，其中增广路条数 $A$ 随源汇对数量线性增长。实测 `N=1,000` 平面河道网仅**单物资**即需 `312` 次增广、`492,731` 次堆操作，折算 Rust Release 耗时 **`~14.2 ms`**（超其 `< 1 ms` 宣称 **14 倍**）。一旦计入现实需求的 10–14 种战略物资（粮、木、石、铜、锡、青铜、铁、盐、丝、马等）共享同一渡口运力，**整数多商品最小费用流（Multi-Commodity MCF）属于 NP-Hard 问题**；即便退化为 10 次串行单物资求流，单物流子系统即高达 **`~142 ms/季`**！
  2. **24,000 季浸泡算术穿帮**：即便退一步接受 `spec_miner_tech_rendering_1` 自己的 `15 ms/季` P50 目标，单种子 24,000 季浸泡耗时 **`24,000 × 15 ms = 360 秒 = 6 分钟`**；按 `HTM_V3.2_River_Compact_Evidence.zip` 的 12 种子复核标准串行即 **`72 分钟`**（GitHub Actions 托管 Runner 直接超时），且 `civ-gameplay-proto` 当前连 `rayon` 都未接入。
- **爆炸半径**：大地图后期卡顿、自动快进不可用、CI 回归门禁瘫痪导致回归漏洞长驱直入。
- **工程防线**：将中国战略地图节点硬封顶在 **`180–216` 个核心郡县/河埠节点**（硬红线 `<= 240`），并采用 **两级优先残余运力流（Tier-1 赈粮/漕运/军粮单层 SSP + Tier-2 铜铁盐战略物资产销 SSP + Tier-3 商货按 V3.1 已验证的 Hamilton 最大余数法按渡口残余运力比例分配）**，把 MCF 压入 **`<= 0.8 ms/季`**，单季总 Tick 压入 **`<= 2.5 ms` P50**，从而让 24,000 季单种子浸泡稳定在 **`<= 60 秒`**。

### [CRITICAL] 质疑 2：`gl_compatibility` 下的 8K 贴图自相矛盾与 `738 MB` 显存溢出
- **被挑战假设**：`spec_miner_tech_rendering_1` 第 5A 节架构图写明 `4K/8K RG8 ID Map` + `7-Ring GPU Clipmap` + `5-pass JFA`，叠加 `spec_miner_gamedesign_1` 要求的 `30` 套校准 PBR 材质组（`MATVFX`），同时宣称维持 `gl_compatibility` `<= 512 MB` VRAM 与 `60 FPS`。
- **攻击场景与实证反驳**：
  1. **内部自相矛盾**：`spec_miner_tech_rendering_1` 自己在 Feature #6 承认 `gl_compatibility` 纹理尺寸硬上限为 `<= 4096×4096`（OpenGL ES 3.0 / ANGLE 核显普遍限制），却在架构图里塞入 `8K`（`8192×4096`），会在低配/核显直接黑屏或创建纹理失败。
  2. **显存实测爆表**：现役 `tools/generate_v2_assets.py` 生成的是 2K PBR 贴图；如按 `30` 套 2K PBR 估算，即便开启 BC7/ETC2 压缩与 RGTC 法线，光 PBR 材质就独占 **`479.9 MB`**，加上地图与帧缓冲飙升至 **`738 MB`**（Observation 4），直接击穿 `512 MB` 天花板。
  3. **OpenGL 编译卡顿与管线维护税**：在 `gl_compatibility` 下 Godot 4.7 Ubershader 不生效，同时维护「7 环 GPU Clipmap + 5 趟 JFA 跳洪 + 25 个自定义着色器（`MATVFX`）+ 局部三维河埠」将在启动预热期和视角切换期制造极高的跨驱动（Intel/AMD/Mesa `llvmpipe`）兼容风险。
- **爆炸半径**：核显 OOM/掉帧至 15 FPS、Mesa 软件渲染 CI 截图超时、3D 河埠与大地图视觉割裂。
- **工程防线**：**严禁任何 `> 4096` 纹理**；战略地图锁定 `4096×2048` RG8/R16 + `2048×1024` 水深流场；3D 材质全面收敛为 **`<= 16` 套共享 1K PBR 图集**（总 VRAM 目标 **`<= 320 MB`**，硬红线 **`<= 448 MB`**）；着色器族精简至 **4 个核心主着色器**（`shanshui_terrain`、`china_hydro_water`、`silk_fog_of_war`、`wharf_pbr_matte`），通过 uniform/LUT 切换 6 大流域与时代质感，禁止无节制堆积 25 个独立 `.gdshader`。

### [HIGH] 质疑 3：GDExtension 全量 JSON + 整世界 `clone()` + 12,479 LOC 硬编码宏的扩展死锁
- **被挑战假设**：Wave 1 玩法/历史方案希望在 `StrategyWorldV2` 上叠加 200+ 郡县、40+ 政权、2,260 条升级，且 `spec_miner_gamedesign_1` 提议采用运行时 TOML 注册表。
- **攻击场景与实证反驳**：
  1. **IPC 帧停顿**：按真实 Q0 快照实测（`48.9 KB`）外推，扩至 `300N/48P` 后单季全量 JSON 将达 **`534 KB`**（`1,000N` 更达 `1.21 MB`），每季/每次下令都在主线程 `serde_json::to_string -> GString -> JSON.parse_string`，再叠加上千条目的 `map_order_checks` 逐条校验，单帧主线程卡顿可达 **`15–40 ms`**，直接击穿 `16.6 ms`（60 FPS）红线。
  2. **无意义的整世界拷贝**：`world_bridge.rs:421, 458` 每次下令都深拷贝整个 `StrategyWorldV2`（含 `N × [i64; 400]` 年龄桶！），在 300 节点下每次点按钮拷贝 **`1.55 MB`** 堆内存。实际上 `StrategyWorldV2` 战略层只需 `20` 个 5 年龄段桶（`[i64; 20]` = `160 B`，比 `3,200 B` 缩小 **95%**），而 `civ-core` 的 400 季科学内核保持冻结不动。
  3. **硬编码膨胀与离线构建违约**：延续 `v3_s1_group_a..d.rs`（540 条 = `12,479 LOC`）写 2,260 条将产生 **`~52,000 LOC` 巨型 Rust 源码**，彻底拖垮编译速度与 Clippy；同时 `Cargo.lock` 中并无 `toml`/`ron` Crate，直接给 `civ-gameplay-proto` 加新第三方依赖会立刻加剧 `offline-cargo.log` 的离线构建危机。
  4. **GDScript `O(N²)` 地雷**：`v2_continent_map.gd:492-518` 的 `bake_cells()` 在 300 节点时循环 `90,000` 次，在 1,000 节点时循环 `1,000,000` 次，切图直接卡死。
- **爆炸半径**：编译时间翻倍、点击延迟、离线 CI 无法编译、UI 卡死。
- **工程防线**：用主机自带 `Python 3.12 stdlib tomllib` 编写**构建期数据编译器**（`tools/compile_registry.py`，**零新增 Rust Crate**）：策划用 TOML 编写 2,000+ 条目，构建期自动执行去重/反 AI 味/年代锁静态门禁，编译为紧凑索引 JSON/二进制表嵌入 `civ-gameplay-proto`，运行时 `O(1)` 切片索引；GDExtension 切换为 **Dirty-Node 二进制 `PackedByteArray` 增量桥**，并彻底废除 GDScript `bake_cells()`（改由离线 GIS `RG8` 省份图取代）。

### [HIGH] 质疑 4：2,260 条 Hook 升级与 12 套并发政治/谍战/人物子系统的组合爆炸
- **被挑战假设**：`spec_miner_gamedesign_1` 提出 `G-UNIQ-01`（硬性禁止纯数值条目，要求 1,620 条玩法升级全部带非标量 `hooks`/`RuleTransform`/`unlocks`）并同时上马 `16×5` 法案、10 家学派、6 阶层、无隔离人物池 + Guanxi 关系网、孙子五间、合纵连横、4 阶段政治运动、9 地军阵、王朝循环、黄河改道等。
- **攻击场景与实证反驳**：
  1. **Hook 风暴与确定性灾难**：如果 1,620 条玩法升级各自挂载任意 Rust 回调/脚本 Hook，每季每个节点评估挂钩将退化为 $O(N \times H)$ 触发器风暴，更致命的是**多 Hook 执行顺序耦合**极易破坏 `0g` 守恒与跨平台回放一致性。
  2. **AI 复杂度与测试矩阵失控**：`P = 48` 政权下两两外交/合纵/五间博弈是 $O(P^2) = 2,304$ 对关系；若每个政权再养 20 名带 Guanxi 关系网的人物（`960` 人 -> `460,000` 对潜在人际边），内存与 AI 评估将迅速失控，且 `2,260` 条全手写独立 Rust 单元测试在工程排期上极不现实。
  3. **模块边界冲突**：`spec_miner_tech_rendering_1` 第 4 节提议新建 `crates/civ-feudal-sim`，会直接触发 `tools/check_module_graph.py:26` 断言失败；若未明确纳入模块图治理规范，将破坏仓库最宝贵的编译隔离防线。
- **爆炸半径**：规则互相打架（产生隐蔽刷粮/刷钱漏洞）、AI 决策失灵、守恒断言崩溃、项目烂尾在无穷联调中。
- **工程防线**：**保留 2,000+ 条目总量目标与反注水红线，但用「有限确定性操作符字节码（Bounded Typed Op-Table，<= 48 种正交原子算子）」替代任意脚本 Hook**！所有 1,620 条玩法升级本质是「年代门禁 + 前置 DAG + 互斥组 + 1–3 条有界声明式规则算子/实体解锁 + 二阶代价声明」的参数化组合，所有算子在 7 阶段固定顺序内确定性求值，并按**分期交付里程碑**解锁子系统，严禁在单里程碑内并行硬塞全部 12 套复杂系统；同时人物池实行**硬编制限额（每政权仅核心官僚/将领 3–8 人，无全图数百人 Guanxi 蛛网）**，且新模拟逻辑留在 `civ-gameplay-proto`（或经审批同步更新 `check_module_graph.py` 并将旧 V2 演示代码归档）。

### [HIGH] 质疑 5：`SaveVaultV3` 现状误判、`state_digest()` 盲区与 `godot.log` 退出码 `124` 未闭环
- **被挑战假设**：`spec_miner_tech_rendering_1` 提议另建「Dual-Versioned Atomic `SAVE V2`」，而 `spec_miner_history_1` / `spec_miner_gamedesign_1` 默认底层持久化与 CI 已就绪。
- **攻击场景与实证反驳**：
  1. **重复造轮子风险**：`crates/civ-storage/src/save_v3.rs` 已写好 `SaveVaultV3`（SQLite WAL + Zstd + 400 季不可变检查点 + SHA-256 校验 + 分支锚点），真正缺的是 **(a) 补建 `v3_cmd_log(world_id, quarter, seq, actor, cmd_json, post_digest)` 表记录检查点间的玩家指令**，以及 **(b) 在 `HtmWorld` 接入 `v2_causal_save/load/resume`**。另起炉灶写 `SAVE V2` 只会制造第三套孤儿存档系统。
  2. **假确定性验证**：`causal_world.rs:2199-2283` 的 `state_digest()` 漏掉 `food_book`、`last_shipments`、`active_event_id`、`focus`、`law_tiers` 与空工期 `kilns`，拿旧 `state_digest()` 做「读档一致性验收」会给出**虚假通过（False Green）**！
  3. **导出包验证断链**：`zip/godot.log` 的 65 秒超时（exit 124）证明**当前导出二进制无法像编辑器一样稳定执行无头探针**；不先查清其是因 `extension_list.cfg`/动态库路径/主场景事件循环阻塞所致，所有「导出包验收矩阵」都是空话。
- **爆炸半径**：玩家进度丢失、读档后暗改事件/法律/窑炉状态、发版导出包无法自动验收。
- **工程防线**：将 **`G0` 导出超时与离线构建排障 + `G1` 跨季账本 + `G2` `SaveVaultV3` 增量指令日志与全字段 Canonical `state_digest()`** 设为**阻塞一切新玩法合入的绝对 P0 闸门**。

### [MEDIUM] 质疑 6：6,000 年（24,000 季）跨度下的时钟机制陷阱
- **被挑战假设**：`spec_miner_gamedesign_1` 提议在 Era 0–1 使用「可变时间步长压缩（如数年/十年大步跳跃）」，随后在战国秦汉切回单季步长。
- **攻击场景与实证反驳**：在内核改变单步物理时长（$\Delta t \neq 0.25$ 年）将直接撕裂 `FoodBook` 四季农事（冬休、秋税、春耕）、仓损复利、河道汛期/凌汛与 `SAVE V3` 400 季检查点对齐，制造两套平行物理公式和无穷边界 Bug。
- **工程防线**：**仿真内核永远保持唯一不变的 `0.25 年（1 季）` 确定性步长**！时间跨度体验由上层 **「时代巡航加速（Epoch Cruise Batch，一次推进 4/16/40 季并带危机中断钩子）+ 6 大历史剧本入口（6000 BCE 裴李岗、3300 BCE 良渚/陶寺、1600 BCE 二里头/商、1046 BCE 西周分封、475 BCE 战国变法、221/202 BCE 秦汉大一统）」** 解决，既保证 24,000 季贯通游玩可行，又不破坏单季物理守恒。

---

## 3. Non-Negotiable P0 Engineering Dependency DAG（不可妥协的工程依赖有向无环图）

所有 6000 BCE–1 CE 中国扩展与 2,000+ 升级条目，**必须严格按以下 `G0 -> G7` 有向无环图顺序解锁**；前序门禁未绿，严禁开启后序合入：

```text
[Base: origin/feat/river-live (734c0766)]
        │
        ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ G0: CI、离线构建与导出包基线修复（0 玩法改动）                              │
│  • 建立可控离线构建策略（cargo vendor 锁定或 CI 明确缓存策略，修复 offline-cargo）│
│  • 根治 godot.log 导出包 65s exit 124 超时（独立无头导出探针退出协议）      │
│  • 升级 tools/river_ci_client.py:55 BAD 正则，强制拦截 WARNING:（含 MTL）   │
└───────┬──────────────────────────┬─────────────────────────────────────────┘
        │                          │
        ▼                          ▼
┌───────────────────────────┐  ┌────────────────────────────────────────────┐
│ G1: 历法统一 + 7 阶段账本  │  │ G3: 3D 资产与 84 条 MTL 警告清零           │
│  • 统一 START_YEAR=-6000  │  │  • 清除 stage1_materials.mtl Ka 行（即时止血）│
│    与 EpochId 6 时代边界   │  │  • 12 个 v3_models/*.obj -> 无压缩 .glb    │
│  • run_ai_quarter 移入守恒 │  │  • 废弃 v3_model_gallery 手写 OBJ 解析器    │
│    括号内，扩展 FoodBook   │  │  • CI 禁止新增 .obj/.mtl（0 警告硬门禁）    │
│    pre/post 归因列（清零   │  └──────────────────┬─────────────────────────┘
│    +992,000g 悬空差额）    │                     │
│  • Rust 内建 32 季环形账本 │                     │
└───────────┬───────────────┘                     │
            ▼                                     │
┌───────────────────────────────────────────┐     │
│ G2: 全量 Canonical Digest + SaveVaultV3   │     │
│  • 补全 state_digest()（覆盖 works/kilns/ │     │
│    food_book/shipments/events/laws/routes）│    │
│  • SaveVaultV3 增建 v3_cmd_log 表          │     │
│  • HtmWorld 接入 v2_causal_save/load/resume│    │
│  • 验收：保存-重启-续跑全字段哈希 100% 相等 │    │
└───────────┬───────────────────────────────┘     │
            │                                     │
            ▼                                     ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ G4: 统一 UI 壳层（退役三层割裂架构）                                        │
│  • 正式退役 atlas.gd / v2_millennia_desk.gd legacy TabContainer 叠加层     │
│  • 以 map_orders.gd 地图优先架构升格为唯一主 HUD 壳（竹简/素帛 Token 门禁） │
│  • 将遗留 6 点科学演示与博物馆视图降级为独立调试子场景，不再常驻主树        │
└───────────┬────────────────────────────────────────────────────────────────┘
            │
            ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ G5: GDExtension 增量二进制桥 + 消除整世界 Clone                             │
│  • 废除每次命令/单季 world.clone()，改为前验原子写入（Validate-Before-Write）│
│  • StrategyWorldV2 节点人口改用 20 桶粗年龄队列（内存降 95%，civ-core 不动）│
│  • 新增 PackedByteArray 二进制脏节点/LUT 快照 + 增量缓存 order_checks       │
└───────────┬────────────────────────────────────────────────────────────────┘
            │
            ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ G6: 构建期数据驱动注册表编译器 + 反注水 CI 门禁                              │
│  • Python 3.12 tomllib 编译器（0 新增 Rust Crate）：TOML -> 索引数据表      │
│  • 迁移 540 条 v3_s1_group_a..d.rs（删除 12,479 LOC 硬编码），O(1) 索引查找 │
│  • 落地有界算子表（<=48 原子算子）与 G-UNIQ/G-CHRON/G-CONS/去 AI 味静态门禁 │
└───────────┬────────────────────────────────────────────────────────────────┘
            │
            ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ G7: 中国多流域地图、V3.2 双联木契/渡口 MCF 与 6000 BCE–1 CE 封建化内容迭代  │
│  • 阶段 7A：V3.2 河梁之约闭环（双联木契 + 2 层优先 MCF + 局部 3D 河埠）     │
│  • 阶段 7B：180–216 节点中国离线 GIS 地图（RG8 ID + 4K DEM + 4 主着色器）   │
│  • 阶段 7C：6 时代演进、上计因子图推理、百家争鸣、合纵连横、五间与 2,000+ 条目│
└────────────────────────────────────────────────────────────────────────────┘
```

---

## 4. Hard Architecture Trade-Offs & Binding Budgets（硬性架构权衡与可证伪约束表）

所有预算均给出**可由自动化基准直接证伪的硬数字**，超出即阻断合并：

| 约束维度 | 硬性目标预算（Target） | 阻断合并红线（Hard Fail） | 关键架构取舍与验证方式 |
|---|---:|---:|---|
| **中国地图空间规模** | **9 大流域 / `180` 郡县河埠节点 / `~580` 河陆边** | `> 240` 节点或 `> 780` 边 | 拒绝 `500–1,200` 节点微操灾难；9 大区（关中/中原/海岱/晋汾/江汉/江南/巴蜀/淮泗/河西-辽-岭南边疆）每区 18–24 历史重镇已完整覆盖夏商周秦汉战略纵深 |
| **动态政权上限** | 默认开局 `6–18` 国，战国峰值 `<= 32` 国 | 超过 **`48`** 政权（解除旧 `< 12` 锁，设新硬上限 `48`） | `48` 政权覆盖春秋战国主要诸侯与汉初郡国，同时将两两外交矩阵控在 `48×47/2 = 1,128` 对内 |
| **单季仿真耗时（Rust Release）** | **`<= 2.5 ms` P50**（`216N / 48P`） | `> 5.0 ms` P99 | 必须开启 `overflow-checks = true`；全路径禁止 `HashMap` 迭代，严格 `BTreeMap` / 连续 `Vec` 索引 |
| **24,000 季（6,000 年）浸泡** | 单种子 **`<= 60 s`**；12 种子并行 **`<= 180 s`** | 单种子 `> 120 s` 或任一季 `grain_err != 0` / `pop_err != 0` | `civ-headless` 跑多核并行（`rayon` 仅用于跨种子或独立子图归约，严禁破坏单种子确定性） |
| **确定性整数 MCF 渡口物流** | **`<= 0.8 ms/季`**（`<= 25,000` 堆弹出） | `> 1.5 ms/季` | **2 层优先单商品 SSP**（Tier-1 赈粮/军粮/漕运；Tier-2 铜锡铁盐）+ **Tier-3 商货 Hamilton 残余运力按比例切分**；拒绝 NP-Hard 多商品联合 MCF |
| **因子图贝叶斯阶级推理** | **`<= 0.3 ms/季`**（3 轮阻尼传播） | `> 0.8 ms/季` | 纯整数 `i32` 对数似然比（bps），仅对当季有上计/木契/粮差异常的脏郡县触发，不偷看隐藏状态 |
| **外交 / 朝议 / 五间 AI** | **`<= 0.6 ms/季`** | `> 1.5 ms/季` | 每政权仅对 `K <= 8` 个相邻/霸权威胁国做精细效用评分；人物池每政权硬上限 **`8` 人** |
| **GDExtension IPC 与内存** | 增量二进制包 **`< 16 KB/季`**；上传 **`< 1.5 ms`**；世界常驻 RAM **`<= 4 MB`** | 主线程桥接耗时 `> 3.0 ms` 或存在全量 `world.clone()` | 废除每次点击全量 JSON + `clone()`；`NodeCausalState` 改用 `[i64; 20]` 年龄桶（节省 95% 内存）；`order_checks` 按选定领域/页签懒求值 + 版本号缓存 |
| **GPU 渲染（`gl_compatibility`）** | 宏观 **`<= 160` Draw Calls / `<= 280k` Tris**；局部三维河埠 **`<= 240` DC / `<= 400k` Tris**；**60 FPS（P95 `<= 16.6 ms`）** | 宏观 `> 200` DC、河埠 `> 280` DC、P99 `> 25 ms` | 16–24 个流域分块 `MultiMeshInstance3D`；严格禁用 `hint_depth_texture`；启动加载页跑 2 帧视锥遮挡着色器预热器 |
| **显存与贴图（VRAM）** | **`<= 320 MB`**（4K 地图 + 16 套 1K 压缩 PBR 图集） | `> 448 MB` 或任一贴图边长 **`> 4096 px`** | `4096×2048` RG8 ID（`16 MB`）+ `4096×2048` R16 高度（`16 MB`）+ `2048×1024` 水深流场（`8 MB`）+ 半分辨率 JFA（`4.5 MB`）+ 16 套 1K ORM/BC7/RGTC 图集（`64 MB`） |
| **数据注册表与模块图** | `2,000+` 条目编译产物 **`< 2 MB`**；查找 **`O(1)`**；**`0` 新增 Rust 第三方 Crate** | `check_module_graph.py` 失败、`clippy -D warnings` 警告 `> 0`、Godot 导入警告 `> 0` | 策划写 TOML -> Python 3.12 `tomllib` 构建期编译与反注水校验 -> 嵌入式索引表；旧 `v3_s1_group_a..d.rs` 全面迁出 |
| **音频与导出包门禁** | 音乐 `-16 LUFS` / 环境 `-20 LUFS` / 真峰值 `<= -1.0 dBTP`；双 `AudioStreamSynchronized` 同步卡座 | 出现 `AudioStreamInteractive`、`spatial_3d` 非单声道、或导出包探针超时（exit `124`） | 规避 Godot 4.7.2 `AudioStreamInteractive` 爆音缺陷；时钟绑定硬件音频设备时钟 |

---

## 5. Explicit Concessions & Red Lines（明确否决、附条件采纳与最终决议）

### (a) 明确否决（HARD REJECT — 必须从 `PLAN.md` 中砍掉）

1. **否决 `500–1,200` 个中国郡县规模**（来自 `spec_miner_tech_rendering_1`）：实测 `N=1,000` 仅单物资 SSP 就需 `14.2 ms`、整世界克隆 `4.42 MB`、全量 JSON `1.21 MB`，直接摧毁 24,000 季浸泡与微操体验。**替代**：硬锁定 **`180–216` 节点（上限 `240`）**。
2. **否决 `8K`（`8192×4096`）贴图与 `30` 套独立 `2K` PBR 材质组**（来自 `spec_miner_tech_rendering_1` 第 5A 节与 `spec_miner_gamedesign_1` `MATVFX`）：显存实测达 `738 MB` 且直接违反 `gl_compatibility` `4096` 最大纹理限制。**替代**：全部贴图 `<= 4096`，PBR 合并为 `<= 16` 套 1K 共享图集。
3. **否决 10+ 种物资联合求解整数多商品最小费用流**：NP-Hard 且串行亦超 `140 ms/季`。**替代**：2 层优先单商品 SSP + 第 3 层 Hamilton 残余运力比例分配。
4. **否决在仿真内核中引入「可变时间步长（如 10 年/步）」**（来自 `spec_miner_gamedesign_1` 备注 3）：会破坏四季 `FoodBook`、仓损复利与检查点对齐。**替代**：内核永守 `0.25 年/季`，由上层「时代巡航批量推进 + 危机中断 + 6 剧本入口」解决节奏。
5. **否决在 `StrategyWorldV2` 中引入全图无上限人物池与完整 Guanxi 关系图**（来自 `spec_miner_gamedesign_1` 特性 11）：48 国 × 20 人将引爆内存与 AI 评估复杂度并滑向 *Imperator: Rome* 人物泥潭。**替代**：每政权硬上限 `8` 名核心岗位人物，仅保留「君主-核心阁臣-地方守将」三元张力（显赫/才能/忠诚）。
6. **否决绕过现有 `SaveVaultV3` 另写「SAVE V2」或新建破坏 `check_module_graph.py` 的孤立 Crate**：现有 `crates/civ-storage/src/save_v3.rs` 已就绪，应在其上补齐 `v3_cmd_log` 并接入 `HtmWorld`。
7. **否决运行时 Rust 直接解析 `.toml` 引入新第三方 Crate 与继续手写 `v3_s1_group_*.rs` 宏**：直接违背离线构建现实与可维护性红线。**替代**：Python 3.12 `tomllib` 构建期编译管线。

### (b) 附条件采纳（ACCEPT WITH CONDITIONS）

1. **附条件采纳 `2,000+`（目标 `2,000–2,260`）非冗余升级条目**：**前提条件**——必须采用「4 支柱（玩法 + 视听UI + 音频 + 算法QA）分层交付」，且所有 1,620 条玩法升级必须映射至 **`<= 48` 种确定性原子算子**与有界数据表，禁止任意回调脚本；必须通过构建期 `sig_hash` 去重与年代锁门禁。
2. **附条件采纳 `RG8` 省份 ID 图 + 双 `1D LUT` + `JFA` 边界**：**前提条件**——ID 图严格 `4096×2048` 无损最近邻无 Mipmap，JFA 仅在疆界变更的脏季度触发且降为 `1024×512` 半分辨率；**废除 GDScript `bake_cells()`**。
3. **附条件采纳「无缝缩放至局部三维河埠」与 7 环 Clipmap**：**前提条件**——**分两步走**：M1 先以 `SubViewport` / 独立 3D 河埠场景（复用已验证无警告 `.glb` + `MultiMesh`）闭环 V3.2《河梁之约》；M2 确认 `gl_compatibility` 60 FPS 与 `<= 240` DC 达标后，再升级大陆级简化 4–5 环 Clipmap（无需过度工程化的 7 环）。
4. **附条件采纳「上计双账本阶级推理」与「孙子五间」**：**前提条件**——所有推理线索必须 100% 派生自真实守恒账本（`FoodBook`、木契实运差、盐铁耗量、田律灾情）的整数残差，严禁伪造遥测或另跑一套平行假经济。
5. **附条件采纳「黄河改道（宿胥口/瓠子决口）与 6 大水利巨构」**：**前提条件**——河道改道建模为**预验证拓扑边集切换（Pre-baked Channel States，每河段 2–3 条合法历史河道态）**，而非运行时动态改写 DEM 网格或重算全图地形，确保水文连通性与寻路零死锁。
6. **附条件采纳「6 时代宏大演进（6000 BCE–1 CE）与 16×5 法案 / 百家争鸣」**：**前提条件**——按垂直切片分里程碑交付（M0 工程底座 -> M1 V3.2 河梁之约 + Era I–II -> M2 中国地图 + Era III–IV 宗法分封与铁耕变法 -> M3 Era V–VI 秦汉郡县、盐铁论、五间与 2,000+ 条目满编），每里程碑都保持全绿可玩、零警告、零守恒误差。
7. **附条件采纳 `AudioStreamSynchronized` 八音动态配乐与 Xvfb/Mesa SSIM 视觉回归**：**前提条件**——严格禁止 Godot 4.7.2 `AudioStreamInteractive`，且 SSIM 视觉回归放在夜间/发版流水线（不阻塞日常 PR 极速反馈）。

### (c) 提交给最终 `PLAN.md` 的 8 项核心工程决议

1. **决议 R1（唯一基线与 P0 阻塞门禁）**：以 `origin/feat/river-live`（`734c0766`）为唯一开发起点，先完成 `G0–G3`（离线/导出包 `exit 124` 修复、`river_ci_client.py` 拦截 `WARNING:`、统一 `START_YEAR=-6000`、7 阶段双录 `FoodBook` 彻底归因 `+992,000g`、`SaveVaultV3` + `v3_cmd_log` 全状态续局、`state_digest()` 全字段化、`.obj -> .glb` 清零 84 条 MTL 警告），未绿之前禁开新内容。
2. **决议 R2（地图与算力甜点规模）**：锁定 **9 大中国流域、180–216 个历史郡县/河埠节点（硬上限 240）、最大 48 政权**；将 `StrategyWorldV2` 节点人口压缩为 `[i64; 20]` 年龄桶（`civ-core` 400 桶保持冻结），确保单季 `<= 2.5 ms` P50、24,000 季单种子浸泡 `<= 60 s`。
3. **决议 R3（渡口运力与双联木契的分层整数流）**：用「Tier-1 赈粮/漕运/军粮 SSP + Tier-2 铜锡铁盐 SSP + Tier-3 商货 Hamilton 残余运力按比例分配」取代多商品 MCF，将物流求解锁在 `<= 0.8 ms/季` 并直接输出影子粮价与木契实运残差。
4. **决议 R4（`gl_compatibility` 视觉与显存宪章）**：全项目禁止 `> 4096` 纹理、禁止 `hint_depth_texture`、禁止 `.obj/.mtl`；采用 `4096×2048` 地图贴图 + `<= 16` 套 1K 压缩 PBR 图集 + 4 个核心主着色器 + 加载期着色器预热器，VRAM 硬压在 `<= 320 MB`（红线 `448 MB`）、Draw Calls `<= 160/240`。
5. **决议 R5（GDExtension 二进制增量桥与单壳 UI）**：废除 `world.clone()` 与每次点击全量 JSON 序列化，切至 Validate-Before-Write + `PackedByteArray` 脏节点增量推送 + 懒求值 `order_checks`；退役 `atlas.gd` / `v2_millennia_desk.gd` 叠加壳，统一收敛至单一去 AI 化简牍主 HUD。
6. **决议 R6（零新 Crate 的构建期注册表编译器）**：用 `Python 3.12 tomllib` 将 2,000+ 条 TOML 升级条目在构建期执行去重/年代锁/反 AI 味静态门禁，编译为 `O(1)` 索引数据表与 `<= 48` 种确定性原子算子，彻底淘汰 `12,479 LOC` 硬编码宏且保持 `check_module_graph.py` 与离线编译零破坏。
7. **决议 R7（恒定 `0.25 年` 内核 + 时代巡航与 6 剧本架构）**：内核永不变更单季物理步长，通过「时代巡航批步 + 危机自动中断 + 6 大历史剧本锚点」贯通 6000 BCE–1 CE。
8. **决议 R8（四阶段渐进交付与 5 门禁对抗验收）**：按 **M0（P0 工程加固）-> M1（V3.2 河梁之约闭环 + 架构升级）-> M2（中国大地图 + 晚石器至春秋战国）-> M3（秦汉封建盛期 + 2,000+ 满编与 24,000 季浸泡）** 递进交付，每阶段强制通过 `check_module_graph` + `clippy -D warnings` + 0 导入警告 + 0g 守恒/读档一致 + 导出包非超时探针 5 道硬门禁。

---

## 6. Caveats（局限性与未验证边界）

1. **未执行本地编译与真实 GPU 帧率采集**：严格遵守规划阶段只读约束，未改动仓库文件，未运行 `cargo build` 或 Godot 真实渲染帧率采集；SSP 的 Rust 耗时基于 Python 实测操作数（`heap_pops` / `augs`）按 `35×` 保守换算，真实硬件上的最终 P95/P99 需在 M0 阶段用 `civ-headless --bench` 与 `godot-pre/qa/river_perf.gd` 校准。
2. **缺失《河梁之约》独立文本提案**：与 `explorer_v32_evidence_1` 核实一致，磁盘上仅存在 `HTM_V3.2_River_Compact_Evidence.zip` 实验证据包与 `734c0766` 代码，无独立 V3.2 文本企划书，因此双联木契与局部 3D 河埠的预算与接口均基于现有代码前驱（`settle_routes`、`渡市互保`、`stone_quay_dock.obj`）与工程第一性原理设计。
3. **无外部离线 Vendor 快照审计**：当前环境确认无 `.cargo/config.toml`，离线构建恢复的具体方案（提交 `cargo vendor` 压缩归档或使用 CI 镜像预热缓存）需由用户审批仓库体积策略后落地。

---

## 7. Verification Method（独立复现与验证命令）

在 `/home/antigravity/liuzhide666/Humanity-Ten-Millennia` 执行以下只读命令即可复现本报告全部实证数据：

```bash
# 1. 验证模块依赖图硬约束与当前无离线 vendor 目录
python3 -B tools/check_module_graph.py
grep -c '^\[\[package\]\]' Cargo.lock
ls -la .cargo 2>/dev/null || echo "NO .cargo/config.toml"

# 2. 验证 zip 证据包中的离线构建失败、65s 导出超时、CI 未拦 WARNING 及 Q0 快照实测字节数
ZIP=/home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip
unzip -p "$ZIP" godot.log
unzip -p "$ZIP" offline-cargo.log
REV=734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e
git show $REV:tools/river_ci_client.py | sed -n '55p'
python3 -c "import zipfile; z=zipfile.ZipFile('$ZIP'); b=[l for l in z.read('replica-600001.log').decode().splitlines() if l.startswith('BASE ')][0][5:]; print('Q0 snapshot bytes:', len(b))"

# 3. 验证硬编码 LOC、整世界 clone、政权上限 < 12、GDScript O(N^2) bake_cells 与 3 层割裂 UI
wc -l crates/civ-gameplay-proto/src/v3_s1_group_*.rs
git show $REV:crates/civ-gdext/src/world_bridge.rs | nl -ba | sed -n '392,409p;421p;458p'
git show $REV:crates/civ-gameplay-proto/src/causal_world.rs | nl -ba | sed -n '2148p;2157p'
git show $REV:godot-pre/view/v2_continent_map.gd | nl -ba | sed -n '492,518p'
git status --short
```

**失效条件**：若 `origin/feat/river-live` 推进超过 `734c0766`，或项目决定放弃 `gl_compatibility` 仅支持 Vulkan `Forward+` 独显，或仓库引入完整离线 `vendor/` 并修改 `tools/check_module_graph.py`，则对应预算与门禁条款需重新校准。
