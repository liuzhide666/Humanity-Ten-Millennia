# 《人类万年（Humanity: Ten Millennia）》规划阶段总调研台账（31 轮实证检索）

- **编制节点**：`worker_plan_drafter_1`（汇总 Wave 1 全部 5 路只读取证与实时网络检索）
- **日期**：2026-12-30
- **合规纪律**：全部 **31 轮**（`R01–R31`，对应 4 轮仓库/压缩包法医取证 `C1–C2`、`E1–E2` + 27 轮实时网络调研 `H1–H8`、`T1–T10`、`G1–G9`）均严格复制自 Wave 1 各节点实录 `search_rounds.md`，**零编造 URL、零编造行号、零编造 V3.2 未实存正文**。

---

## 汇总总览表（31 轮完整索引）

| 轮次 | 原编号 | 领域 | 执行节点 | 核心调研主题 |
|---|---|---|---|---|
| **R01** | `C1` | 仓库法医 | `explorer_repo_forensics_1` | `main` (`4d23d1b`, v3.0.0) 全栈架构、构建边界、代码规模与目录审计 |
| **R02** | `C2` | 仓库法医 | `explorer_repo_forensics_1` | `origin/feat/river-live` (`734c0766`, V3.1 dev.2) 9 提交增量与 P0 缺陷溯源 |
| **R03** | `E1` | 证据包取证 | `explorer_v32_evidence_1` | `HTM_V3.2_River_Compact_Evidence.zip` 定位、56 文件清单、SHA-256 验签与缺失正文诚实记录 |
| **R04** | `E2` | 证据包取证 | `explorer_v32_evidence_1` | V3.2 五大工程支柱、`+992,000g` 精确算式、84 条 MTL 警告与 1,200 行对照验证 |
| **R05** | `H1` | 历史考古 | `spec_miner_history_1` | 6000–2000 BCE 晚石器双生境农耕、良渚水利、陶寺观象台、石峁石城与二里头 |
| **R06** | `H2` | 历史制度 | `spec_miner_history_1` | 夏商内外服、西周宗法分封/井田/列鼎、841 BCE 国人暴动与铜盐廊道/车战 |
| **R07** | `H3` | 历史制度 | `spec_miner_history_1` | 春秋战国生铁柔化、李悝《法经》、商鞅变法（二十等爵/符传/郡县）与里耶《上计》 |
| **R08** | `H4` | 思想政论 | `spec_miner_history_1` | 稷下学宫、诸子九流十家治道包、81 BCE《盐铁论》与“霸王道杂之” |
| **R09** | `H5` | 历史制度 | `spec_miner_history_1` | 秦汉出土律令（睡虎地/张家山）、三公九卿/中外朝、推恩令、五铢钱、察举太学与河西西域 |
| **R10** | `H6` | 地理水文 | `spec_miner_history_1` | 全新世古气候（4.2 ka 区域分化）、黄河 602/132 BCE 改道与 6 大标志水利工程 |
| **R11** | `H7` | 军外谍阶 | `spec_miner_history_1` | 《孙子兵法》后勤通胀与五间、侯马盟书、和亲/呼韩邪朝贡与西汉豪强兼并/7 BCE 限田泄密 |
| **R12** | `H8` | 物质美学 | `spec_miner_history_1` | 石色/水色颜料物理、错金银、马王堆漆器、汉画像石、居延简封泥与曾侯乙双音编钟/汉乐府 |
| **R13** | `T1` | 地图渲染 | `spec_miner_tech_rendering_1` | HydroSHEDS/MERIT-Hydro GIS、RG8 省县 ID 图、双 1D LUT、JFA 边界与 Clipmap |
| **R14** | `T2` | 3D 管线 | `spec_miner_tech_rendering_1` | Godot 4 OBJ/MTL 治理、glTF 2.0/meshoptimizer 自动 LOD、VRAM 压缩与 MultiMesh |
| **R15** | `T3` | 着色特效 | `spec_miner_tech_rendering_1` | `gl_compatibility` 无深度缓冲共享水深流场着色器、青绿山水材质与帛书迷雾 |
| **R16** | `T4` | 性能预算 | `spec_miner_tech_rendering_1` | `gl_compatibility` 着色器预热台、流域分块 MultiMesh 与 godot-rust/rayon 主线程上传 |
| **R17** | `T5` | 音频架构 | `spec_miner_tech_rendering_1` | Godot 4.7.2 `AudioStreamSynchronized` 双卡座、设备时钟量化与八音动态混音 |
| **R18** | `T6` | 确定性内核 | `spec_miner_tech_rendering_1` | Rust 双缓冲 7 相位守恒账本、固定点整数语义类型与 SQLite+Zstd 双版本存档 |
| **R19** | `T7` | 仿真算法 | `spec_miner_tech_rendering_1` | 整数最小费用最大流（SSP+Johnson 势能）、因子图贝叶斯阶级推理与透明效用外交 AI |
| **R20** | `T8` | 自动化 QA | `spec_miner_tech_rendering_1` | Rust `proptest` DST、24,000 季浸泡、Godot 无头假绿陷阱与 Xvfb/Mesa SSIM 回归 |
| **R21** | `T9` | 引擎深挖 | `spec_miner_tech_rendering_1` | Godot `resource_importer_obj.cpp` 84 警告源码验证与 Basis Universal/RGTC 贴图规则 |
| **R22** | `T10` | 引擎深挖 | `spec_miner_tech_rendering_1` | Terrain3D vs 自研 Clipmap 权衡、八音考古年代锚点与财政宏观均衡模型 |
| **R23** | `G1` | 玩法对标 | `spec_miner_gamedesign_1` | EU5 控制力与漏税守恒、Vic3 立法痛点、Imperator 教训与 CK3 官僚三难 |
| **R24** | `G2` | 玩法对标 | `spec_miner_gamedesign_1` | 全战三国人物网、Hegemony III 桥渡粮道、Frostpunk 2 朝议允诺与 Manor Lords/Oriental Empires |
| **R25** | `G3` | 政治推理 | `spec_miner_gamedesign_1` | 秦汉《效律/田律/上计律》实体复量、土地兼并行政发包与 Suzerain 宫廷博弈 |
| **R26** | `G4` | 经济法制 | `spec_miner_gamedesign_1` | 汉武帝六次币制改革（五铢钱/私铸）、《盐铁论》二阶代价与政策透明度原则 |
| **R27** | `G5` | 外交谍战 | `spec_miner_gamedesign_1` | 孙子五间协同（神纪）、HoI4/Stellaris 谍战痛点、合纵连横囚徒困境与《大周列国志》复国机制 |
| **R28** | `G6` | 去 AI 化 | `spec_miner_gamedesign_1` | 反 AI 紫文（arXiv 2409.14509v4）、反 SaaS UI 令牌、前现代高哑光 PBR 与反数值堆砌 |
| **R29** | `G7` | 升级架构 | `spec_miner_gamedesign_1` | 反 "+5% 数值汤"（Numberwangery）、稀缺瓶颈法则与 Tag+Hook+Cue 数据驱动 Schema |
| **R30** | `G8` | 跨纪节奏 | `spec_miner_gamedesign_1` | Old World 有限政令、反 Civ 7 硬重置、CK3 *All Under Heaven* 治乱循环与反一键换意识形态 |
| **R31** | `G9` | 玩法深挖 | `spec_miner_gamedesign_1` | EU5 下游水运与启发式委任订单、Vic3 1.8–1.10 四阶政治运动与跨境外溢 |

---

## 逐轮详录（R01–R31）

### R01（`C1`）— `main` (`4d23d1b`, tag `v3.0.0`) 全栈架构与目录法医审计
- **领域**：仓库代码与 Git 拓扑取证（`explorer_repo_forensics_1`）
- **原样执行命令**：
  - `git status -sb`, `git branch -a -vv`, `git tag -l -n1`, `git stash list`, `git remote -v`, `git ls-remote origin`, `git log --oneline --graph --decorate --all -n 40`
  - `git ls-tree -r --name-only 4d23d1b`
  - 只读审阅 `Cargo.toml`, `rust-toolchain.toml`, 全部 8 个 `crates/*/Cargo.toml`, `godot-pre/project.godot`, `godot-pre/science.gdextension`, `godot-pre/preview.tscn`, `.github/workflows/v3-release.yml`, `tools/check_module_graph.py`
  - 只读审阅 `crates/civ-core/src/{world.rs,millennia.rs}`, `crates/civ-protocol/src/v2.rs`, `crates/civ-gameplay-proto/src/{lib.rs,causal_world.rs,world_gen_v2.rs,v3_stage1_types.rs,v3_stage1_catalog.rs,v3_s1_group_a.rs,ai_empires.rs,v2_mechanics.rs}`, `crates/civ-storage/src/save_v3.rs`, `crates/civ-gdext/src/{lib.rs,world_bridge.rs}`
  - 只读审阅 `godot-pre/view/{atlas.gd,v2_millennia_desk.gd,v2_continent_map.gd,v3_actions_codex.gd,v3_model_gallery.gd,landscape.gd,audio_director.gd}`, `godot-pre/assets/packs/v3_data/mechanics_540_zh.json`, `godot-pre/assets/packs/v3_models/{models_manifest.json,stage1_materials.mtl,*.obj}`, `godot-pre/data/map_static.json`, `tools/generate_v2_assets.py`
