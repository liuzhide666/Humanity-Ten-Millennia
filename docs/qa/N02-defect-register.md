# N02 缺陷登记

| 项目 | 执行状态 | 门禁 |
| --- | --- | --- |
| QA-N01BC-01 注册表与有效配置绑定 | FIX_IMPLEMENTED · Linux 正反例通过，Windows 18 个反例均在模拟前拒绝 | P0 · 待独立复验 |
| QA-N01BC-02 至 QA-N01BC-09 | 继承验收登记及原编号 | 逐项复核前保留既有状态 |
| ELF 构建身份 | 保存构建路径、参数、可执行文件及轨迹校验的真实差异 | 字节、行为、源码分别验收 |
| Windows 10/11 洁净运行及物理设备 | BLOCKED · 待实际 Windows 环境 | ADR 硬门禁 1 |
| Windows MSVC 精确轨迹及随机协议 | FAIL · BENCH-02 第 954 季与 BENCH-03 合成场景第 128 季出现 1 ULP 差异。保留随机流和逐季度账本证据。 | ADR 硬门禁 2 |
| 精确 Windows 工具链 | PENDING · 已观测 MSVC 14.52.37025、cl 19.52.37029.0、Windows SDK 10.0.26100.0。正式工具链锁定和安装器待验证。 | ADR 硬门禁 3 |
| 16 线程压力 | DEFERRED_PENDING_HARDWARE | 实得可用硬件后测量 |
| 间歇长帧 | 保留真实 Linux 图形帧与回调耗时 | 定位主因前保持 OPEN |
| Web 归档规则 | 原归档引用及回退记录已在 N01-C 核验。GitHub 分支查询返回 protected=false。 | 待取得设置权限并实测规则 |
| SAVE V2 完整事务 | SQLite/Zstd 基准事务已有，产品存档及恢复在 N04 | QA2 原门禁保留 |
| C# 与 C++ 完整相同负载 | ARCHIVED_SCOPE_REDUCED_DEC_0010_R2 | 保留证据和回退能力 |

既有 QA1 科研缺陷和 QA2 全部 24 项门禁继续适用。

[Windows Server 2025 实测](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/48669532138)通过原生编译、Rust 单测、Godot 桥命令和 500 年终态检查。状态轨迹精确门禁记录失败。CI 运行器证据与洁净客户端、断网和物理机验收各自登记。ADR-001 仍为 `CONDITIONALLY_APPROVED_MAINLINE`。
