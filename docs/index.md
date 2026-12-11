# Nova Chat

前后端分离的 LLM 对话 Web 应用：后端使用 [Nova](https://github.com/mojothon/nova) 5.x（Mojo），前端使用 React + Next.js + Tailwind CSS。

`0.2.0` 目标 **Nova `>=5.0.2,<6`** 与 **Mojo `1.2.x`**，与 `nova_starter` / `nova-demo` / `nova_oauth` 共用一套依赖。兼容表见 [version.md](version.md)。

![Nova Chat 多轮对话](images/screenshots/02-conversation.png)

*真实场景：Qwen3.6-27B 经 vLLM（`10.107.6.50:8889`）和 Nova 后端逐字返回正式回答，截图与视频均非回显假数据。*

[观看 27 秒真实模型演示（WebM）](images/screenshots/demo.webm)

## 功能

- `POST /api/chat`：一次性对话，返回 `{"content", "model", "usage"}`。
- `POST /api/chat/stream`：SSE 流式对话，每增量一个 `data:` 帧。
- `GET /api/models`：当前生效的默认模型；请求体留空时后端回退到该模型。
- `GET /openapi.json` + `GET /docs`：路由表生成的 OpenAPI 规范与 Swagger UI。
- 支持任意 OpenAI 兼容端点（OpenAI / vLLM / Ollama / LM Studio）。
- `NOVA_CHAT_ECHO=1` 回显模式：无网络、无 API key 即可测试与演示。
- 输入校验：非法 `messages[]` 返回 400，而不是 500。

## 截图

| 欢迎页 | 移动端布局 |
| --- | --- |
| ![欢迎页](images/screenshots/01-welcome.png) | ![移动端](images/screenshots/03-mobile.png) |

## 真实 vLLM

Qwen3.6 等推理模型默认把思考过程放进 `reasoning`，Nova 5.0.2 的 provider 会把思考增量也推给前端。用 `scripts/vllm_no_thinking_proxy.py` 在本地注入 `enable_thinking: false` 后再把 `OPENAI_BASE_URL` 指向它；完整命令见 [README](../README.md#连接真实-vllmqwen36-等推理模型)。

## 快速开始

```bash
pixi install
pixi run server        # 构建并启动后端 :8091
```

```bash
cd frontend
npm install
npm run dev            # 前端 :3000
```

Nova 5.x 的服务端核心需要链接 `libpython3.14`，因此用 `pixi run server`（内部执行 `scripts/build.sh`）而不是 `mojo run main.mojo`。

## 测试

```bash
pixi run test          # 11 项 TestClient 测试（回显模式）
pixi run bin && pixi run smoke   # 8 步 HTTP 冒烟
```

完整安装、环境变量与 API 示例见 [README](../README.md)；变更记录见 [CHANGELOG](../CHANGELOG.md)。
