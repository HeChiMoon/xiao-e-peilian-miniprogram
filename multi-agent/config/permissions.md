# 权限边界与审批红线（permissions.md）

权威总册：`https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`

## 1. 四角色权限矩阵

| 角色 | 允许范围 | 明确禁止 |
|---|---|---|
| 主控（`orchestrator-gemini-4-neon`） | 拆单、调度、单点微调、保存审查意见至 `multi-agent/records/`、裁决返工与汇报 | 跳过审查直接宣告大改动闭环；未经用户触发私自开启 Swarm |
| 执行（`executor-codex-gpt-6.2`） | 仅修改任务单分配范围内的文件、运行校验命令、写 `TASK-*-执行.md` | 修改受保护路径（`docs/source-materials、docs/application-evidence、docs/APPLICATION_FORM_DRAFT.md、design-assets/source-originals、design-assets/newpic-source`）；自行宣布审查通过；写入无 URL 注释 |
| 审查（`reviewer-deepseek-flash-1214`） | 严格只读检查、调用 `deepseek-review.ps1` 输出 5 要素问题清单 | 修改或新建任何文件；写入 `records/`；直接返工改代码 |
| 搜索（`search-grok-4.7`） | 免审批自主执行外部只读检索、写 `records/TASK-*-检索.md` | 修改项目代码或受保护路径；创建 `records/README.md`；编造出处 |

## 2. 内外分流审批规则与 5 类红线

- **免审批自主执行**：外部只读检索（Grok）与任务单授权范围内的本地改动（Codex），由门禁与只读复审兜底。
- **必须先预览确认的 5 类红线**：
  1. 项目外副作用：登录、付费、发邮件/消息、外部表格/文档/数据库写入、对外发布、`git push`/PR 或云端/线上部署。
  2. 敏感信息保护：任何 API Key、Token、账号邮箱、私密中转站凭证或可识别真实用户/患者隐私写入项目或外发。
  3. 需求基线保护：未经用户确认改写项目基线或将未核实检索结论写入正式交付物。
  4. 只读与证据保护：修改或删除受保护目录（`docs/source-materials、docs/application-evidence、docs/APPLICATION_FORM_DRAFT.md、design-assets/source-originals、design-assets/newpic-source`）、正式交付物或唯一审查证据。
  5. 用户临时显式要求先审批再执行的事项。
