# ADR-001-INT01-AUTH-01 · 执行承接

执行端承接经决策端签发、验收端复审的 INT-01 与 N03/N04 工程授权。正式原件由授权连接读取，修订标识 `AHj4eMTaOiiSy4-b1tT9wTt8Qla-A4Lvv9LEs_lGGEiAJhGwZ6cIRzWgrE7yDTkkSFXDIWKp88zjSjakXjr0ia6GOts28w4eSEd470J7WyQ`。 [决议原件](https://docs.google.com/document/d/1WDO8RV1iDWkMU3uQ_K3lOr9Oyhpz3LsSMi1jnPWNvxU)

| 阶段 | 继承状态 |
| --- | --- |
| QA-N01BC-01 | VERIFIED_FIXED，仅限原验收注册表与配置 |
| T1 | VERIFIED_FIX_PENDING_FINAL_GATES |
| 原 Windows MSVC CI | PASS |
| ADR-001 | CONDITIONALLY_APPROVED_MAINLINE |
| N02 | PARTIAL_ACCEPTANCE |
| INT-01 | AUTHORIZED_TO_EXECUTE，准出需独立复验 |
| N03 / N04 | CONDITIONALLY_AUTHORIZED_TO_IMPLEMENT |
| N05-PRE | PARTIAL_ACCEPTANCE |
| VIS-14 | FAIL_SOFTWARE_TARGET |
| 16 线程 | DEFERRED_PENDING_HARDWARE |
| Release | NOT_AUTHORIZED |

T1 父提交 `066b9a8a82f5edec84ddee6af9d398b553a7a1787cf9445487696d806334e6cb`。N05-PRE 父提交 `fd6747002430672940672b0a557d28138f565340f65d79d3eaa56fa4fcf1ce90`。只在 `crates/civ-core/Cargo.toml` 有文本冲突。保留 T1 的 `civ-math` 和 N05-PRE 的 `serde_json` 依赖。世界计算合并后保留原运算及有条件的观测路径。集成候选的第一父链可用于回退整个合并，分别保留两条原分支。

公共日志保留 QUARTER-TELEMETRY-V2，新整数编码身份为 `HTM-DECIMAL-I64-I128-V1`。所有人口、谷物账户与流量按对应整数宽度传输十进制字符串。计量单位为克。派生绘图使用近似显示值。导出格式 `NATIVE_JOURNAL_PAGES_JSONL_V1` 在头之后逐行复制已存的原生页面，保持原精度。GDScript 拒绝混用历史编码。科学、CSV、随机与三层哈希编码均沿用冻结定义。INT-01 不启动 NUMERIC V2。

N03 与 N04 从集成稳定接口分别分支。运行器验证、洁净 Windows 客户端、真机及正式发行工具链分别留证。
