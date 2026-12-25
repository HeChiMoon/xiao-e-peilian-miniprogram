# 小鹅陪练（起步轻盈） 多智能体协同目录（multi-agent）

本目录保存工作区内的四角色多智能体配置文件与任务归档记录；权威规则主源位于外部文档中心 `https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Rules-Guide`，脚本说明位于 `https://github.com/HeChiMoon/xiao-e-peilian-miniprogram/wiki/Code-Notes`。

## 目录结构

- `config/agents.json`：四角色注册表、受保护只读目录（`protected_dirs`）、专精领域与自动化策略。
- `config/permissions.md`：角色权限矩阵、受保护路径与 5 类审批红线。
- `config/routing.md`：主控直做 / 自定义子代理 / Antigravity 原生 Swarm 路由规则。
- `config/workflow.md`：端到端任务闭环、复审要求、3 轮返工熔断与斜杠命令分工。
- `records/`：任务执行、检索、审查输入与审查意见归档目录（**严禁在 `records/` 内创建 `README.md`**）。

## 常用命令

- 门禁自检：`python -B .agents/scripts/verify-gates.py --mode cli --workspace "<项目根目录>"`
- 配置本机 DeepSeek DPAPI 凭据：`powershell -NoProfile -ExecutionPolicy Bypass -File ".agents/scripts/configure-deepseek.ps1"`
