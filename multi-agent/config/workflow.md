# 端到端协作工作流（workflow.md）

权威总册：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`

## 1. 标准任务闭环

1. **边界对齐**：明确改动文件范围、受保护只读路径（`docs/source-materials、docs/application-evidence、docs/APPLICATION_FORM_DRAFT.md、design-assets/source-originals、design-assets/newpic-source`）与确定性验收命令；需求不清时先用 `/grill-me` 或 `/plan`。
2. **前置检索（按需）**：派 `search-grok` 免审批核查外部标准与官方文档，沉淀至 `multi-agent/records/TASK-YYYYMMDD-序号-检索.md`。
3. **受控实现**：单点小改主控直做；多文件实现交 `executor-codex` 或 Swarm 互斥切片并行推进，代码严格遵守 URL-only 注释铁律并同步更新 `https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes`。
4. **自动化门禁自检**：运行项目测试与 `python -B .agents/scripts/verify-gates.py --mode cli --workspace "<项目根目录>"`。
5. **独立只读复审**：整理精简版 `TASK-YYYYMMDD-序号-审查输入.md`（建议 6–15 KB，附自动化检查统计、受保护路径未改收据、删除路径核验与核心 diff），调用 `deepseek-review.ps1`；主控捕获 UTF-8 输出保存为 `TASK-YYYYMMDD-序号-审查意见.md`。
6. **裁决与 3 轮熔断**：无阻塞则收口汇报；存在阻塞项则退回返工。**同一任务最多连续返工 3 轮**，第 3 轮仍有阻塞立即停止并交用户裁决。

## 2. 进阶斜杠命令分工

- `/grill-me`、`/plan`：开工前需求澄清与方案拆解。
- `/swarm`：文件边界互斥的并行攻坚与 Author ↔ Verifier 协作。
- `/goal`：长任务闭环，必须绑定确定性验收命令、DeepSeek 只读复审与 3 轮熔断上限。
- `/schedule`：仅用于定时只读巡检、数据汇总与生成草稿，禁止自动覆盖正式交付物或自动外发。
- `/learn`：沉淀新项目经验并优先回流至外部文档 `https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`。
