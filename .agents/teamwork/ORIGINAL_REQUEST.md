# Original User Request

## Initial Request — 2026-12-30T11:59:29Z
【规划阶段任务——请仅做研究、博弈与规划，严禁直接修改代码仓库】
需求：
继续开发这个游戏（仓库 `/home/antigravity/liuzhide666/Humanity-Ten-Millennia`，当前 `main` 在 `4d23d1b` v3.0.0，远端 `origin/feat/river-live` 在 `734c0766` V3.1 dev.2「四时百工」，并附有用户提交的《河梁之约》V3.2 研究提案与已验证复核包 `HTM_V3.2_River_Compact_Evidence.zip`），先多轮搜索，至少 20 轮搜索，请博弈，然后给我规划一个去 AI 化、升级画质、升级玩法、升级机制、升级算法等大部分内容的大型游戏。这次推进进度要进化到封建时期，也就是从公元前 6000 年一直到公元元年吧，就这样的一个历程。
1. 地图更新：更新地图、扩大地图，先注重于中国；
2. 视听与渲染：优化音效、动效、特效、UI 界面、地图建模、3D 建模、贴图，还有性能渲染；
3. 玩法与机制：丰富完善玩法机制、政治博弈、军事行动、经济法案、法律国策、科技发展、文化发展、思想辩驳、政令政案，以及阶级博弈斗争推理，以及外交、军事行动、特工行动、国家政策等等；
4. 升级条目：全部进行丰富完善，要求至少达到 2000 个不同条目的升级，包括但不限于内容玩法、画面机制的优化美化、算法等等。

期望：
先给我一个大概 5000 字到 1 万字的详尽具体规划 plan，结合《河梁之约》V3.2 研究提案中的真实工程底座（P0 跨季账本与续局修复、+992,000g 赈粮相位归因、双联木契与渡口运力竞争、局部三维河埠与 84 条 MTL 警告治理、对抗性验收矩阵）以及 6000 BCE—1 CE 中国从晚石器到西汉封建盛期的宏观演进，经多视角博弈评估后输出可执行、可验证、去 AI 味、零堆砌的顶层架构与实施计划。请严格遵循只规划不改代码原则，等待用户审批。

## Follow-up — 2026-12-30T23:06:36Z
同意，开始执行

以下为本会话已获用户审批通过的完整上下文与执行基线（原封引用）：
- 仓库路径：/home/antigravity/liuzhide666/Humanity-Ten-Millennia（Git 使用 objectformat = sha256，当前受控树 main @ 4d23d1b，v3.0.0）
- 唯一开发起点：origin/feat/river-live（734c0766，V3.1 dev.2「四时百工」；启动时执行 `git fetch origin feat/river-live && git checkout -b feat/v4-china-feudal 734c0766`）
- 已审批主规划文档：/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/e685a257-88cd-446a-87ef-bdab8d4265f3/v4_china_feudal_master_plan.md
- 配套证据与博弈全录：
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/search_ledger.md（31 轮 / 250 独立 URL）
  - /home/antigravity/liuzhide666/Humanity-Ten-Millennia/.agents/teamwork/teamwork_preview_orchestrator_planning_1/debate_record.md（四方对抗博弈与 8 项硬性否决权）
  - /home/antigravity/upload/bd88f252-6525-47f5-ad7e-8d2a92cd2f29/HTM_V3.2_River_Compact_Evidence.zip（56 文件，55/55 SHA-256 已验）
- 用户对规划第九节 4 项决策全部回复“同意，开始执行”，采用以下已确立的工程默认值推进：
  1. 以 `734c0766` 为起点按 Phase 0 -> Phase 1 -> Phase 2 -> Phase 3 -> Phase 4 渐进实施，每期保持可编译、可测试、全绿；
  2. 替换第 12 个穿帮模型 `ziggurat_temple.obj`：Phase 0 替换为无压缩 `.glb` 的「良渚玉琮祭坛」（`liangzhu_jade_altar.glb`），「陶寺观象台」随 Era 2 模块化套件补入；
  3. 《八音》音频管线：优先引入可审计、CI 可复验的 CC0/公有领域真实录制器乐包（骨笛/埙/编磬/瑟/鼓）并在无外网/离线环境下提供高质预烘焙采样与曾侯乙双音编钟物理模态合成回退（彻底禁用正弦波、白噪声与尾部归零断层，禁用存在缺陷的 `AudioStreamInteractive`，改用双卡座 `AudioStreamSynchronized`）；
  4. 按 Phase 0 -> Phase 4 渐进推进，完整实现并验证 2,120 项非冗余全栈升级（玩法 1,560 + 视听/3D/UI 276 + 声景 114 + 算法/QA 170）、5 大防作弊 CI 门禁（`G-UNIQ` / `G-CHRON` / `G-CONS` / `G-ENG` / `G-DEAI`）以及 10 条对抗性验收红线（`A1–A10`），在正式交付前必须通过至少 3 席独立只读审核代理的全面验收与修复闭环。
- 环境与冻结契约红线：
  - 严禁修改冻结科学内核：`crates/civ-core/`（`Ruleset::FrozenV251`、`MODEL V2.5.1`、`RNG V1`）、`SAVE V2`、`valley_012/` 19 个 GLB 与 `WelcomeV2Millennia` 节点名；
  - 严守 `tools/check_module_graph.py` 依赖图边界、零 `#[allow]`、零 `HashMap`/`HashSet` 非确定性、零伪造填充字节；
  - 严禁直接在 VM 内用 `gh release create` 上传 release 资产（代理返回 HTTP 401）；如需发布 GitHub Release，必须经 PR 合入或 GitHub Actions `github.token` 工作流完成；
  - 请先检查本机 Rust/Cargo/Godot 4.7.2/Python 工具链与离线依赖可用性，优先按 Phase 0 彻底闭环（`+992,000 g` 跨季归因与八相位双录 `FoodBook`、`SaveVaultV3` + `v3_cmd_log` + `state_digest_v2`、`START_YEAR=-6000`、`cargo vendor`/缓存修复、`11+1` `.glb` 清零 84 条 `Ka` 警告、`river_ci_client.py` 拦截 `WARNING:`、`map_reliefs` 写入 `export_presets.cfg`、导出包冒烟 `exit 124` 根治），再按 Phase 1 -> 2 -> 3 -> 4 推进并留存可核验的真实测试、导入、构建、浸泡与审核证据。
