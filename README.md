# 文明纪元 · 文明种子

《文明纪元：人类万年史》的第一个可玩候选版，GAME 0.1.0-alpha.1。以 DEC-0009 / MODEL V2.5.1 / QA1 为基线，浏览器每步推进一个季度。六个聚落从同一虚构流域开始，按地力、年龄、物料、气候、劳动和组织条件自行演化。玩家可以调整劳动、公共储备和原料生产，申请扩建粮仓，并从同一历史切出配对政策分支。

## 本地游玩

```sh
npm ci
npm run dev
```

打开终端显示的本地 URL。点「下一季度」结算已登记指令。「流域」提供人口、存粮和营养趋势。「留档」提供气候、收获、迁徙和跨季回放。「社会实验室」可另存独立分叉，比较两条同种子政策轨迹。存档通过 IndexedDB 写在当前浏览器和站点下，导出 JSON 可移交或备份。

```sh
npm run build
npm run preview
npm test
npx playwright install chromium webkit
npm run test:e2e
npm run test:pressure
```

## 参考引擎与校核

```sh
python -m pip install -r research/reference-engine/requirements.txt -r qa/requirements.txt
python qa/verify_public_reference.py
npm run test:cross
```

私有 QA1 Bundle 列表及验收记录见 `qa/HANDOFF_ACCEPTANCE.md`。在具备原始 SQLite 文件的本地检出中，原有 26 项测试、跨载体抽查和 `qa/verify_reference.py` 均可直接运行。公开分支的参考验证运行 25 项，记录需私有 SQLite 的用例。标准向量及遥测只包含模拟输出。模型参数、初始化聚落及配方来自 `packages/model-spec/v01_canonical_registry_v251.json`。

## 工程入口

- `packages/engine` 季度模拟、生产和人口账本。
- `packages/protocol` RNG V1、参考哈希、游戏存档验证。
- `packages/world-data` 六聚落的显示名与虚构地图位置。
- `apps/web` React、Canvas、模拟线程和浏览器存档。
- `apps/api` Cloudflare Worker 健康与版本接口。
- `docs/architecture/RELEASE.md` 构建、候选部署及回退步骤。
- `docs/governance/EXECUTION-ACCEPTANCE.md` 验收证据及开放问题。

站点当前采用本地存档，账户和云档写入关闭。正式发布需要与候选提交绑定的独立验收回执。地理布局为虚构实验地形。急性饥饿、制度动力学和家庭薪柴是待核验的模型近似。
