# ADR-001-SUPP-01 执行端承接回执

| 项目 | 登记 |
| --- | --- |
| 书面承接 | 2026 年 12 月 8 日，北京时间 |
| 决策记录 | ADR-001-SUPP-01 / DEC-0010-R2。依据本轮收到的独立验收端会签及启动指令 |
| 决策端 | 已书面批准 |
| 独立验收端 | 已完成有条件会签 |
| 执行端 | 本回执书面确认承接 |
| ADR-001 | `CONDITIONALLY_APPROVED_MAINLINE` |
| N02 | 有条件启动 |
| 产品目标 | GAME V0.1.0-native |
| QA2 | 保留 24 项门禁。正式产品发行待授权 |

执行端承接补充决议的七项决定及 T1、T2、T3 回退框架。Godot + Rust/gdext 是唯一优先研发主线。C++ 与 C# 保留只读源树、既有成果、依赖及回退入口，停止全量重复开发。开发与测试使用 Strict，候选及发布需验证 Balanced。禁止 experimental-threads 和 Disengaged。后台线程仅处理普通原生数据。

科研基线为 DEC-0009 / MODEL V2.5.1 / QA1 / RNG V1，模型身份 `HTM_V01_UNIFIED_ACCOUNTS_V251`，冻结提交 `9771183071bcfd264134fa59bbdff5cabff1a045`。继续遵守 DEC-0010-R1-QA-H1 未被补充决议修订的契约。已接受的 Linux 科学候选为 `prototype/native-n01-b` 的 `e3f7ca2cfb1e34d7bbb84a9d7993d22153e40bf0`。N02 开发使用独立分支 `candidate/native-n02`。

QA-N01BC-01 为 N02 出口的 P0 阻断项。须先记录失败反例，复验注册表字节、模型身份、有效配置和工作负载绑定，再由独立验收端复验。Windows 最终生效门禁分别要求洁净 Windows 10／11 环境及物理设备运行、`x86_64-pc-windows-msvc` 精确科学对照、正式工具链完整锁定。三项齐备后提请三端核查，当前状态继续为 `CONDITIONALLY_APPROVED_MAINLINE`。

## 回退

| 条件 | 执行 |
| --- | --- |
| T1 · Windows 数值漂移 | 保留 Linux 科学基线。隔离发生差异的 Windows 构建并记录首差。检查编译器、浮点函数、随机缓存、求值顺序及编译参数。 |
| T2 · gdext 绑定受阻 | 保留 Rust 纯核心。在隔离候选验证 C ABI 或薄 C++ 桥接，并重新复验交互和科学输出。 |
| T3 · 主线出现证实且无法修复的阻断 | 提请三端变更复核。使用原型归档恢复备选，沿同一科学与 Windows 门禁评估。 |

治理文件登记的是书面承接。产品门禁、独立复验、Windows 证据和远端设置状态由各自执行回执更新。
