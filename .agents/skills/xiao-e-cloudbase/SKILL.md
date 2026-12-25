---
name: xiao-e-cloudbase
description: >-
  小鹅陪练微信云开发后端与数据层开发规范（7 个云函数、7 个 CloudDB 集合、openid 数据隔离、子女绑定、超时与 SDK 约束）。当修改 cloudfunctions/、miniprogram/services/、CloudDB 集合字段或调试云开发权限/数据时使用。
---

# 小鹅陪练 CloudBase 开发规范

## 现役映射（云环境 `cloud1-7gh2sy5r1102b28c`）

- 身份续接：`authService`（读 `elders`、`caregiver_bindings`）
- 老人档案：`elderService` ↔ `elders`（按 `ownerOpenId` 隔离）
- 每日训练：`trainingService` ↔ `training_progress`（联动最新筛查与姿态记录）
- 6.26 筛查：`assessmentService` ↔ `assessment_reports`（含 `dimensionScores`/`dimensionStates`/`safetyFlags`/`recommendationProfile`）
- 子女绑定：`bindingService` ↔ `caregiver_bindings`（`ownerOpenId` + `caregiverOpenId`，云存储 `binding-qrcodes/*`）
- 姿态识别：`poseService` ↔ `pose_detection_records` + `action_standards`（`config.json` `timeout: 20`）
- 语音问答：`voiceService` ↔ `tts_audio_cache`（字段 `ttsModel`/`ttsVoice`，`config.json` `timeout: 20`）

## 硬边界与改动流程

1. 严守 `ownerOpenId` / `caregiverOpenId` 隔离；不同微信号不可互相越权读数。
2. 优先向后兼容地新增字段，不破坏现有返回结构与本地存储键。
3. 遵循“先改 `cloudfunctions/*` → 再同步 `miniprogram/services/*` → 最后调页面”的顺序，前端做好 `success=false` 与空数据兜底，不向老人暴露原始报错栈。
4. 切勿在每次 `App.onLaunch` 重复写库；`wx-server-sdk` 升级前须回归 `2.7.0` BigInt 序列化变更。
5. 修改任何集合/动作后同步 `CLOUD_DATABASE_SETUP.md`；**禁止未经用户确认执行云函数部署或破坏性删库**。