- **权威路径**：`/home/antigravity/liuzhide666/Humanity-Ten-Millennia` (`main` @ `4d23d1b`, SHA-256 Git 仓)
- **实证发现与规划影响**：
  - 确认原生栈为 **Rust 1.100.1 (`edition 2024`, 8 crates, 41,020 LOC / 103 `.rs`) + Godot 4.7.2 (`gl_compatibility`, `godot-rust 0.5.6 api-4-7`, 19,769 LOC / 113 `.gd`, 4 `.gdshader`)**，含 `188` 个 Rust `#[test]`。
  - 暴露五大结构债务：三层割裂 UI（`atlas.gd` / `proto_overlay_panel.gd` / `v2_millennia_desk.gd`）；`SaveVaultV3`（`save_v3.rs`）零生产调用且 `HtmWorld.v2_causal` 无持久化；`v2.rs:11` (`START_YEAR=-8000`) 与 `v3_stage1_catalog.rs:68` (`6000 BCE`) 撕裂 2,000 年；12 个 `.obj`（`12,744V/4,248T`）× 7 材质 `Ka` = 84 条 MTL 警告；540 条动作硬编码占 `12,479 LOC`（`v3_s1_group_a..d.rs`）。直接决定 Phase 0–1 的重构底座。

### R02（`C2`）— `origin/feat/river-live` (`734c0766`, V3.1 dev.2「四时百工」) 增量取证
- **领域**：Git 分支增量与 P0 缺陷代码溯源（`explorer_repo_forensics_1`）
- **原样执行命令**：
  - `git cat-file -t 734c0766`, `git merge-base 4d23d1b 734c0766`, `git log --oneline --stat 4d23d1b..734c0766`, `git diff --stat 4d23d1b..734c0766`
  - `git show 734c0766:crates/civ-gameplay-proto/src/river_works.rs`, `git diff 4d23d1b..734c0766 -- crates/civ-gdext/src/world_bridge.rs`, `git show 734c0766:crates/civ-gameplay-proto/src/causal_world.rs`
  - `git show 734c0766:crates/civ-gameplay-proto/tests/{map_orders.rs,river_live.rs}`, `git show 734c0766:godot-pre/{project.godot,view/map_orders.gd,qa/live_map.gd}`, `git show 734c0766:tools/bake_map_reliefs.py`, `git diff 4d23d1b..734c0766 -- tools/river_ci_client.py`
- **权威路径**：Git commit `734c0766efe2d64307997edcf9fa33290a66f0f7f187db5ba24ca167fa2a5d4e`（本地对象库直读）
- **实证发现与规划影响**：
  - 证实 `734c0766` 是 `4d23d1b` 的 **9 提交线性后代**（30 文件，`+2,797/-255` 行，Rust 测试增至 `205`），已落盘 `river_works.rs` 7 项跨季工单、窑炉防损、`settle_routes` Hamilton 最大余数比例装运、`map_orders.gd` 实时季钟（`4.0/2.0/0.8s`）。
  - 代码级坐实 `+992,000g` 根因：`causal_world.rs:1757` 先跑 `run_ai_quarter` 再记 `FoodBook.start`（`:1798`）；`ai_empires.rs:300-314` 每 12 季送 100 万克赈粮，经 `v2_mechanics.rs:379` 80 bps 河损净入 `+992,000g`。确立 `734c0766` 为唯一开发起点。

### R03（`E1`）— V3.2 证据包定位、文件清单与 SHA-256 验签
- **领域**：V3.2《河梁之约》资产取证（`explorer_v32_evidence_1`）
- **原样执行命令**：
  - 全盘只读检索 `/home/antigravity` 与 `/tmp`（depth <= 6）匹配 `*River_Compact*`, `*V3.2*`, `*v3.2*`, `*v32*`, `*HTM_*`, `*河梁*`, `*Evidence*.zip`, `*compact*`, `*proposal*`, `*.pdf`, `*.docx` 及 `-mtime -3`
  - `git branch -a`, `git tag -l`, `git ls-remote origin`, `gh api` 元数据核查
  - 隔离沙箱 `/home/antigravity/.gemini/jetski/scratch/teamwork_tmp/v32_evidence_inspect` 内执行 `unzip -l`, `sha256sum -c SHA256SUMS.txt`, `python3 verify.py`（结束后删除）
- **权威路径**：`/home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip`（2,964,705 B 压缩 / 18,949,257 B 解压 / 56 文件）
- **实证发现与规划影响**：
  - 验签 **`55/55 OK`**，`verify.py` 逐字节复现 `check.txt` 与 `site101.csv` / `phase_gaps.csv` 哈希，精确锚定 `734c0766`（tree `858c7aa7...`）及既有 `libciv_gdext.so`（SHA-256 `6665a7ce...`）。
  - **诚实边界确立**：磁盘与压缩包中**无独立《河梁之约》V3.2 正文提案文档与 3D 截图**（`zip/README.md:18` 注明正文另附，`search.tsv` 存有 68 轮检索轨迹）。直接确立规划双标签制度（`【已实证基线】` vs `【本规划架构延伸】`）。

### R04（`E2`）— V3.2 五大工程支柱与量化日志交叉核验
- **领域**：V3.2 日志与代码深度交叉核验（`explorer_v32_evidence_1`）
- **原样执行命令**：
  - 逐项交叉核验压缩包全部 56 文件（`README.md`, `check.txt`, `verify.py`, `site101.csv`, `phase_gaps.csv`, `import.log`, `live_map.log`, `map_orders-0376c048003c9b1c.log`, `river_live-1c8fa5daff0049f8.log`, `godot.log`, `offline-cargo.log`, `field.log`, `field2.log`, `reference-Q8.log`, `confirm/replica/original-600001..600012.log`, `search.tsv`, `*.gd`）与 `git show 734c0766:...` 源码
- **权威路径**：`HTM_V3.2_River_Compact_Evidence.zip` 内全量日志 + `734c0766` 对应 Rust/GDScript 源码
- **实证发现与规划影响**：
  - 核实 `phase_gaps.csv` 112 行 = 28 次独立 AI 河运赈粮事件（Q15 `pid=2` 9/12、Q17 `pid=4` 8/12、Q18 `pid=5` 11/12）× 4 路线，全部精确 `+992,000g`；4 路线 Site 101 共 1,200 行零短缺、Q11 12/12 交叉、双进程位级一致；`map_orders` 9/9 PASS、`river_live` 8/8 PASS、`live_map` 17/17 PASS；同时坐实 3 项负面真值：`import.log` 精确 84 条 `Ka` 警告、`godot.log` 导出包 65s 超时 exit 124、`offline-cargo.log` 离线缺 `serde`、`state_digest()` 漏覆盖 `food_book/last_shipments/active_event_id/focus/law_tiers/空工期 kilns`。直接构筑 Phase 0 P0 闭环与 A1–A5 验收红线。

### R05（`H1`）— 6000–2000 BCE 晚石器中国双生境农耕、水利古国与早期城市
- **领域**：历史与考古规格挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Liangzhu hydraulic system ancient dams jade cong bi archaeology UNESCO PNAS`
  2. `Taosi observatory Shimao stone fortress Erlitou urban grid bronze foundry archaeology`
  3. `Peiligang Hemudu Yangshao Miaodigou Dawenkou Neolithic China millet rice pig domestication chronology`
  4. `Shimao stone fortress Shenmu Shaanxi Antiquity Jaang jade sacrifice archaeology`
  5. `Hemudu stilt houses rice Dawenkou burial stratification Yangshao Banpo Miaodigou pottery archaeology`
- **权威来源与 URL**：
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC5748178/`
  - `https://en.wikipedia.org/wiki/Archaeological_ruins_of_Liangzhu_City`
  - `https://www.mdpi.com/2073-4395/13/8/2130`
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC8214443/`
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC12184640/`
  - `https://en.wikipedia.org/wiki/Taosi`
  - `https://deepchina.substack.com/p/early-china-the-taosi-site`
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC12711557/`
  - `https://www.forbes.com/sites/kristinakillgrove/2018/08/30/human-sacrifices-at-massive-pyramid-along-great-wall-change-archaeologists-view-of-early-china/`
  - `https://en.wikipedia.org/wiki/Shimao`
  - `https://govt.chinadaily.com.cn/s/202011/26/WS5fbf62ff498eaba5051bd2f1/chinas-earliest-multi-grid-city-layout-discovered.html`
  - `https://en.wikipedia.org/wiki/Erlitou_culture`
  - `https://journals.lib.washington.edu/index.php/BIPPA/article/view/11235/9875`
  - `https://factsanddetails.com/china/cat2/sub1/item32.html`
  - `https://ehrafarchaeology.yale.edu/traditions/af50/summary`
