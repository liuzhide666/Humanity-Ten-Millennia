# 人类纪元 · V2.0 A06 双端独立验收包

这条分支冻结已经交付的两份测试程序，供核验下载内容，与生产分支分开。这里没有正式版标签。源码身份为 `ae2324102bc6d9bdee3be23d85d678e710393193dac276fc06e31c94d2d50a91`，和公开提交 `e0764df0af57980b2076d7dc4fef72b66341474f27bfb37ef928a48cec65d30e` 指向相同的 Git 树。保留 A05 的原生运行器及桥。

从 Actions 下载当前平台的验证工件，解开外层后再完整解压游戏 ZIP。也可在分支的 packages 目录离线还原，解压 GitHub 源码包后需要 Python 3.9 或更新版本，分卷需放在同一目录。

- Windows x64 执行 `py -3 assemble.py Windows`，解压生成的 ZIP，运行 Humanity.exe。
- Linux x64 执行 `python3 assemble.py Linux`，解压后执行 `chmod +x Humanity civ-proto-sim` 和 `./Humanity`。

进入粮仓险季，按 Y 进入纪元，在经济中选合耕，再到外交派出使团，确认本季。按 Esc 回到原局。32 季的结果只在隔离试验内有效。复盘码需自行留存。

同目录运行 `python verify_client.py` 可在临时目录以静音无头方式检查本平台游戏。核验范围包括分卷、ZIP、文件哈希、地图入口、纪元决策、原生桥与 2000 季科学轨迹。无法替代人机交互、声画、持久化和正式发布验收。
