# 文明种子构建与候选交付

## 版本映射

根目录 `release-manifest.json` 定义游戏、引擎、数据、模型、API、SAVE 和 RNG 的版本。构建时把准确 Git 提交、Worker SHA-256 与静态文件构建摘要注入 `dist/release.json`。生产发布须搭配单独批准的发布配置和独立回执。

```sh
npm ci
npm run build
npm test
npm run test:e2e
```

构建产物为 `dist/` 和 `build-worker/worker.mjs`。同一锁文件、源码与 Node 主版本用于重建。运行时模拟和存档处理位于浏览器 Worker。站点以 Cloudflare Workers + Static Assets 分发，不绑定 D1 或 R2。数据库 SQL 供后续独立云档验证。

## 候选部署

`node scripts/deploy-candidate.mjs manifest` 输出待上传的静态资源路径和摘要。用具备 Cloudflare Workers Scripts Edit 权限的账户执行候选部署，凭据从授权的秘密环境变量读取。

```sh
npm run deploy:candidate
```

候选 Worker 按提交和构建摘要命名。脚本仅接受候选清单。它使用 Static Assets 上传会话、短时资产令牌和 Worker 上传接口。部署后确认 `workers.dev` 路由已启用、首页可加载，且 `/api/health` 与 `/release.json` 标识一致。记录 GitHub SHA、构建哈希、真实 URL、脚本或版本 ID 和端到端操作。CI 只有验证和归档任务。

相关接口见 [Workers Static Assets Direct Uploads](https://developers.cloudflare.com/workers/static-assets/direct-upload/) 与 [Workers Static Assets Configuration](https://developers.cloudflare.com/workers/static-assets/binding/)。

## 存档与回退

- 代码可通过已核对的候选 Worker 版本或旧构建恢复。
- 模型配置和注册表随镜像固定。改动研究机制需要决策端来源与独立验收。
- 数据版本标识与项目批准的注册表一起回退。先保留用户已有世界的导出备份。
- 本地版本迁移以导出文件为输入。恢复失败时保全原档和当前活动世界。此候选的数据库云存档关闭。
- 正式生产需绑定验收回执、合并批准和可回归的构建物。候选通过并不足以生产放行。
