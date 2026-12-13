# 文明纪元 · 河谷全景 0.1.1 原生试玩
专用测试分支。不是正式发行，无生产部署。请下载本分支完整 ZIP 并解压，或用支持 SHA-256 的 Git 克隆。以下命令从仓库根目录运行，需 Python 3.10+，输出到当前目录，拒绝覆盖已有包。
- Windows 用 `py packages/assemble.py Windows`，解压生成的 ZIP 到新建可写目录，双击 Humanity.exe。需微软 VC++ x64 运行库。
- Linux 用 `python3 packages/assemble.py Linux`，解压后执行 `chmod +x Humanity && ./Humanity`。
- 也可以用 7-Zip 之外的普通二进制顺序拼接工具按 part00 起拼接对应平台全部分段，再按 SHA256SUMS.txt 核对。每一片不能单独解压。
- 保留 .portable 和同目录全部文件，F5 手动保存，关闭程序后备份 userdata。请勿覆盖旧档。使用回车开局，空格暂停，1–5 切换图层，H 查看历史。
- 源码分支 playtest/valley-011，提交 cf1cc43f3ca63279725b6c5b6ba4d3b00f8536e128485793ed618a1205c0077e，树 0af5c66491a9f523fd5940bc82d047392dca7137be268d90caacc4922a019263。与本地提交 1db50fc445049b946062fc1f6877476ac8772ba31681507c83cb9d1ebce26889 树相同。工程入口 godot-pre/project.godot，Godot 4.7.2。将同平台扩展复制到 godot-pre/bin，运行 godot --headless --import 后启动。本批沿用 0.1 原生扩展，未重编 Rust。开场图为项目 AI 生成插画，新增材质来源见 godot-pre/assets/packs/panorama/credits.json。许可随包。
- Linux 软件渲染验证了无头、Compatibility、Forward+ 的干预终态及读档续演。Windows 真机、GPU、DPI、VIS-14、独立 QA2 尚未放行。保留既有门禁。
