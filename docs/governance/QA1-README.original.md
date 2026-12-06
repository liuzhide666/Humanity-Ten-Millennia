# 《文明纪元：人类万年史》DEC-0009 / MODEL V2.5.1 工程交接修订包

## 清洁环境一键复现命令（从解包根目录直接执行）
```bash
# 1. 运行全部 19 项单元测试与 QA 反例（含 D1 SQL 约束、Schema 校验、遥测恢复与 100% 劳动校验）
python3 -m unittest discover -s research/reference-engine -p "test_suite.py" -v

# 2. 运行跨载体零漂移一致性检查（JSON 注册表 <-> SQLite 数据库 <-> Python 参考引擎）
python3 scripts/verify_cross_carrier_sync.py

# 3. 重新生成 500 年基准遥测与 Python<->TypeScript 跨引擎测试向量
python3 research/reference-engine/run_experiments.py
```

## QA handoff revision 1
Read `qa/HANDOFF_ACCEPTANCE.md` first. This is a **reference-model handoff**, not a buildable Web game. The deploy configuration has been quarantined in `docs/templates/`; GitHub Actions only runs reference verification. No production deploy is enabled.

```bash
python -m pip install -r research/reference-engine/requirements.txt -r qa/requirements.txt
python -m unittest discover -s research/reference-engine -p 'test*.py' -v
python scripts/verify_cross_carrier_sync.py
python qa/verify_reference.py
```
`qa/verify_reference.py` does not overwrite the original experimental artifacts. The original upstream checksum manifest is archival; it describes the unmodified DEC-0009 input, not this QA revision. Use `SHA256SUMS_QA.txt` for this revision. Keep model identity 2.5.1; QA-only engineering changes are recorded separately. Do not upload third-party research assets to a public repository before license review.
