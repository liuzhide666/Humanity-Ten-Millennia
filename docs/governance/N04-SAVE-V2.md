# N04 SAVE V2 离线候选

适用范围为无 Mod 的六聚落、2,000 季、世界公共储备命令。在同一候选版本和同一基准下重新演算并逐项比较载荷，通过才恢复。载入成本随历史长度增长。独立于 N03，Godot 的正式读写界面尚未接入。

使用 cargo build --release --locked --bin civ-vault 后运行以下命令。存档库路径 test-save 可换为 @user。默认从系统应用数据目录获取，程序旁放置 .portable 普通文件后使用 userdata。

```sh
civ-vault test-save new 1 2026120601
civ-vault test-save advance 1 4
civ-vault test-save fork 1 2
civ-vault test-save reserve 2 1 4 4 false
civ-vault test-save run 2 16 4
civ-vault test-save advance 1 16
civ-vault test-save list
civ-vault test-save show 2
civ-vault test-save inspect 2
civ-vault test-save export 2 record.json
civ-vault test-save backup backup-new
```

advance 逐季运算并手动提交。run 按指定季度间隔自动保存，遇 400 季边界提前提交。save 对相同内容幂等。reserve 依次接受世界、命令、生效季度、持续季度和布尔开关。cancel 接受世界与命令。inspect 展示已提交代次及损坏原因。recover 2 4 3 从世界 2 校验代次 4 后创建独立世界 3。migrate 9 PATH 在校验前留下旧文件只读副本，支持 QA-H1 已知基线、没有未映射干预的可重演 V1。对非空旧政策、未知数据包、非基准初态、超出期限的载荷拒绝转换。开局到旧档时刻之间只用于校验的模拟结果被丢弃，缺失区间原样标识。数据库损坏时直接在另一已校验备份目录打开，不覆盖原库。

## 校验与提交

原有 H_X、H_M、H_snapshot 按 QA1 原算法。H_commands 对按数值生效季度和 ID 稳定排序的命令及回执计算。H_history 覆盖完整性、缺失范围、每季整数账户、观测、迁移、随机流摘要、q+1 快照摘要和按操作顺序记录的意图与响应。H_mods 覆盖明确的空列表及身份。规范编码采用排序键、ASCII 转义、紧凑 JSON 与 Python 十六进制浮点。外部种子及命令 ID 是十进制字符串，原科学载荷中的 seed 保留原整数编码。H_save 覆盖含代次号的整个对象，排除它自身与 H_file。H_file 只在 SQL 中，覆盖头和压缩体。这些摘要不证明签名或来源真实性。

每世界独立路径。单写者文件锁、同卷独占临时文件、同步、回读、校验、不可替换发布、SQLite WAL FULL 外键事务及代次前进约束。校验 H_file、单帧长度和校验和、明文头、规范有效载荷、八层摘要、数据库与逐季索引及实际世界重放。故障恢复只按已提交指针和代次，避免孤儿复用。旧自动代次先标记再重试清理，保留三个最近有效代次、手动及 400 季检查点。分支和备份均自含，索引备份走 SQLite backup API。目录要求可信、独占、支持本地文件锁与同卷发布。未验证网络盘、攻击者并发替换路径、驱动断电耐久性及多进程外部篡改。应用层错误留在调用者，禁止把失败当保存成功。

测试命令 cargo test --locked --release -p civ-storage --test save_contract。进程退出测试跳过 Rust 析构，设备级断电另测。由于历史用规范 JSON 并全量重放，首版适用范围外的大规模状态和实际存档交互延迟仍需专项评估。
