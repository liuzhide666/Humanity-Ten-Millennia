# N05-PRE · 六聚落原生表现切片

本分支从 N02 接口候选单独分出。产品目标仍为 GAME V0.1.0-native。本切片使用固定种子 `2026120601` 创建实时计算的六聚落世界。实际干预限于世界级公共储备，默认有效四季。实验入口显示当前能力边界。

## 构建和运行

```sh
cargo build --locked --release -p civ-gdext -p civ-headless
preview=/absolute/path/to/new-preview-directory
mkdir -p "$preview/bin"
cp -r godot-pre/. "$preview/"
cp target/release/libciv_gdext.so "$preview/bin/"
python tools/prepare_n05_assets.py --project "$preview" --font-dir /usr/share/fonts/opentype/noto
godot --headless --path "$preview" --import
godot --path "$preview" --rendering-method gl_compatibility
```

Godot 4.7.2 官方 Linux x86_64，Rust 1.100.1 和 gdext 0.5.6。环境依赖与确定性证据随候选交接。源字体由脚本逐字节校验，衍生字体使用 OFL 并独立改名。SVG 资源由脚本产生，正式原型使用 Godot DPITexture 生成不同渲染密度。启动前生成字体并执行导入，以启用候选中随包的中文覆盖。

```sh
godot --headless --path "$preview" --script res://qa/journal_proof.gd
godot --headless --path "$preview" --script res://qa/visual_proof.gd -- --end 2000 --proof /tmp/htm-headless.json
python tools/verify_n05_preview.py --godot /absolute/path/to/godot --project "$preview" --out /tmp/htm-gl --renderer gl_compatibility --all-modes
python tools/verify_n05_preview.py --godot /absolute/path/to/godot --project "$preview" --out /tmp/htm-vk --renderer forward_plus --width 2560 --height 1440 --dpi 1.5
```

## 表现数据取值

| 接口 | 输入与语义 | 缺失处理 |
| --- | --- | --- |
| `MAP-STATIC-DATA-V1` | 原创表现坐标、地形、稳定聚落 ID 和独立视觉种子。坐标单位为表现单位 | 明示表现地图。没有考古复原、个人住宅或双边贸易线路 |
| `RENDER-SNAPSHOT-V2` | 已提交版本、储备状态、存量、森林容量、季节、五维制度、权威制度分类、400 季龄槽和下季劳动目标 | 第 0 季度已完成期为 null，最近季账户为 null。大整数用十进制字符串 |
| 季度遥测 | S1 实际劳动，S2 市场收支，S3 消费、损耗、出生、死亡，S4 实际建设工时和粮仓增量，S5 已实现迁移。整数质量单位 g | 营养无人时 null。市场清算无双边运输数据 |
| `CommandReceipt` | 稳定命令 ID、目标世界、季度、状态、原因，使用既有命令契约 | 已排队、执行、到期、拒绝分别显示 |
| 科学快照 | 冻结科学状态和三层科学哈希 | 表现派生值和历史页各有独立序列化 |

资料隔离由 Rust 工作线程和只读版本槽实现。渲染最新帧可以覆盖。历史和回执遵循原生游标及背压。Godot 先对运送批次写临时页、封口并重命名，再确认消费。页记录保留原生 JSON 文本。客户端另外提供 JSONL 导出。该观测档案尚无 SAVE V2 存档、断电一致性或从历史恢复世界的契约。

## 五张地图及视觉代理

| 地图模式 | 绑定字段或观测 |
| --- | --- |
| 地理生态 | 耕地与可耕地、森林存量、气候系数。河流、坡地及湿原使用原创表现地形 |
| 人口 | 实际人口标签和分级色彩。有迁移时按已提交源、目标和人数绘图 |
| 粮食营养 | 实际粮食存量、仓容利用率、营养与近期季度粮食账户。库存覆盖期使用最近季度已消费谷物推算 |
| 生产资源 | 工具、木材、石料、知识、劳动目标及实用工时。建筑代理由有效容量或存量驱动 |
| 制度组织 | 原核心给出的五维制度和先后有序的原型分类 |

聚落使用对数视觉密度、黄金角、有限候选和空间碰撞网格。标签根据屏幕包围盒、优先级和上一次布局候选消解重叠。可视曲线保留分桶极值及已记事件，原生历史页与导出保持原观察粒度。镜头和地貌颜色平滑，实际库存、警报和命令回执按已提交状态更新。森林与耕地当前为代表性布置。水面、植被与微缩建筑消耗独立视觉状态。

当前候选验收限于分支提交绑定的 Linux 证据。运行脚本的应用内缩放与软件渲染覆盖不替代真实显示器、操作系统 DPI、GPU、Windows 与完整 N05 验收。
