# 《人类纪元》开发预览 A04 · 河湾变奏与拟音

本包为该项目新编写的算法配乐和合成音色。旋律、节奏、滤波噪声、振动模态与空间反射均由同目录的 `compose_river.py` 产生。没有导入外部录音、音源库、乐曲片段或采样。项目可随游戏使用和修改本包。未引入单独的第三方录音许可，也未替项目作对外授权或发布决定。

| 游戏资源 | 内容与可编辑源 |
| --- | --- |
| music_river_reeds | 《河湾·浅苇》，春。短笛隔句留白，疏落的木击落在弱拍。 |
| music_river_paddles | 《河湾·并桨》，夏。补足答句，增加拨弦和切分木击。 |
| amb_highland_grass | 近景草浪。底层风掠声与叶尖擦动分轨，叠在原有远风 amb_wind 上。 |
| sfx_queue | 排队，单次木筹落案。 |
| sfx_applied | 执行成功，拨弦上行五度。 |
| sfx_refused | 拒绝或失败，下降木击。 |
| sfx_pottery | 陶作完成事件，两个短暂、非整数倍谐振构成一次陶片轻碰。 |

两首变奏使用 D 小调五声音列，4/4 拍，每分钟 64 拍，各 16 小节、60 秒。修改 `PHRASES` 可编辑每个音的拍位、音高和时值。更改 `ROOTS` 和 `river()` 可调整低音或拨弦织体。两曲均可独立输出短笛、拨弦、木击、持续低音及早期反射。浮点分轨在母带首尾 9 毫秒渐变前导出。草浪循环 24 秒，4 个反馈音各 0.66 秒。清单 `audio/manifest.json` 记录 44.1 kHz 立体声母带 PCM 与 Ogg 文件的 SHA-256。

## 在 Godot 项目目录外重建

从本目录运行下列命令。两个输出目录请使用新的空目录，避免覆盖本地编辑稿。

```sh
python3 compose_river.py --out /tmp/river-a04/ogg --masters /tmp/river-a04/wav
```

本轮复现环境为 Python 3.12.16、NumPy 2.3.5、SciPy 1.17.0、FFmpeg 7.1.6，编码器为 libvorbis。母带与分轨 WAV 可按需生成，游戏包只使用 Ogg。跨版本时先比对原始 PCM，再检查编码差异。

原有三首季节曲、六组环境与四组音效沿用相邻目录 `valley_012/audio_manifest.json` 登记的 CC0-1.0。该包的 `audio_src/compose_valley_audio.py` 保留合成工程，`audio_src/masters` 提供三首 MIDI。旧包中未发现随附的 WAV 母带，此处未重写旧工程。其余界面点击音沿用 `river_15` 原标注。
