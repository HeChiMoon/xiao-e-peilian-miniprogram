---
name: xiao-e-ai-pipelines
description: >-
  小鹅陪练姿态识别（阿里云 BodyPosture + OSS + poseService + camera 页）与语音问答（DashScope paraformer-v2 / qwen3.6-flash / cosyvoice-v3-flash + voiceService + chat 页）双 AI 链路开发规范。当调整 3 个核心动作评分、相机检测、ASR/LLM/TTS 超时预算或缓存时使用。
---

# 小鹅陪练双 AI 链路规范（姿态 + 语音）

## 1. 姿态识别链路（`poseService`）

- **现役 3 动作**：靠墙静蹲、坐姿直腿抬高、单腿站立（仰卧直腿抬高与旧 6 动作已停用，切勿私自复活；无实时 WebSocket 视频纠错）。
- **核心文件**：`cloudfunctions/poseService/index.js`、`miniprogram/services/poseService.js`、`miniprogram/pages/pose/{camera,history,detail}.js`。
- **上游硬限制**：图片 `JPEG/JPG/BMP/PNG`、`≤ 3 MB`、URL 禁中文空格、优先华东2上海标准 OSS 域名（非 CDN）；返回 18 关键点时 `Confident` 须兼容字符串与浮点；低置信度/缺失关键点按正常业务状态返回动作级友好建议，勿用泛化文案覆盖服务端诊断建议。

## 2. 语音问答链路（`voiceService`）

- **现役组件**：DashScope `paraformer-v2`（异步 ASR）+ `qwen3.6-flash`（问答）+ `cosyvoice-v3-flash`（`longanyang` 音色）+ 微信云存储与 `tts_audio_cache` 中转播放。
- **20s 超时预算铁律**：
  - `qwen3.6-flash` 默认混合思考，短科普问答必须显式传 `enable_thinking=false` 并限制 `max_completion_tokens`；
  - `paraformer-v2` 为异步排队接口，不可在单次 20s 云函数中盲等全链路（注册页仅需转写时应拆独立 `asrOnly`，禁止白跑 LLM + TTS）；
  - 上游失败必须降级返回文字并保留温和科普语气，严禁医疗诊断或疗效承诺。
