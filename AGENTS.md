# 本项目工作约定（AGENTS.md）

> 本文件是 Antigravity 唯一工作区入口（不另建其他重复的 Agent 入口文件）。完整规则与代码技术说明统一托管于 GitHub Wiki：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`，工作区仅保留有效外部链接与核心索引。

## 项目概览

- 项目名称：小鹅陪练（起步轻盈）
- 多智能体配置：`multi-agent/config/`（过程留痕：`multi-agent/records/`，本地忽略不入库）
- 外部文档中心（GitHub Wiki）：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Home`
- 业务领域技能（`.agents/skills/`）：`xiao-e-cloudbase`、`xiao-e-ai-pipelines`、`xiao-e-ui-demo`

## 五条铁律

1. **外部文档优先（GitHub Wiki 单源防漂移）**：新增或修改长期开发规则、agent 约定或脚本说明时，优先更新 GitHub Wiki（`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide` 与 `https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes`），代码内只保留指向 Wiki 的有效 `https://` 链接。
2. **代码注释 URL-only 硬约束**：代码文件禁止保留不含有效外部文档 URL（`https://` 指向 GitHub Wiki 等外部权威文档）的普通注释与冗余 docstring（仅豁免首行解释器 shebang / UTF-8 编码声明）。
3. **内外审批分流与只读保护**：严禁未经授权修改受保护路径（`docs/source-materials`、`docs/application-evidence`、`docs/APPLICATION_FORM_DRAFT.md`）；任何项目外副作用（`git push` 双远端 `origin/main` + `wechat/main`、Wiki 推送、微信云函数/小程序部署、发邮件/消息、登录付费）必须先预览确认；提交/推送前以 Windows PowerShell Git 状态为准。外部只读检索与授权范围内本地改动免审批自主推进。
4. **安全红线**：严禁将 API Key、Token、账号邮箱、私密中转站凭证或可识别真实用户/患者隐私写入项目文件或外发。
5. **改后必复审与 3 轮熔断**：单点小改由主控直做；多文件/复杂改动交执行子代理并由 DeepSeek 严格只读复审，主控保存审查意见至 `multi-agent/records/`（不建 `records/README.md`）；同一任务最多连续返工 3 轮，第 3 轮仍阻塞即停交用户裁决。`/schedule` 仅用于只读巡检/草稿，禁止自动覆盖正式交付物。

## Agent 调度与门禁入口

- 主控：Antigravity 原生 `Gemini 4 Neon`（无需本机 `GEMINI_API_KEY`）
- 执行：`.agents/agents/executor-codex.md` → `.agents/scripts/codex-exec.ps1`（CodexGPT 6.2：`gpt-6.2-sol` / `-HighDifficulty` `gpt-6.2-astra`）
- 审查：`.agents/agents/reviewer-deepseek.md` → `.agents/scripts/deepseek-review.ps1`（DeepSeek Flash 1214，严格只读，复用 `%LOCALAPPDATA%\Codex\deepseek-review.json`）
- 搜索：`.agents/agents/search-grok.md` → `.agents/scripts/grok-search.ps1`（Grok 4.7，默认免审批自主检索）
- 门禁校验：`python -B .agents/scripts/verify-gates.py --mode cli --workspace "." --check-paths "miniprogram,cloudfunctions"`