- **实证发现与规划影响**：
  - 锚定裴李岗坡地粟/湿地稻双生境、约 6000 BP 季风减弱转向粟作、河姆渡干栏榫卯与骨耜漆木、8000 BP 养猪、良渚`草裹泥`高/低坝（~3,000 人十年）与玉琮璧、陶寺 280 ha 城垣与 20 节气观象台、石峁 400 ha 石城与草原贸易、二里头多网格式王都与中条山铜盐廊道。塑造 Era 1–2 玩法主干与脱水重构后 `<=130` 条晚石器考古钩子。

### R06（`H2`）— 夏商西周制度：内外服、宗法分封、井田、铜盐廊道与车战
- **领域**：历史制度规格挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Shang Western Zhou institutions 内外服 宗法制 分封制 井田制 国人 野人 archaeology history`
  2. `Shang Zhou bronze mining copper salt transport routes 中条山 铜绿山 安邑盐池 chariot warfare 车战 丘甲`
  3. `Western Zhou sumptuary bronze ritual system 列鼎制度 oracle bone divination legitimation`
  4. `Western Zhou fengjian system zongfa lineage well-field jingtian guoren yeren history`
  5. `Tonglushan ancient copper mine Zhongtiao Mountain salt bronze supply Shang Zhou archaeology`
  6. `Shang Zhou chariot warfare China bronze age military organization archaeology`
  7. `"Guoren" 841 BCE King Li of Zhou Gonghe Regency Western Zhou citizens riots history`
- **权威来源与 URL**：
  - `https://journals.uclpress.co.uk/ai/article/id/3683/print/`
  - `https://www1.ihp.sinica.edu.tw/Publications/Bulletin/10/Article/49`
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC4796894/`
  - `https://govt.chinadaily.com.cn/s/202506/23/WS6858ff5a498edec913cdc4db/tonglushan-ancient-copper-mine-site-listed-as-national-archaeological-site-park.html`
  - `https://accscience.com/journal/JCAU/7/2/10.36922/jcau.4898`
  - `https://www.researchgate.net/publication/348448568_shangmozhouchujianghezhijianjiaotongxianshangdejiazuzhengtiyixibangweili_Late_Shang_-_Early_Zhou_Lineage-based_Polities_on_Transport_Routes_between_Yangze_and_Yellow_River_The_Example_of_Xi`
  - `https://www.mdpi.com/2077-1444/14/9/1091`
  - `https://en.wikipedia.org/wiki/Well-field_system`
  - `https://en.wikipedia.org/wiki/Fengjian`
  - `http://www.chinaknowledge.de/History/Terms/zongfa.html`
  - `https://en.wikipedia.org/wiki/Chariots_in_ancient_China`
  - `https://en.wikipedia.org/wiki/Timeline_of_Chinese_history`
  - `https://www.umass.edu/wsp/publications/others/heidelberg.html`
- **实证发现与规划影响**：
  - 证实殷墟 36 km²、铜矿峪（中条山）与铜绿山（深逾 60 m、地下水位下 23 m、十余座竖炉）`金道锡行`、西周宗法代际衰减、列鼎制度（铜供应直接绑定合法性）、井田公田怠工、841 BCE 周厉王专利引发国人暴动与共和行政、牧野车步协同向鄢陵步兵方阵演变。驱动 Era 3–4 核心机制。

### R07（`H3`）— 春秋战国结构革命：生铁柔化、李悝商鞅变法与上计审计
- **领域**：历史制度规格挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Warring States iron plow ox traction 生铁柔化 Li Kui Fajing Shang Yang reforms 编户齐民 什伍连坐 二十等爵`
  2. `Warring States Qin Shangji annual fiscal audit 上计制度 bureaucratic grain salary 石 斗 商鞅方升`
  3. `废井田开阡陌 郡县制 军功爵制 战国变法 社会结构转型 历史研究`
  4. `malleable cast iron Warring States China metallurgy ox plow Donald Wagner`
  5. `Li Kui Book of Law Fajing Shang Yang 20 military ranks ershideng jue household registration bianhu qimin`
  6. `Shangji annual fiscal audit Qin Han bureaucracy Yinwan Liye bamboo slips grain salary shi dou`
- **权威来源与 URL**：
  - `https://donwagner.dk/EncIt/EncIt.html`
  - `https://donwagner.dk/EARFE/EARFE.html`
  - `https://donwagner.dk/Toward2pp.pdf`
  - `https://en.wikipedia.org/wiki/Li_Kui_(legalist)`
  - `http://www.chinaknowledge.de/History/Terms/ershidengjue.html`
  - `https://en.wikipedia.org/wiki/Shang_Yang`
  - `https://en.wikipedia.org/wiki/Liye_Qin_Slips`
  - `https://en.wikipedia.org/wiki/Shuihudi_Qin_bamboo_texts`
  - `https://human.libretexts.org/Bookshelves/History/World_History/An_Outline_History_of_East_Asia_to_1200_(Schneewind)/03%3A_From_Warring_States_Two_Empire_(480_BC_-207_BC)/3.09%3A_Surveillance_and_Law`
  - `https://www1.ihp.sinica.edu.tw/storage/publish5L/05_Asia_36.1,_Tong.pdf`
  - `https://www.scirp.org/journal/paperinformation?paperid=114511`
  - `https://www.eastviewpress.com/statutes-on-corvee-labor-in-the-yuelu-academy-qin-dynasty-bamboo-slip-manuscripts/`
- **实证发现与规划影响**：
  - 锚定生铁柔化与化铁炉（2 t 铁矿 + <100 kg 石灰石 + 木炭 -> 1 t 生铁，引发木炭林木半径 vs 官营防私铸权衡）、李悝《法经》与平籴法、商鞅编户齐民/什伍连坐/符传/二十等军功爵（爵位膨胀反噬免役税基）、里耶秦简（>37,000 简）`上计`石斗考课。奠定 Era 5 变法与二阶流弊设计。

### R08（`H4`）— 诸子百家、稷下学宫与《盐铁论》朝堂政争
- **领域**：思想与政策辩论规格挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Jixia Academy 稷下学宫 Hundred Schools of Thought statecraft policy debate Legalism Confucianism Mohism Daoism`
  2. `Discourses on Salt and Iron 盐铁论 81 BCE state monopoly fiscal ideology Legalist vs Confucian debate`
  3. `百家争鸣 农家 许行 阴阳家 邹衍 五德终始 名家 纵横家 墨家守城 国家治理思想`
- **权威来源与 URL**：
  - `https://www-1.gsb.columbia.edu/main_pop/ps/ps_china-debate-salt-iron.htm`
  - `https://afe.easia.columbia.edu/ps/cup/debate_salt_iron.pdf`
  - `http://www.chinaknowledge.de/Literature/Diverse/jixiapai.html`
  - `http://www.chinaknowledge.de/Literature/Diverse/yantielun.html`
  - `http://www.chinaknowledge.de/Literature/Terms/baijia.html`
  - `https://library.oapen.org/bitstream/id/f67b2eec-ae55-406d-85c4-4abf319ef018/9780472901456.pdf`
  - `https://en.wikipedia.org/wiki/Hundred_Schools_of_Thought`
  - `https://en.wikipedia.org/wiki/Jixia_Academy`
  - `https://en.wikipedia.org/wiki/Discourses_on_Salt_and_Iron`
  - `https://zh.wikipedia.org/zh-cn/%E4%B9%9D%E6%B5%81%E5%8D%81%E5%AE%B6`
  - `https://www.chinesethought.cn/EN/shuyu_show.aspx?shuyu_id=4385`
- **实证发现与规划影响**：
  - 提炼稷下学宫 ~140 年政策辩论机制、81 BCE 桑弘羊 vs 贤良文学《盐铁论》实证论战、汉宣帝“霸王道杂之”三轴国家治理均衡。经 Wave 2 博弈收敛为 6 家机械正交主学派 + 纵横/名/阴阳并入外交与术数钩子，彻底取代一键换意识形态。

