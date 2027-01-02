# 山水人家 · 216 聚落战役

[游戏代码 cba7c5a](https://github.com/liuzhide666/Humanity-Ten-Millennia/tree/cba7c5a0de7018a2a54a4bc4f22290bfbad330a8884a3ad9d5cf47b25abd38db)　｜　[Windows 与 Linux 构建](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53280929946)　｜　[16 秒模型转台](Shanhe-R4.mp4)

## 从长安出发

选最早的年代和渭水周夏。看山纹时按 M，切回后再看疆域线。地图下方有相同功能的按钮，暂停时也能使用。滚轮围绕指针缩放，中键或右键拖动。把鼠标停在聚落上看当季数据，点击才展开政令。比较下方的截图时，请注意地图说明和地名属于游戏设定。

![山川总览](captures/10-landscape.png)

|距离|可以观察的内容|操作|
|---|---|---|
|远景|西部山地、平原、林地、沿海浅水，政治视图保留邦国边界|[政区](captures/07-campaign.png) · [对照 R3 旧图](https://github.com/liuzhide666/Humanity-Ten-Millennia/blob/78c5e4b10ac17d1a5b7239837be3ce0afb4290e5a911b4c371ff9daf1998d7ef/qa/river-r3/captures/07-campaign.png)|
|中景|聚落缩影、河流与林带|[放大至 2.2 倍](captures/11-valley.png) · [悬停卡](captures/08-grain.png)|
|近景|点聚落，按 V 聚焦。中高画质下，按 Q 或 E 每次旋转 22.5 度|[渡埠](captures/12-ford.png) · [旋转两次](captures/13-rotated.png) · [山口](captures/16-pass.png)|
|经营|点长安，花一令与 48 钱扩仓，确认后收起政令侧栏。观察仓容增加 4 吨，库存不随之增长|[扩仓后](captures/14-stores.png) · [低档预绘](captures/15-low.png) · [粮册](captures/09-ledger.png)|

| 农庄 | 渡埠 |
|---|---|
| ![农庄](village.jpg) | ![渡埠](ford.jpg) |
| ![山口](pass.jpg) | ![粮仓](stores.jpg) |
| 山口 | 粮仓 |

以上四张为离线模型细节图。

## 地图和模型怎样结合

战役聚落坐标、查询和地块着色仍用 R3 的 ID 图。地形从项目既有高程、水系和海陆掩码生成，增加山脊纹理、明暗坡面、植被簇、岸线和支流。视觉细节没有增加通行边、河港、人口或真实仓容。山川模式能隐藏政区设色。切到存粮、控制等分析图层时，专题颜色会优先显示。

村落模型沿用原始社会的长屋、圆屋、栅栏和粮仓等源件。四个组合场景加入了新建的分层茅顶、屋面压杆、田垄和陶器。松树、阔叶树及两款岩石来自 Kenney Nature Kit 的 CC0 分发版本。[来源和再生成方法](../../THIRD-PARTY.md) · [素材摘要](../../godot-pre/assets/packs/shanhe/SHA256SUMS.txt)

|模型|三角面|开局匹配点数|可编辑 GLB|
|---|---:|---:|---|
|农庄|14,010|69|[village.glb](../../godot-pre/assets/packs/shanhe/village.glb)|
|渡埠|13,780|99|[ford.glb](../../godot-pre/assets/packs/shanhe/ford.glb)|
|山口|14,548|48|[pass.glb](../../godot-pre/assets/packs/shanhe/pass.glb)|
|扩建粮仓|14,280|0|[stores.glb](../../godot-pre/assets/packs/shanhe/stores.glb)|

四种场景是代表性缩影。一个聚落同时符合多个条件时，扩仓优先于关隘，关隘优先于河港，其他地点用农庄。初始仓容 32 吨，超过它后展示粮仓形制。因而扩仓后主模型会换样，不会按实际每一座建筑逐栋生成。转台影片用相同 GLB 离线渲染，底座、灯光和镜头用于展示。游戏界面请对照窗口截图。

中高画质放大到 3.5 倍启用选中点的实时 3D 视口，退到 3.1 倍以下换回预绘。中间的小区间保留上一次状态，以免滚轮在临界值附近反复加载。中景、未选中点和低档采用同模型的预绘图。视口只在选中形制、转角或显示状态变化时请求渲染。地图底图是带明暗和水面动效的二维地貌，当前没有可自由俯仰的三维地球。

## 设计参考

- [《十字军之王 3》美术日志 #177](https://store.steampowered.com/news/app/1158310/view/509588190910219026) 讨论了从旧高程出发、调整山地尺度、独立控制地图和物件照明的理由。这里保留旧 ID 和操作坐标，地貌另行生成，近景模型用独立光照。
- [《维多利亚 3》动态地图日志 #50](https://store.steampowered.com/news/posts/?enddate=1655395263&feed=steam_community_announcements) 介绍了聚落形态与建设进展的关联。本次选择玩家能核对的一项变化，扩仓成功才显示粮仓。

## 如何复查

仓库根目录下执行以下命令。验证脚本针对 Linux x64，使用独立目录，要求项目指定的 Rust 1.100.1 和 Godot 4.7.2。

```bash
GODOT=/path/to/godot bash qa/landscape-r4/check.sh
```

[地图遍历检查](atlas_probe.gd)逐点加载、旋转、缩放，在十种图层和两种显色状态复查拾取，最后扩仓并运行 40 季，与单独创建的引擎逐季核对节点快照。6,524 是断言数，包含循环遍历。五档逻辑分辨率各有 81 项场景断言，重复项不累加为新功能。两套检查都用原生桥。首次实现过程中修复了纹理过滤提示不兼容以及截图脚本局部变量重名的问题。

复现静音展示影片需要 Blender 4.3.2、FFmpeg 及 Noto CJK 字体。在独立复验工作树内执行以下命令，SHOTS 指向新的临时目录。

```bash
export SHOTS="$(mktemp -d)"
blender -b -t 8 -noaudio --python-exit-code 1 -P qa/landscape-r4/turntable.py
python qa/landscape-r4/encode.py
```

### 运行中的回读

[现场检查脚本](session_probe.gd)让指针指向长安，打开扩仓确认，先撤销一次，再正式下令。撤销时原生站点返回的记录逐字相同，确认后少一令、少 48 钱、加 4,000,000 克仓容，实粮不变。镜头转满一圈的 16 季里，悬停卡的季度与存粮逐次和地图的当期数据比对。保存手记、清除活动引擎、从本局手记恢复，再进入近景检查模型。24 次低档转精细的往返没有新增命令或改变节点快照。[结果](evidence/session.txt) · [洁净工作树](evidence/clean.txt) · [最初的失败](evidence/first-failure.txt)

[取景检查](../../tools/check_shanhe_frames.py)只对固定的 1366×768 窗口和同一个战役流程有效。它同时检查了转角前后的像素差、实时粮仓和预绘图的亮度差、接近饱和的红色通道。阈值用于本次回归，不替代人眼审美判断。原版取景中 x 从 629 到 737、y 从 282 到 366 的 9,265 个像素，扩仓后有 36.86% 的红通道值达到 250，明暗差为 +56.32（8 位亮度）。从输出结果追溯到独立视口光照。降低了环境光、降低了太阳强度并适当减弱黄偏。[旧画面](evidence/original-stores.png) · [旧图检查失败](evidence/lighting-red.txt) · [旧构建 122ddc7](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53278759239)

[中间版 2769456](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53280167767)下调了近景照度，仓房取样从 36.86% 降至 14.55%，亮度差降至 +24.59。四个实时镜头仍高于本次 10% 上限，Linux 拒绝继续打包。保留[图像](evidence/intermediate-stores.png)和[失败记录](evidence/lighting-intermediate.txt)。随后的调整只涉及实时场景的直射光与环境光，检测阈值不变。

[本次实测](evidence/lighting-green.txt)粮仓高光占比降到 0.31%，明暗差 +2.59。渡口原角度 0.08%，转动后 0.28%，山口 0.08%。以下是同场景、同取景的窗口图。

|初次渲染|第一次调整|本次交付|
|---|---|---|
|![初次](evidence/original-stores.png)|![调整](evidence/intermediate-stores.png)|![本次](captures/14-stores.png)|

### 下载和复验

GitHub Actions 下载需要登录。外层 ZIP 解开后还有一个游戏压缩包和对应的 SHA-256 文件。把内层包完整解压到新目录，保留同目录的资源文件与原生桥。双击 Humanity.exe 或在 Linux 运行 ./Humanity。Linux 解压工具若未保留权限，先执行下列命令。

```bash
chmod +x Humanity civ-proto-sim civ-vault civ-headless
```

从 GitHub 重新下载 Linux 游戏包，两层摘要均通过，[游戏包内四个运行文件](evidence/linux-zip.txt)逐个与运行证据匹配。用独立临时用户目录重新运行解包后的程序，通过[快速启动](evidence/linux-boot.txt)和 [2,000 季原生无头复验](evidence/linux-restored.txt)。去掉可执行文件的本地目录前缀后，复验 JSON 中的各项值与 CI 记录相同。

Linux 界面图取自 [Godot 4.7.2 编辑器运行窗口](evidence/linux-render.txt)，环境是 Xvfb 和 Mesa llvmpipe 的 Compatibility 软件渲染，日志有无法设置垂直同步的驱动警告。16 张中保留战役部分 07 至 16 原图。五档布局数据来自独立的无头检查，窗口截图只有 1366×768。未验证真实 Windows 桌面、物理 GPU、Forward+、DPI、音频或玩家体验。远景地貌为美术示意，建筑重复使用四个场景，战役仍只有部分系统接入前台。没有合入主线或创建正式发行。

### 两个系统的复核

[Windows x64](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53280929946/artifacts/18459625757) · [Linux x64](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53280929946/artifacts/18459770650) · [Windows 证据](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53280929946/artifacts/18458692921) · [Linux 证据](https://github.com/liuzhide666/Humanity-Ten-Millennia/actions/runs/53280929946/artifacts/18458399304)

游戏和完整 CI 附件由 GitHub 限期保存，计划于北京时间 2027 年 1 月 16 日 18 时左右到期。此目录单独保留截图和摘要。双端工作区测试各有 239 项通过，2 项忽略。M1-G01 记录 10 条轨迹、8,460 季与 147,848 条随机记录。[构建日志摘录](evidence/ci-extract.txt)

[跨系统比对](evidence/compare.txt)核对了 Linux 和 Windows 的原生包运行摘要、4 组回放和纪元路径。两端的农业与自治样本分别 200 季，粮仓样本各 350 季，每组在本机的两个独立进程中重放。另有 96 局战役操作检查、24,000 季长程模拟和 69,120 条独立账目核对。这里的长程模拟没有模拟人类持续拖动或真实 GPU 渲染。

要对 GitHub 下载的原始外层 ZIP 复验，在本目录运行以下命令。参数为自己保存的文件路径，compare.py 需要 Pillow。verify_package.py 检查 PCK 中的路径引用，不能凭路径证明真实渲染效果。

```bash
python compare.py /path/linuxqa.zip /path/winqa.zip
python verify_package.py /path/linuxgame.zip /path/linuxqa.zip
python verify_package.py /path/wingame.zip /path/winqa.zip
python ../../tools/check_shanhe_frames.py captures
sha256sum -c SHA256SUMS.txt
```

[Windows ZIP 核验](evidence/windows-zip.txt)和 [Linux ZIP 核验](evidence/linux-zip.txt)记录了外层 ZIP 与游戏 ZIP 两种摘要。Windows 导出程序在 GitHub Windows 执行端完成无头运行，本地仅复核其文件。证据目录里 Windows JSON 摘录的换行统一为 LF。下载原始证据包时，以外层 SHA-256 为准。
