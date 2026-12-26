# 冻结 Python 科学参考

权威源码来自 DEC-0009 / MODEL V2.5.1 / QA1，Git 提交 `9771183071bcfd264134fa59bbdff5cabff1a045`。将经独立核验的 QA1 Bundle 恢复到独立目录，通过 `QA1_ROOT` 给复验工具提供源码及对应数据。冻结参考代码和科研资产从正式交接取得。

参考复验环境为 CPython 3.11.2 / NumPy 2.1.3。原 26 项测试运行 `python -B -m unittest discover -s research/reference-engine -p 'test*.py' -v`。QA-H1 交接的 33 项使用原 `04_qa/test_handoff.py`，同时设置 `QA1_ROOT`。仓库 `tools/compare_quarters.py` 和 `tools/compare_random_v1.py` 用独立进程复算候选，完整参考过程写入独立证据目录。