### R09（`H5`）— 秦汉大一统与西汉封建盛期制度（221 BCE–1 CE）
- **领域**：秦汉律令与财政规格挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Shuihudi Qin bamboo slips Zhangjiashan Han bamboo slips Statutes Ordinances Year Two Ernian Luling law`
  2. `Western Han Three Excellencies Nine Ministers Inner Outer Court Tuienling Tui'en Decree salt iron monopoly wuzhu coin`
  3. `Western Han taxation suanfu koufu gengfu corvee Chaju selection Taixue Hexi Corridor Protectorate Western Regions Xiongnu logistics`
  4. `Western Han poll tax suanfu 120 cash koufu gengfu land tax 1/30 Tui'en decree 127 BCE Chaju Taixue`
  5. `Shuihudi Qin legal statutes Field Statutes Tianlu Granary Statutes Canglu Statutes on Checking Xiaolu Hulsewe`
  6. `Tui'en Decree 127 BCE Push Grace Decree Han Wudi Chaju Xiaolian Taixue Five Classics Erudites`
  7. `Sang Hongyang equitable distribution price stabilization junshu pingzhun merchant property tax suanmin Han Wudi`
  8. `Zhufu Yan Emperor Wu decree 127 BCE dividing princely kingdoms inheritance Western Han`
  9. `Chaju recommendation system xiaolian Western Han Taixue Imperial Academy 124 BCE`
- **权威来源与 URL**：
  - `https://www1.ihp.sinica.edu.tw/storage/w2_file/1491TUHTdAF.pdf`
  - `https://www1.ihp.sinica.edu.tw/storage/publish5L/06_Asia_v35.1,_YatesREVD,_SheridanPDF.pdf`
  - `https://www.csmc.uni-hamburg.de/research/affiliated-projects/qin-manuscripts.html`
  - `https://en.wikipedia.org/wiki/Shuihudi_Qin_bamboo_texts`
  - `https://en.wikipedia.org/wiki/Zhangjiashan_Han_bamboo_texts`
  - `https://en.wikipedia.org/wiki/Three_Lords_and_Nine_Ministers`
  - `https://en.wikipedia.org/wiki/Wu_Zhu`
  - `https://en.wikipedia.org/wiki/Zhufu_Yan`
  - `http://www.chinaknowledge.de/History/Han/personszhufuyan.html`
  - `http://www.chinaknowledge.de/History/Terms/suanfu.html`
  - `https://en.wikipedia.org/wiki/Taxation_in_premodern_China`
  - `https://en.wikipedia.org/wiki/Protectorate_of_the_Western_Regions`
  - `https://en.wikipedia.org/wiki/Taixue`
  - `http://www.chinaknowledge.de/History/Terms/chajuzhi.html`
  - `http://www.chinaknowledge.de/History/Han/han-event.html`
  - `https://chiculture.org.hk/en/china-five-thousand-years/2380`
  - `https://factsanddetails.com/china/cat2/sub2/entry-5417.html`
  - `https://factsanddetails.com/china/cat2/sub2/entry-5427.html/1000/`
- **实证发现与规划影响**：
  - 精确锁定睡虎地《效律》（错账/失察假符传罚`二甲`/`一盾`）、张家山《二年律令》（526 简，含`钱律`/`津关令`）、三公九卿与中外朝、154 BCE 七国之乱 vs 127 BCE 主父偃`推恩令`、三十税一田赋+120 钱算赋现金税悖论、118/113 BCE 上林三官`五铢钱`（>280 亿枚）、察举/太学（124 BCE）、河西四郡与 60/59 BCE 西域都护府（乌垒）、119 BCE 漠北 14 万战马返不足 3 万。构建 Era 6 核心机制与 96 项出土律令附则。

### R10（`H6`）— 中国古气候、动态水文、黄河改道与六大标志水利
- **领域**：历史地理与水文规格挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Mid-Holocene Optimum 4.2 ka event China paleoclimate Late Holocene cooling Zhu Kezhen curve archaeology`
  2. `Yellow River historical course shifts 602 BCE Huzi dike breach 132 BCE Yugong course hydrology`
  3. `Dujiangyan Zhengguo Canal Honggou Hangou Lingqu Baiqu ancient Chinese hydraulic engineering history`
  4. `Zhengguo Canal 246 BCE Honggou Hangou 486 BCE Lingqu 214 BCE Baiqu 95 BCE engineering parameters`
- **权威来源与 URL**：
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC11297131/`
  - `https://pmc.ncbi.nlm.nih.gov/articles/PMC12839523/`
  - `https://www.mdpi.com/2571-550x/3/3/23`
  - `https://www.mdpi.com/2073-4395/13/8/2130`
  - `https://en.wikipedia.org/wiki/Changes_in_the_course_of_the_Yellow_River`
  - `https://en.wikipedia.org/wiki/132_BC_Yellow_River_flood`
  - `http://www.chinaknowledge.de/History/Terms/huanghe.html`
  - `http://www.chinaknowledge.de/History/Terms/caoyun.html`
  - `https://whc.unesco.org/en/list/1001/`
  - `https://www.stdaily.com/web/English/2022-03/31/content_1882805.html`
  - `https://whc.unesco.org/en/tentativelists/5814/`
  - `https://digitalpaper.stdaily.com/http_www.kjrb.com/ywtk/html/2022-09/01/content_540983.htm?div=0`
  - `https://icid-ciid.org/award/his_details/54`
  - `https://unesdoc.unesco.org/ark:/48223/pf0000382790`
- **实证发现与规划影响**：
  - 证实 4.2 ka 为中国区域分化水文异动（北方干旱冷却与长江中下游巨洪并存）；锁定 602 BCE 宿胥口改道、132–109 BCE 瓠子决口夺淮 23 年（首堵失败）；精确量化邗沟（486 BCE）、鸿沟（~360 BCE）、都江堰（256 BCE，无坝鱼嘴/飞沙堰/宝瓶口+岁修）、郑国渠（246 BCE，126–150 km 淤灌洗碱 77,000 ha）与白渠（95 BCE）、灵渠（214 BCE，湘漓分水岭）及敖仓漕运。直接驱动 9 大流域地图与预烘焙河道态切换。

### R11（`H7`）— 古代战争后勤、外交盟誓、孙子五间与西汉阶级危机
- **领域**：军事、外交、谍战与阶级结构挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Sun Tzu Art of War five spies 乡间 内间 反间 死间 生间 logistics grain transport ratio Han Wudi Xiongnu`
  2. `Houma Covenant Tablets 侯马盟书 Warring States diplomacy hostages Hezong Lianheng Heqin tributary system Huhanye`
  3. `Han dynasty land concentration great families 豪强 限田 Dong Zhongshu Shi Dan Chen Sheng Wu Guang Dazexiang uprising slavery`
  4. `Heqin marriage alliance Han Xiongnu Huhanye tributary 51 BCE Hezong Lianheng Warring States diplomacy`
  5. `Emperor Ai of Han Shi Dan 7 BCE limit landholdings slaves 30 qing Western Han`
  6. `Qin Straight Road Zhidao Honggou Canal 360 BCE Wei Han logistics transport grain Xiongnu`
- **权威来源与 URL**：
  - `https://ctext.org/art-of-war/waging-war`
  - `https://ctext.org/text.pl?node=20987&if=en&show=parallel`
  - `https://zh.wikipedia.org/zh-cn/%E4%BE%AF%E9%A6%AC%E7%9B%9F%E6%9B%B8`
  - `https://www.dhi.ac.uk/projects/wenxian-covenant-texts/`
  - `http://www.chinaknowledge.de/Literature/Historiography/houmamengshu.html`
  - `https://www.researchgate.net/publication/389230862_Heqin_Policy_During_the_Western_Han_Dynasty_Contributed_Accidentally_to_the_Silk_Road_Trade_Development`
  - `http://www.chinaknowledge.de/History/Terms/heqin.html`
  - `https://en.wikipedia.org/wiki/Han%E2%80%93Xiongnu_wars`
  - `https://en.wikipedia.org/wiki/Xiongnu`
  - `http://english.cssn.cn/skw_research/history/202212/t20221201_5651486.shtml`
  - `https://www.mdpi.com/2073-445x/12/7/1361`
  - `https://en.wikipedia.org/wiki/Emperor_Ai_of_Han`
  - `https://en.wikipedia.org/wiki/Han_dynasty`
  - `http://www.chinaknowledge.de/History/Han/han-event.html`
  - `https://en.wikipedia.org/wiki/Chen_Sheng_and_Wu_Guang_uprising`
- **实证发现与规划影响**：
  - 锚定《孙子·作战》“百姓之费十去其七 / 近于师者贵卖”、五间（反间为枢纽）、石牛道/秦直道/武关道、342 BCE 马陵强弩与 ~307 BCE 胡服骑射、侯马 5,000+ 盟书朱书诅咒、198 BCE 四条和亲与 53/51 BCE 呼韩邪朝贡、209 BCE 大泽乡失期兵变与 7 BCE 汉哀帝/师丹限田限奴泄密流产。构筑军外谍与限田泄密博弈机制。

