# Python ↔ TypeScript 跨语言随机与数值六级一致性协议 (v2.5.1)

1. **L1 种子派生（精确逐字节一致）**：`struct.pack('<QQQQ', world_seed, stream_id, quarter_index, entity_stable_id)`（`world_seed` 强制校验无符号 64 位 `[0, 2^64-1]`）$	o$ 16 字节 `BLAKE2b`（`person = b"HTM_V01_RNG_251\x00"`）$	o$ 小端 128 位无符号整数。
2. **L2 分布抽样协议**：明确区分 Python `NumPy PCG64` 与 TypeScript 端抽样差异——若 TS 端未完整复刻 NumPy BTPE 二项抽样与 Ziggurat 正态抽样，则 L2 须采用**确定性 Box-Muller 正态 + 逆 CDF / 固定步长二项抽样**作为双端共同替代协议，或在 L5 采用多种子统计等价门限（$p > 0.05$ KS 检验）。
3. **L3 整数核心账户（精确逐比特一致）**：`Int64[400]` 人口守恒（`pop_err === 0`）、整数克谷物账户与双层粮仓损耗（`grain_err_g === 0`）、Hamilton 最大余数清算与 `BLAKE2b` 确定性平局排序。
4. **L4 12 季度固定气候轨迹**：以 `research/experiments/cross_engine_test_vectors_v251.json` 为基准，核心整数字段精确一致，超越函数浮点字段容差 $\le 10^{-9}$。
5. **L5 500 年长期演化**：确定性复现（同运行时哈希一致）或跨语言统计等价检验。
6. **L6 三类数据分离持久化**：核心状态 `state`（决定 $H_X$）、全量配置 `config`（决定 $H_M$）与可观察历史遥测 `ui_telemetry`（不污染 $H_X$ 但读档 100% 完整恢复）。
