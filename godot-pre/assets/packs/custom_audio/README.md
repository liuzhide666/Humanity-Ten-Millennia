# 自定义音频资源接入说明（`custom_audio`）

将您的 `.ogg` / `.wav` / `.mp3` 音频文件放入本目录，并在 [`manifest.json`](./manifest.json) 中填入**不含路径穿越的纯文件名**（例如 `"e01_dawn.ogg"`）。

- **10 纪元槽位**：`e01_neolithic` 至 `e10_industrial`，每个槽位支持单曲 `file` 或四轨垂直分层 `stems.{ambient,economy,tension,war}`。
- **6 地貌环境音**：`amb_river` / `amb_wind` / `amb_forest` / `amb_steppe` / `amb_coast` / `amb_city`。
- **6 关键事件音效**：`sfx_epoch_advance` / `sfx_crisis_alert` / `sfx_decree_seal` / `sfx_treaty_signed` / `sfx_battle_horn` / `sfx_step_year`。
- **响度与回退**：目标响度 `-16 LUFS`；持续危机音在 `24s` 内自动衰减 `-10 dB` 并受 UI 侧链闪避。任何留空或缺失的槽位自动无缝回退至内置 `valley_012` / `river_a04`。
