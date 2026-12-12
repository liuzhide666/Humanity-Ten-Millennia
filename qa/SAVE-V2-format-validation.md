# SAVE V2 格式复核

与原生存档候选 c0d2ccfde431712e6f3a2630ab3d32e3c4420b27e7f43dc10a078298d5e4f391 对应。此分支只增加复核工具与 Draft 2020-12 Schema，保留原程序和 CI 身份。

使用 python tools/save_v2_schema.py 生成常规未压缩信封 Schema。使用 python tools/audit_save_v2.py PATH 检查离线、已完成检查点的数据库目录。依赖 Python jsonschema 和 zstandard。优先对独立备份运行，不直接以 immutable 打开正在写入的世界。该工具交叉核验 zstd 单帧、规范化、八层摘要、逐季守恒及 SQLite 历史。未知键、未批准扩展、非法单位与未绑定的数据通过原生程序额外执行完整重放验证。JSON Schema 不独立证明种子数值上限、排序、引用、区间、哈希或世界的可达性。
