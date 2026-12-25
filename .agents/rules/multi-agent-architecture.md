---
description: 小鹅陪练（起步轻盈）的纯 Antigravity 四角色多智能体、GitHub Wiki 单源外部文档、内外审批分流与 URL-only 注释规范
alwaysApply: true
---

# 多 agent 与自动化架构（Antigravity 原生）

固定工作区为当前仓库根目录；详细配置见 `multi-agent/config/`，权威外部文档主源统一托管于 GitHub Wiki：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`（代码锚点说明：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes`）。

- 主控：Antigravity 原生 `Gemini 4 Neon`（`gemini-4-neon`），总控、拆单、调度与保存审查意见至 `multi-agent/records/`（本地忽略不入 Git），无需配置本机 `GEMINI_API_KEY`。
- 执行：CodexGPT 6.2（默认 `gpt-6.2-sol`，高难度 `-HighDifficulty` 切 `gpt-6.2-astra`），经 `.agents/scripts/codex-exec.ps1` 与 `.agents/agents/executor-codex.md` 执行，仅改分配范围，不得自行宣称审查通过。
- 审查：DeepSeek Flash 1214（`deepseek-flash`），经 `%LOCALAPPDATA%\Codex\deepseek-review.json` 与 `.agents/scripts/deepseek-review.ps1`、`.agents/agents/reviewer-deepseek.md` 执行，严格只读、禁止改文件、禁止写 `records/`。
- 搜索：Grok 4.7（`grok-4.7`），经本机 Grok CLI 与 `.agents/scripts/grok-search.ps1`、`.agents/agents/search-grok.md` 执行；普通检索与领域专精辅助默认免审批自主执行，仅命中 `multi-agent/config/permissions.md` 的 5 类红线时暂停请示。

## 治理、业务技能与安全铁律

- 业务领域技能已收敛为 3 个原生技能：`.agents/skills/xiao-e-cloudbase`、`xiao-e-ai-pipelines`、`xiao-e-ui-demo`（按需加载）。
- 新增或修改长期规则时优先更新 GitHub Wiki；工作区内以 `AGENTS.md` 为唯一入口（不另建其他重复的 Agent 入口文件）。
- 代码文件严禁保留不含有效外部文档 URL（`https://` 指向 GitHub Wiki 等外部权威文档）的注释或 docstring（仅豁免首行 shebang / UTF-8 编码声明）。
- 项目外副作用（双远端 `git push`、Wiki 推送、微信云部署、发邮件/消息、外部写入、登录付费）一律先预览确认；`/schedule` 仅出草稿；`/goal` 与返工绑定 3 轮熔断上限。
- 受保护只读路径（`docs/source-materials`、`docs/application-evidence`、`docs/APPLICATION_FORM_DRAFT.md`）未经用户明确授权严禁修改；严禁将 API Key、Token、账号邮箱或可识别敏感隐私写入项目文件或外发。