### R12（`H8`）— 去 AI 化物质文化：石色/水色、漆器简牍与曾侯乙双音编钟
- **领域**：视觉器物与声学遗产挖掘（`spec_miner_history_1`）
- **原样查询**：
  1. `Warring States inlaid gold silver bronze 错金银 Mawangdui Han lacquerware black red vermilion cloud motifs`
  2. `Han pictorial stones bricks 画像石 画像砖 Wu Liang Shrine Juyan Liye Han bamboo slip administrative document format clay seal 封泥`
  3. `traditional Chinese mineral pigments cinnabar azurite malachite ochre gamboge pine soot ink hex color art history`
  4. `Marquis Yi of Zeng Bianzhong 曾侯乙编钟 dual-tone acoustic twelve lü eight tones Bayin archaeology`
  5. `Han dynasty Yuefu Music Bureau 汉乐府 Xianghege Guchui ceremonial folk work chants acoustics history`
  6. `Juyan Han bamboo slips postal relay speed mail delivery clay seal fengni administrative document format`
  7. `Mawangdui lacquerware red black vermilion cloud scroll motifs Han dynasty aesthetics museum`
  8. `Bianzhong Marquis Yi Zeng acoustic dual tone minor third major third eight sounds bayin instruments`
- **权威来源与 URL**：
  - `https://www.si.edu/exhibitions/chinese-art-warring-states-period-change-and-continuity-480-222-bc%3Aevent-exhib-1689`
  - `https://www.metmuseum.org/perspectives/cinnabar-vermilion`
  - `https://www.metmuseum.org/art/collection/search/40410`
  - `https://www.chinadaily.com.cn/a/202408/29/WS66cfcc22a31060630b925855_2.html`
  - `https://chinainstitute.org/gallery-exhibition/noble-tombs-at-mawangdui-art-and-life-in-the-changsha-kingdom-third-century-bce-to-first-century-ce%E9%A9%AC%E7%8E%8B%E5%A0%86%E6%B1%89%E5%A2%93%EF%BC%9A%E5%8F%A4%E9%95%BF%E6%B2%99%E5%9B%BD%E7%9A%84/`
  - `https://chiculture.org.hk/en/china-five-thousand-years/2137`
  - `https://soapubs.com/index.php/JLCS/article/download/3575/3234/10169`
  - `http://www.chinaknowledge.de/Literature/Historiography/juyanhanjian.html`
  - `https://www.chinadailyhk.com/hk/article/323469`
  - `https://mmea.hku.hk/chinese-painting-pigments/`
  - `https://kiln-ink.com/journal/chinese-painting-mineral-pigments-guide`
  - `https://www.gia.edu/gems-gemology/fall-2022-gems-on-canvas`
  - `https://www.unesco.org/en/memory-world/suizhou-bianzhong-marquis-yi-zeng`
  - `https://en.wikipedia.org/wiki/Bianzhong_of_Marquis_Yi_of_Zeng`
  - `https://smarthistory.org/tomb-of-marquis-yi-of-zeng-ambition/`
  - `https://www.britannica.com/topic/Yuefu-ancient-Chinese-agency`
  - `http://www.chinaknowledge.de/Literature/Poetry/yuefu.html`
- **实证发现与规划影响**：
  - 锁定不透明`石色`（朱砂/石青/石绿/赭石/雄黄）+ 半透明`水色`（花青/藤黄/松烟墨）、战国错金银、马王堆黑朱云气漆器（1,017 件）、汉画像石拓片、居延/悬泉简牍与`封泥`、曾侯乙 64–65 件双音编钟（正/侧鼓音相差大/小三度、快速衰减、十二律）及汉乐府相和歌/鼓吹乐。构筑整套去 AI 化视听宪章。

### R13（`T1`）— 中国多尺度地图建模与空间数据结构
- **领域**：渲染与空间架构（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `"HydroSHEDS" OR "HydroRIVERS" China river basin DEM SRTM simplification TopoJSON game map`
  2. `Godot 4 grand strategy map province lookup texture clipmap terrain seamless zoom LOD`
  3. `"Clausewitz" OR "Victoria 3" OR "Imperator" grand strategy map province ID texture border rendering shader`
- **权威来源与 URL**：
  - `https://forum.godotengine.org/t/devlog-01-rendering-an-8k-2-787-province-grand-strategy-map-in-godot-4-8-forward-16-bit-id-map-dual-1d-luts/148909`
  - `https://www.intel.com/content/www/us/en/developer/articles/technical/optimized-gradient-border-rendering-in-imperator-rome.html`
  - `https://github.com/dementive/gsg`
  - `https://plugins.qgis.org/plugins/HydroSHEDS_Downloader/`
  - `https://plugins.qgis.org/plugins/watershed_delineator/`
  - `https://plugins.qgis.org/plugins/tags/flow-accumulation/`
  - `https://www.reddit.com/r/godot/comments/1q94zbt/infinite_procedural_clipmap_terrain_using/`
- **实证发现与规划影响**：
  - 确立离线 HydroSHEDS/MERIT-Hydro -> TopoJSON -> 16-bit `RG8` 省县 ID 图（无损/Nearest/无 Mipmap）+ 双 1D `4096×1` 状态 LUT（`< 0.3 ms` 切透镜）+ 5-pass JFA 疆界渐变带 + 7-ring GPU Clipmap；经 Wave 2 裁定硬锁 `4096×2048` 与相对偏移 `(dx,dy)+128` JFA 根治 8px 锯齿与 8K OOM。

### R14（`T2`）— 3D 资产管线、OBJ/MTL 治理与 glTF 2.0 现代化
- **领域**：3D 管线与资源压缩（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `Godot 4 OBJ MTL import warning "material" OR "Ka" OR "Ns" OR "unsupported" fix glTF 2.0`
  2. `Godot 4 glTF 2.0 KTX2 Basis Universal meshopt Draco compression VRAM MultiMeshInstance3D LOD`
  3. `Godot 4 GL Compatibility renderer limitations MultiMeshInstance3D texture atlas HLOD mesh LOD`
- **权威来源与 URL**：
  - `https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html`
  - `https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html`
  - `https://docs.godotengine.org/en/stable/tutorials/3d/3d_rendering_limitations.html`
  - `https://docs.godotengine.org/en/4.7/engine_details/architecture/internal_rendering_architecture.html`
  - `https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html`
  - `https://compress-glb.com/blog/draco-vs-meshopt/`
  - `https://www.strayspark.studio/blog/godot-3d-optimization-guide-2026`
- **实证发现与规划影响**：
  - 证实 Godot 4 **不原生支持** Draco/Meshopt glTF 扩展，而是在导入未压缩 `.glb` 时内置 `meshoptimizer` 自动生成 LOD；`gl_compatibility` 硬上限 `<= 4096×4096`；`MultiMeshInstance3D` + `VisibilityRange` HLOD 降 Draw Call。直接确立 100% `.glb` 迁移与 `<= 4096` 铁律。

### R15（`T3`）— 去 AI 化风格着色器、河湖水文特效与迷雾
- **领域**：着色器与 VFX 架构（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `Godot 4 stylized Chinese ink wash shan shui watercolor shader GL Compatibility spatial canvas_item`
  2. `Godot 4 river water shader flow map silt flood depth foam GL Compatibility no depth texture`
  3. `Godot 4 parchment paper fog of war shader strategy map cartographic outline fwidth`
- **权威来源与 URL**：
  - `https://vav-labs.com/blog/godot-2d-water-depth-maps-and-bathymetry/`
  - `https://godotshaders.com/shader/2d-fog-of-war-smooth-or-pixel-dithered-edges-explored-areas-stay-dim/`
  - `https://www.reddit.com/r/godot/comments/1vvixhn/free_stylized_water_in_godot_4_shoreline_foam_and/`
  - `https://www.reddit.com/r/godot/comments/1w3gycq/the_water_vanished_on_one_godot_renderer_one/`
  - `https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/canvas_item_shader.html`
  - `https://generalistprogrammer.com/tutorials/godot-4-shaders-tutorial`
  - `https://csaf.itch.io/cartography-godot/devlog/1724466/cartography-godot-4-is-live-a-map-that-draws-itself-as-the-player-explores-in-48-styles`
- **实证发现与规划影响**：
  - 规避 `hint_depth_texture` 在 `gl_compatibility` 上的失效与深度拷贝卡顿，采用 CPU/GPU 同源 `2048×1024 RGBA8` `flow_bathymetry_map`；继承 `alluvium.gdshader` 的 `valley_ink` 与 `fwidth` 笔墨基因，配套 `silk_fog_of_war.gdshader` 帛书迷雾。

