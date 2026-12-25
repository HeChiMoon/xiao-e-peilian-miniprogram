# 本项目工作约定（AGENTS.md）

> 本文件是给 AI agent 的单源精简入口（不再另建重复的 `GEMINI.md`）。完整规则与代码技术说明统一维护于项目外文档中心 `file:///D:/XiaoE-External-Docs/rules-guide.md`，工作区仅保留有效外部链接与核心索引。
>
> 兼容说明：工作区已存在既有 `CLAUDE.md`，本文件与其并行共存、互不覆盖；项目既有工程规范与历史约束请同时参照 [CLAUDE.md](./CLAUDE.md)。

## 项目概览

- 项目名称：小鹅陪练（起步轻盈）
- 固定工作区：`D:\微信小程序`
- 多智能体配置：`multi-agent/`
- 外部文档中心：`D:\XiaoE-External-Docs`

## 五条铁律

1. **外部文档优先（单源防漂移）**：新增或修改开发规则、agent 约定或脚本说明时，优先更新外部文档 `file:///D:/XiaoE-External-Docs/rules-guide.md` 与 `file:///D:/XiaoE-External-Docs/code-notes.md`，代码内只保留指向外部文档的有效 URL 链接。
2. **代码注释 URL-only 硬约束**：代码文件禁止保留不含有效外部 URL（`http(s)://` 或 `file:///`）的普通注释与冗余 docstring（仅豁免首行解释器 shebang / UTF-8 编码声明）。
3. **内外审批分流与只读保护**：严禁修改受保护路径（`docs/source-materials、docs/application-evidence、docs/APPLICATION_FORM_DRAFT.md`；原设计原稿已无损归档至外部文档中心 `D:\XiaoE-External-Docs\archive-media\design-assets\`，同样严格只读保护）；任何项目外副作用（发邮件/消息、写外部表格/文档/数据库、`git push`/PR、云端/线上部署、登录付费）必须先预览确认；外部只读检索与授权范围内本地改动免审批自主推进。
4. **安全红线**：严禁将 API Key、Token、账号邮箱、私密中转站凭证或可识别真实用户/患者隐私写入项目文件或外发。
5. **改后必复审与 3 轮熔断**：单点小改由主控直做；多文件/复杂改动交执行子代理并由 DeepSeek 严格只读复审，主控保存审查意见至 `multi-agent/records/`（不建 `records/README.md`）；同一任务最多连续返工 3 轮，第 3 轮仍阻塞即停交用户裁决。`/schedule` 仅用于只读巡检/草稿，禁止自动覆盖正式交付物。

## Agent 调度入口

- 主控：Antigravity 原生 `Gemini 4 Neon`（无需本机 `GEMINI_API_KEY`）
- 执行：`.agents/agents/executor-codex.md` → `.agents/scripts/codex-exec.ps1`（CodexGPT 6.2：`gpt-6.2-sol` / `-HighDifficulty` `gpt-6.2-astra`）
- 审查：`.agents/agents/reviewer-deepseek.md` → `.agents/scripts/deepseek-review.ps1`（DeepSeek Flash 1214，严格只读，复用 `%LOCALAPPDATA%\Codex\deepseek-review.json`）
- 搜索：`.agents/agents/search-grok.md` → `.agents/scripts/grok-search.ps1`（Grok 4.7，默认免审批自主检索）
- 门禁校验：`python -B .agents/scripts/verify-gates.py --mode cli --workspace "D:\微信小程序"`
