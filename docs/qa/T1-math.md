# ADR-001-T1-DISP-01 · 冻结参考数学兼容候选

候选以 DEC-0009、MODEL V2.5.1、QA1 与 RNG V1 为准。此分支对应 T1 专项工程候选，ADR 保持条件批准。原冻结实验、注册表、哈希规则及标准结果保持权威。

## log1p 执行路径与许可

参考为 CPython 3.11.2、NumPy 2.1.3 在 Debian glibc 2.41-12+deb13u5 下实际执行的 binary64 路径。Debian libm ELF build ID 为 `befc0308f899f79b901d4e738992787368cf70f7`，样本 SHA-256 为 `6d567d53e895273ca14a1f9dc164fc6c8d39aed2f60aa46a733c2784228915f3`。实时重定位指向 `__log1p_fma`。禁止 FMA 和 AVX2 实测改选 SSE2，原输入出现 39 项差异。默认时 FE_TONEAREST，MXCSR 0x1f80，x87 控制字 0x037f。

候选以 Sun fdlibm 的带许可 log1p 算法为基础，用 Rust 精确描述测得的 FMA 舍入次序。 [上游 Sun 授权原件](https://github.com/bminor/glibc/blob/glibc-2.41/sysdeps/ieee754/dbl-64/s_log1p.c) · [分发通知](../../licenses/Sun-fdlibm.txt)

运行时调用仅涉及 S1、S4 的知识系数和 RNG V1 正态 Ziggurat 尾部中原先的 log1p。使用显式 `mul_add` 和普通二元运算。模拟从 IEEE 最近偶数、渐进下溢起步。隔离测试比较有限值的原始二进制位，域外 NaN 比较分类。异常标志和 errno 在模拟接口之外。

## 复验

```sh
cargo build --release --locked --workspace
python -B tools/t1_log1p_corpus.py --binary target/release/civ-math-probe --out evidence/log1p
python -B tools/t1_conformance.py exact --binary target/release/civ-headless --out evidence/trajectories
python -B tools/t1_conformance.py bench --binary target/release/civ-headless --out evidence/bench
```

Windows 调用对应 MSVC 目标的 `.exe`。摘要是冻结独立参照的校验值。测试运行时读取实参、实时求值、运行全周期模拟，输出实际追踪。测试输入含匿名、无实体及时序的 47,404 个数学实参，以及公开注册表构造的合成工作负载。当前候选保留物理机、洁净 Windows 客户端和独立验收门禁。

## S2 exp 位级差异

首轮 MSVC 的十条扩展轨迹仅储备实验分支一出现三个差异季度。独立的同实参探针确认状态季度 666 与 831 的 `exp` 输出各偏 1 ULP。对应 `log` 实参在两端的位型一致。收敛后的终态、账本和 CSV 保持原判据。

S2 指数计算采用 Arm Optimized Routines v25.01 的许可数据和测得的冻结 FMA 操作顺序。已逐字对照 128 对缩放及校正常数。其他 `exp` 调用及 `expm1`、`log`、`pow`、`sqrt` 仍保留原实现并接受原科学证据检验。 [Arm MIT 通知](../../licenses/Arm-optimized-routines.txt)

```sh
python -B tools/t1_exp_corpus.py --binary target/release/civ-math-probe --out evidence/exp
```