### R16（`T4`）— 渲染性能、着色器预热与多线程桥接预算
- **领域**：渲染性能与 `godot-rust` 并发（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `Godot 4 GL Compatibility rendering performance optimization draw calls MultiMesh frustum occlusion culling`
  2. `godot-rust gdext multithreading background worker thread rayon RenderingServer frame budget`
  3. `Godot 4 shader precompilation pipeline cache stutter GL Compatibility OpenGL ANGLE`
- **权威来源与 URL**：
  - `https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html`
  - `https://github.com/godotengine/godot-proposals/issues/12119`
  - `https://store.godotengine.org/asset/robolabgs2/shader-stutter-tracker/`
  - `https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html`
  - `https://docs.godotengine.org/en/latest/tutorials/3d/occlusion_culling.html`
  - `https://github.com/godotengine/godot-proposals/issues/10669`
  - `https://github.com/aleksandrovskoye/godot-rust-crowd-manager`
  - `https://godot-rust.github.io/gdnative-book/faq/multithreading.html`
- **实证发现与规划影响**：
  - 证实 Godot 4.7 Ubershader 预编译对 `gl_compatibility` **零生效**，必须部署加载期 1–3 帧视锥遮挡预热台；`MultiMesh` 不做逐实例视锥剔除，必须按 16–32 流域分块；`rayon` 严禁跨线程调 `RenderingServer`，改由主线程 `< 1.5 ms` 批量上传二进制 `PackedByteArray`。

### R17（`T5`）— Godot 4.7.2 动态自适应音频与八音声景架构
- **领域**：动态音频引擎（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `Godot 4 "AudioStreamInteractive" "AudioStreamSynchronized" adaptive music stems crossfade beats`
  2. `Godot 4 "AudioStreamGenerator" OR "AudioEffect" procedural spatial audio Bus mixer LUFS`
  3. `Chinese pentatonic eight-tone "八音" adaptive game music vertical remixing horizontal resequencing stems`
- **权威来源与 URL**：
  - `https://github.com/hyprtuna/divisi`
  - `https://store.godotengine.org/asset/hyprtuna/divisi/`
  - `https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/main/skills/disciplines/audio-design/references/adaptive-music.md`
  - `https://docs.godotengine.org/en/3.1/tutorials/audio/audio_buses.html`
  - `https://en.wikipedia.org/wiki/Music_of_China`
- **实证发现与规划影响**：
  - 查实 Godot 4.7.2 `AudioStreamInteractive` 存在 `#94538/#99384/#110216/#81542` 爆音/循环缺陷；改用双卡座 `AudioStreamSynchronized` + 硬件音频设备时钟小节量化器（10 分钟漂移 `< 0.04s`），配合高度耦合 LPF、单声道 3D 空间声源与 `-16/-20/-18 LUFS` / `<= -1.0 dBTP` 响度锁。

### R18（`T6`）— 确定性大战略仿真、双缓冲守恒账本与双版本存档
- **领域**：确定性仿真与持久化（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `deterministic grand strategy simulation Rust double-buffered tick conservation invariant ledger`
  2. `deterministic RNG PCG64 BLAKE2b cross-platform floating-point vs fixed-point i128 simulation Rust`
  3. `SQLite Zstd schema versioned save migration game state snapshot rollback verification Rust`
- **权威来源与 URL**：
  - `https://www.polarsignals.com/blog/posts/2025/07/08/dst-rust`
  - `https://s2.dev/blog/dst`
  - `https://github.com/cosgunhalil/Tickwise`
  - `https://crustyengineer.com/blog/semantic-types-for-money-in-rust-with-fastnum/`
  - `https://docs.rs/rand_pcg/latest/rand_pcg/type.Pcg64.html`
  - `https://adamdjellouli.com/articles/standard_of_iron/save_load_system`
  - `https://docs.rs/r_engine_save/latest/r_engine_save/`
  - `https://lib.rs/crates/version-migrate`
- **实证发现与规划影响**：
  - 确立 7 相位双缓冲固定序管线（每笔粮资转移记双录 `LedgerEntry(phase_id)`，清零 `+992,000g` 归因缺口）、语义固定点整数包装（`i64`/`i128` + `BTreeMap`）与 `PRAGMA user_version` + `sim_snapshot_version` 双版本原子持久化（经 Wave 2 裁定统一收口于现有 `SaveVaultV3`）。

### R19（`T7`）— 政治博弈、阶级推理、整数 MCF 物流与 AI 规划算法
- **领域**：核心仿真与 AI 算法（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `grand strategy AI Utility AI GOAP coalition bargaining scoring Victoria 3 Europa Universalis diplomacy`
  2. `min-cost max-flow successive shortest path Rust logistics supply network bottleneck scheduling`
  3. `Bayesian inference factor graph hidden intent faction class conflict game AI multi-agent equilibrium`
- **权威来源与 URL**：
  - `https://vic3.paradoxwikis.com/Diplomacy`
  - `https://vic3.paradoxwikis.com/Diplomatic_play`
  - `https://cp-algorithms.com/graph/min_cost_flow.html`
  - `https://jeffe.cs.illinois.edu/teaching/algorithms/notes/G-mincostflow.pdf`
  - `https://learngraphtheory.org/articles/graph-theory-supply-chain-optimization.html`
  - `https://arxiv.org/html/2411.07362v2`
  - `https://camplab.ai/bayesian-social-deduction/`
  - `https://arxiv.org/html/1809.08146v1`
  - `https://www.ecb.europa.eu/pub/pdf/scpwps/ecb.wp2678~d03bdde9c8.en.pdf`
- **实证发现与规划影响**：
  - 确立整数 SSP（Johnson 势能）求解渡口/漕运运力与影子粮价（经 Wave 2 压测收敛为 216 节点 2 层优先单商品 SSP + Tier-3 Hamilton 残余分配 `<= 0.8 ms/季`）；确立确定性整数对数似然比（bps）3 轮阻尼因子图（GRAIL 模式）实现零偷窥阶级/反谍推理；透明效用外交评分。

### R20（`T8`）— 自动化对抗测试、视觉回归与无头浸泡验证
- **领域**：自动化 QA 与 CI 门禁（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `Rust proptest conservation invariant soak testing deterministic replay diffing game simulation`
  2. `Godot 4 headless automated testing CI visual regression screenshot diff SSIM perceptual hash`
  3. `Godot 4 CI headless Xvfb Mesa llvmpipe screenshot visual regression test GitHub Actions`
- **权威来源与 URL**：
  - `https://proptest-rs.github.io/proptest/proptest/failure-persistence.html`
  - `https://qaskills.sh/blog/rust-proptest-property-testing-guide-2026`
  - `https://antithesis.com/docs/resources/deterministic_simulation_testing/`
  - `https://s2.dev/blog/dst`
  - `https://github.com/gamedev-skills/awesome-gamedev-agent-skills/blob/main/skills/godot/godot-gdscript-headless-testing/SKILL.md`
  - `https://github.com/MikeSchulze/gdUnit4-action`
  - `https://delta-qa.com/en/blog/how-screenshot-comparison-works-complete-guide/`
  - `https://testingbot.com/resources/courses/visual-regression-testing/visual-tests-in-github-actions`
- **实证发现与规划影响**：
  - 揭示 Godot `--headless` 报错仍默认 `exit 0` 的假绿陷阱，强制自定义失败计数 `quit(1)` 与冷缓存 `--import` 零警告门禁；确立 Rust `proptest` DST + 24,000 季浸泡 + 固定 Linux 容器 Xvfb/Mesa `SSIM >= 0.992` 双作业视觉回归 CI。

### R21（`T9`）— 深度核验：Godot 4 OBJ/MTL C++ 警告源码与 Basis Universal 贴图规范
- **领域**：引擎底层源码与显存压缩核验（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `"resource_importer_obj.cpp" OR "OBJ" "Ka" "ambient" warning Godot 4 MTL`
  2. `site:docs.godotengine.org "Basis Universal" "VRAM Compressed" importing images`
  3. `site:github.com/godotengine/godot "resource_importer_obj.cpp" OR "obj_importer" "Ka" OR "material" warning`
- **权威来源与 URL**：
  - `https://github.com/godotengine/godot/issues/28203`
  - `https://github.com/godotengine/godot/issues/81555`
  - `https://github.com/godotengine/godot/issues/96774`
  - `https://github.com/godotengine/godot/issues/48265`
  - `https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_images.html`
  - `https://docs.godotengine.org/en/4.7/classes/class_resourceimportertexture.html`
- **实证发现与规划影响**：
  - 坐实 `resource_importer_obj.cpp` `_parse_material_library` 对每行 `Ka` 报警告（12×7=84）及 `#81555` `.obj` 冷缓存贴图竞态；确立 `.import` 分类铁律：ID/LUT 强制 `Lossless + Nearest + No Mipmaps`，3D ORM 图集用 `VRAM Compressed / Basis Universal`（4:1–6:1 省显存），法线用 `RG`（RGTC）。

