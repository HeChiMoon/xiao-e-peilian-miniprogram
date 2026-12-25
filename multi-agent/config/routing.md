# 任务路由与模型分流规则（routing.md）

权威总册：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`

## 1. 三级调度路由

1. **主控单路直做**：单文件文字校正、单点配置微调、快速只读问答（避免冷启动开销）。
2. **自定义子代理（`invoke_subagent`）或单次脚本调用**：明确需要异构能力时单独派发：
   - 外部资料、官方文档、行业标准核查 → `search-grok`（`.agents/scripts/grok-search.ps1`）
   - 多文件编码或功能重构 → `executor-codex`（`.agents/scripts/codex-exec.ps1`）
   - 独立只读通篇复审 → `reviewer-deepseek`（`.agents/scripts/deepseek-review.ps1`）
3. **Antigravity 原生 Swarm（仅限用户显式调用 `/swarm` 或已处于 Swarm 会话）**：任务可拆分为 2 个以上文件边界互不重叠的并行切片，或需要 Author ↔ Verifier 多轮互审。严禁未经用户触发私自调用 `swarm` 工具。

## 2. 执行模型分级策略（CodexGPT 6.2）

- **日常默认**：`gpt-6.2-sol`（常规功能开发、测试补齐、局部重构、脚本维护）。
- **高难度升级（`-HighDifficulty`）**：`gpt-6.2-astra`（复杂架构重构、并发/状态机排错、跨模块疑难缺陷）。