### R22（`T10`）— 深度核验：Terrain3D 兼容性、八音考古锚点与宏观均衡模型
- **领域**：第三方插件取舍与音画/经济锚定（`spec_miner_tech_rendering_1`）
- **原样查询**：
  1. `"bayin" OR "eight sounds" Chinese traditional music instruments bianzhong qing guqin xun game audio`
  2. `macroeconomic agent-based model tax inflation unrest grain price equilibrium strategy game simulation`
  3. `Godot 4 Terrain3D OR clipmap heightmap splatmap GL Compatibility renderer support`
- **权威来源与 URL**：
  - `https://terrain3d.readthedocs.io/en/latest/docs/platforms.html`
  - `https://store.godotengine.org/asset/tokisangames/terrain3d/`
  - `https://learninglink.oup.com/access/content/carlin-soskice-financial-student-resources/carlin-soskice-financial-excel-based-macroeconomic-simulator`
  - `https://en.wikipedia.org/wiki/Music_of_China`
- **实证发现与规划影响**：
  - 否决引入外部 C++ `Terrain3D` 第二 GDExtension（避免 Linux/Windows MSVC 双矩阵构建漂移），采用轻量自研 Clipmap + 双尺度河埠箱庭；锚定贾湖骨笛（~9000 BP）、河姆渡/半坡陶埙（~7000 BP）、周代八音与汉乐府解锁节点。

### R23（`G1`）— 大战略政治、POP 与阶层标杆研究（EU5 / Vic3 / Imperator / CK3）
- **领域**：大战略机制对标（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"Tinto Talks" "Project Caesar" "Control" "Proximity" "Estates" paradox`
  2. `"Victoria 3" "Interest Groups" "law enactment" critique OR postmortem OR "micro-fatigue" OR "modifier bloat"`
  3. `"Imperator: Rome" postmortem senate characters pops failure OR lessons`
  4. `"Crusader Kings 3" schemes "vassal contracts" court game design analysis`
- **权威来源与 URL**：
  - `https://store.steampowered.com/news/app/3450310/view/716796267953389687`
  - `https://eu5.paradoxwikis.com/Tinto_talks`
  - `https://acoup.blog/2022/09/23/collections-teaching-paradox-crusader-kings-iii-part-iia-rascally-vassals/`
  - `https://www.reddit.com/r/victoria3/comments/13rnaoq/i_like_the_law_enactment_rework/`
  - `https://www.reddit.com/r/paradoxplaza/comments/u5omkk/imperator_was_one_qol_update_away_from_being_a/`
  - `https://www.reddit.com/r/paradoxplaza/comments/1burzv1/tinto_talks_6_april_3rd_2024/`
- **实证发现与规划影响**：
  - 吸收 EU5 河道优先 Proximity/Control、未控财富透镜与守恒漏税归阶层（叛乱有真实资产武装）；规避 Vic3 十五年干等 RNG 立法与 Imperator 同名人物汤；吸收 CK3 官僚“资望/才干/忠诚”三难任命。

### R24（`G2`）— 中国历史策略与季节后勤标杆（TW3K / Hegemony III / Frostpunk 2 / Manor Lords / Oriental Empires）
- **领域**：物流与朝议对标（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"Total War: Three Kingdoms" Guanxi diplomacy espionage "food" game design analysis OR dev blog`
  2. `"Hegemony III" "supply lines" river logistics game design`
  3. `"Frostpunk" OR "Frostpunk 2" "Book of Laws" OR council edict consequences game design analysis`
  4. `"Manor Lords" seasonal logistics bottleneck city builder design analysis`
  5. `"Frostpunk 2" council negotiation law voting factions promises game design`
  6. `"Oriental Empires" game design review mechanics Chinese history strengths flaws`
- **权威来源与 URL**：
  - `https://totalwar.fandom.com/wiki/Total_War:_Three_Kingdoms`
  - `https://en.wikipedia.org/wiki/Hegemony_(video_game_series)`
  - `https://hegemony.fandom.com/wiki/Map`
  - `https://frostpunk-2.game-vault.net/wiki/Council`
  - `https://dotesports.com/frostpunk/news/frostpunk-2-how-to-set-and-replace-laws`
  - `https://www.rockpapershotgun.com/frostpunk-2-review`
  - `https://historymedieval.com/manor-lords-how-accurate-is-its-medieval-world/?print=print`
  - `https://steamcommunity.com/app/1363080?snr=1_2108_9__2107`
  - `https://www.rockpapershotgun.com/oriental-empires-review-early-access`
  - `https://explorminate.org/early-impression-oriental-empires/`
  - `https://www.gamesradar.com/best-4x-games/`
- **实证发现与规划影响**：
  - 吸收 Hegemony III “兵可涉滩、粮须桥渡”与冬封航道规则、Frostpunk 2 有限`朝议允诺`（每派 <=1、全国 <=3）、Manor Lords 农时季节轮作、TW3K 透明交易估值；引以为戒 Oriental Empires 麻将式换皮数值科技树与 Frostpunk 2 缺委任微操疲劳。

### R25（`G3`）— 阶级斗争、社会推理与秦汉上计宫廷博弈
- **领域**：政治推理与审计法制（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"Shadow Empire" OR "Suzerain" OR "Old World" political factions court intrigue hidden agendas game design`
  2. `"土地兼并" OR "上计" OR "秦汉" 制度 博弈 策略游戏 设计 OR 汉代财政 徭役 农民起义 机制`
  3. `"上计制度" 秦汉 户籍 考核 财政 土地兼并 隐匿人口`
- **权威来源与 URL**：
  - `https://www.lishiyushehui.cn/statics/article/attachment/202301/Q5mGiF38WbunycGx.pdf`
  - `https://tjj.fujian.gov.cn/ztzl/tjzs/tjls/201210/t20121024_44252.htm`
  - `https://store.steampowered.com/app/2352340/Suzerain_Kingdom_of_Rizia/`
  - `https://files.libcom.org/files/2026-05/6.%E3%80%8A%E8%A6%81%E7%B4%A0%E7%9A%84%E6%9E%B7%E9%94%81%E3%80%8BV6.pdf`
- **实证发现与规划影响**：
  - 确立《效律》“禾羸入官 / 不备论罪”、《田律》急递雨泽灾情、`八月算民`与行政发包下的豪强隐户机制；构建“真实态 vs 上计申报态”双账本推理查案闭环。

### R26（`G4`）— 深度法度、五铢币制与《盐铁论》二阶后果
- **领域**：经济法案与制度反噬（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"盐铁论" 桑弘羊 均输 平准 政策 经济机制 汉武帝 财政`
  2. `"百家争鸣" 制度 思想 辩论 法家 儒家 墨家 道家 策略游戏 机制设计`
  3. `"Victoria 3" OR "Frostpunk 2" "second-order" OR "unintended consequences" law policy simulation game design`
  4. `"五铢钱" 私铸 通货膨胀 货币改革 秦半两 西汉 经济史`
- **权威来源与 URL**：
  - `https://zh.wikipedia.org/zh-cn/%E6%B1%89%E6%AD%A6%E5%B8%9D%E5%B8%81%E5%88%B6%E6%94%B9%E9%9D%A9`
  - `https://zh.wikipedia.org/zh-cn/%E4%BA%94%E9%93%A2`
  - `https://post.m.smzdm.com/p/aqzeldnk/`
  - `https://grasp.study/courses/8694ebb4-8fb3-45c1-92d2-8493500797d6/modules/d78b58eb-7d42-4ebe-bbed-d40f7a1922b4/lessons/d0706352-4553-40ed-8feb-14fcc54e563b`
  - `https://www.reddit.com/r/paradoxplaza/comments/1y5yvbz/victoria_3_feels_like_a_simulation_of_complexity/`
  - `https://www.reddit.com/r/StrategyGames/comments/1tbulzo/im_building_a_politicaleconomic_sim_where/`
  - `https://xmind.cn/mindmaps-gallery/zheng-zhi-xue-shi-wu-jiang-di-er-ban/mahSYE/`
- **实证发现与规划影响**：
  - 建构“钱重/名值”与私铸劣币驱逐良币通胀模型（五铢钱 vs 荚钱/大泉五十）、官营铁器“苦恶”二阶代价，以及展示真实人头/粮石变化而非黑盒百分比的因果提示规范。

### R27（`G5`）— 外交合纵、攻守兵法与孙子五间谍战体系
- **领域**：军外谍玩法对标（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"Hearts of Iron" "La Resistance" OR "Total War: Three Kingdoms" OR "Terra Invicta" espionage spy network counter-intelligence game design critique`
  2. `"Sun Tzu" "five kinds of spies" local inward converted doomed surviving intelligence strategy`
  3. `"Warring States" "Vertical and Horizontal" Hezong Lianheng hostages diplomacy ancient China`
  4. `大周列国志 玩法 机制 百家争鸣 朝贡 质子 评测`
- **权威来源与 URL**：
  - `https://sunapp.ai/books/the-art-of-war-by-sun-tzu`
  - `https://jsilva.blog/2018/08/27/book-summary-art-of-war/`
  - `https://www.kogakure.de/en/choho/`
  - `https://www.pcgamer.com/hearts-of-iron-4-la-resistance-preview/`
  - `https://www.reddit.com/r/Stellaris/comments/14yxrbp/is_espionage_kind_of_bad/`
  - `https://en.wikipedia.org/wiki/Hearts_of_Iron_IV`
  - `https://www.quora.com/During-the-Warring-States-period-why-didn-t-the-relatively-weaker-countries-form-a-balancing-coalition-to-contain-the-overpowered-Qin`
  - `https://www.quora.com/At-which-point-in-the-Qin-states-war-of-unification-that-the-remaining-warring-states-became-very-alarmed-by-Qins-progression-in-unifying-China`
  - `https://wiki.biligame.com/dzlgz/%E5%A4%A7%E5%91%A8%E5%88%97%E5%9B%BD%E5%BF%97%E8%90%8C%E6%96%B0%E5%BF%85%E7%9C%8B%EF%BC%81%E8%83%8E%E6%95%99%E7%BA%A7%E6%96%B0%E6%89%8B%E6%94%BB%E7%95%A5%E5%B8%A6%E4%BD%A0%E8%BD%BB%E6%9D%BE%E4%B8%8A%E6%89%8B%EF%BC%81`
  - `https://www.taptap.cn/moment/388830326928967833`
- **实证发现与规划影响**：
  - 吸收孙子五间`神纪`协同与置信度衰减、反间双面反杀、战国合纵连横前后排负担不均的囚徒困境、范雎`远交近攻`控制连续性及六国遗民`复国主义`防无脑吞并机制；规避 HoI4/Stellaris 琐碎点按钮谍战。

### R28（`G6`）— 游戏美术、UI、文案与系统的去 AI 化工艺标准
- **领域**：去 AI 化质量标准（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"AI slop" video games UI writing art critique generic LLM prose "dark mode" neon OR tailwind OR glossy 3D`
  2. `"Pentiment" OR "Old World" OR "Total War: Three Kingdoms" historical UI design diegetic ink wash calligraphy craft`
  3. `"modifier bloat" OR "+2%" strategy game design critique "meaningful choices" Soren Johnson OR Sid Meier OR Paradox`
  4. `"procedural" OR "AI generated" 3D textures "plastic" glossy PBR critique game art realism roughness micro-detail`
  5. `"AI writing" OR "LLM prose" video games critique "delve" OR "tapestry" OR "generic" narrative design`
  6. `"Pentiment" UI typography manuscript historical authenticity Josh Sawyer interview OR GDC`
- **权威来源与 URL**：
  - `https://arxiv.org/html/2409.14509v4`
  - `https://www.agensi.io/skills/anti-slop-web-design`
  - `https://www.skillsdirectory.com/skills/nexus-substrate-ui-ux-design`
  - `https://github.com/miqdadbadjuber/anti-slop`
  - `https://www.reddit.com/r/ClaudeCode/comments/1x3go5l/any_tips_on_making_a_uiux_frontend_not_look_like/`
  - `https://geturna.com/en/guides/physically-based-rendering`
  - `https://www.tripo3d.ai/blog/what-are-pbr-textures`
  - `http://www.designer-notes.com/category/columns/`
  - `https://www.reddit.com/r/civ/comments/11m4uwn/why_you_wont_get_the_ai_you_think_you_want_from/`
  - `https://www.reddit.com/r/Games/comments/z2iwe3/pentiment_has_been_out_for_a_week_what_are_your/`
- **实证发现与规划影响**：
  - 形成四层去 AI 化 CI 门禁：UI 器物色板（禁暗夜霓虹/圆角 SaaS/Inter）、前现代高哑光 PBR（粗糙度 `0.72–0.96`，去光照 Albedo）、`史笔简牍体` + `Warn->Verify->Audit` 反紫文校验、机械指纹去重。

### R29（`G7`）— 2,000+ 非冗余、零注水升级条目的数据驱动架构
- **领域**：升级分类与数据驱动模式（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"modifier stacking" OR "stat bloat" OR "number bloat" strategy game design "meaningful" upgrades OR tech tree`
  2. `"data-driven" game architecture "tag system" OR "gameplay ability system" OR "effect schema" strategy game design`
- **权威来源与 URL**：
  - `https://www.reddit.com/r/4Xgaming/comments/1vok7l6/stop_this_numberwangery/`
  - `https://www.reddit.com/r/EU5/comments/1tpapdh/more_complexity_scope_and_realism_dont/`
  - `https://tomlooman.com/unreal-engine-gameplaytags-data-driven-design/`
  - `https://dev.epicgames.com/documentation/unreal-engine/gameplay-ability-system-for-unreal-engine`
  - `https://github.com/LiGameAcademy/godot_ability_system/blob/main/README.md`
  - `https://github.com/Yuki001/game-dev-skills/blob/main/skills/game-architect/references/system-skill.md`
- **实证发现与规划影响**：
  - 确立 `Tag + Hook(<=48 原子算子) + Counterweight + Cue` Schema v4.0 替代扁平标量表，经 Wave 2 对抗挤水分后定案为 4 支柱 / 22 类 / **2,120 项** 硬核升级总表与五大 CI 静态门禁。

### R30（`G8`）— 六千年节奏、尺度跃迁与王朝治乱循环设计
- **领域**：跨纪元演进与防后期疲劳（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"Old World" Soren Johnson orders system late-game micromanagement 4X design interview OR postmortem`
  2. `"4X" "late game" micromanagement "slog" OR "fatigue" solutions automation delegation era transitions "Humankind" OR "Civilization VII" OR "Stellaris"`
  3. `"dynastic cycle" grand strategy game mechanics collapse reformation "Mandate of Heaven" EU4 OR Crusader Kings OR Oriental Empires`
- **权威来源与 URL**：
  - `https://www.designer-notes.com/2021/08/`
  - `http://www.designer-notes.com/category/mohawk/`
  - `https://www.ign.com/articles/civilizations-past-and-future-as-told-by-its-lead-designers`
  - `https://www.reddit.com/r/IAmA/comments/gftr6m/i_am_soren_johnson_designerprogrammer_of_old/`
  - `https://acoup.blog/2026/10/02/teaching-paradox-hearts-of-iron-iv-part-iiia-focusing-on-politics/comment-page-1/`
  - `https://ck3.paradoxwikis.com/Patch_1.18`
  - `https://ck3.paradoxwikis.com/Situation`
  - `https://store.steampowered.com/news/posts/?feed=steam_community_announcements&appids=1158310&enddate=1755172762`
  - `https://www.reddit.com/r/4Xgaming/comments/1p2h2kk/what_do_you_think_are_currently_missing_in_the_4x/`
  - `https://www.reddit.com/r/4Xgaming/comments/1ipnixb/you_have_5_years_100_million_dollars_and_full/`
- **实证发现与规划影响**：
  - 融合 Old World 有限`政令额度`、严禁 Civ 7 式硬重置、CK3 *All Under Heaven* 五态`治乱循环`与朝贡册封、ACOUP 反“一键翻意识形态”代际惯性原则。

### R31（`G9`）— 深度核验：EU5 水运控制漏税与 Vic3 四阶政治运动外溢
- **领域**：控制力经济学与政治运动机制（`spec_miner_gamedesign_1`）
- **原样查询**：
  1. `"Europa Universalis V" OR "Project Caesar" "Control" "Proximity" river road maritime calculation Tinto Talks`
  2. `"Victoria 3" "Political Movements" 1.8 rework activism radicalism vs Interest Groups dev diary`
- **权威来源与 URL**：
  - `https://store.steampowered.com/news/app/3450310/view/518611248440411849`
  - `https://eu5.paradoxwikis.com/Patch_1.1`
  - `https://steamdb.info/patchnotes/21037470/`
  - `https://steamcommunity.com/app/3450310/allnews/`
  - `https://store.steampowered.com/news/app/529340/view/4704663339697611101`
  - `https://www.reddit.com/r/victoria3/comments/1fkllau/victoria_3_dev_diary_128_political_movement_rework/`
  - `https://www.reddit.com/r/victoria3/comments/1mq1itt/victoria_3_dev_diary_154_imagined_communities/`
- **实证发现与规划影响**：
  - 落地 100% 守恒控税漏税方程（`国税 + 豪强隐漏 = 100% 剩余`）、下游水运优先于驰道、玩家自定义启发式`郡守委任宪章`、治理懈怠（Complacency）与含跨境外溢及抗命度（Obstinance）的四阶政治/复国运动。
