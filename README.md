# Nova Chat

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-0.2.0-blueviolet)](CHANGELOG.md)
[![GitHub Release](https://img.shields.io/github/v/release/mojothon/nova_chat)](https://github.com/mojothon/nova_chat/releases)
[![Tests](https://img.shields.io/badge/tests-11%2F11-brightgreen)](tests/test_chat.mojo)
[![Built with Nova 5.0.2](https://img.shields.io/badge/Built%20with-Nova%205.0.2-orange)](https://github.com/mojothon/nova)
[![Mojo 1.2.x](https://img.shields.io/badge/Mojo-1.2.x-blue)](https://www.modular.com/mojo)

前后端分离的 LLM 对话 Web 应用：后端用 [Nova](https://github.com/mojothon/nova)（Mojo），前端用 React + Next.js + Tailwind CSS。后端实现 OpenAI 兼容的 Chat Completions 接口，SSE 逐增量返回；前端用 `fetch` + `ReadableStream` 消费（POST 接口不能用 `EventSource`）。

![Nova Chat 多轮对话](docs/images/screenshots/02-conversation.png)

*真实场景：后端连接 `vllm serve /app/public_models/Qwen3.6-27B --port 8889`（`10.107.6.50:8889`），Qwen3.6-27B 经 SSE 逐字返回正式回答；截图未使用回显假数据。*

[观看 27 秒真实模型演示（WebM）](docs/images/screenshots/demo.webm)

## 功能亮点

- **真实流式**：`POST /api/chat/stream` 按增量推送 `data:` 帧；前端按空行分帧、兼容 CRLF、并在流结束时冲刷残留帧。
- **OpenAI 兼容**：`OPENAI_BASE_URL` 可指向 OpenAI / vLLM / Ollama / LM Studio；`model` > `OPENAI_DEFAULT_MODEL` > `llama2`；留空时回退到配置的默认模型。
- **开箱即用**：`NOVA_CHAT_ECHO=1` 本地回显（含分片 SSE），无需网络或 API key 即可跑测试、冒烟与演示。
- **API 文档**：`/openapi.json` 由路由表生成（版本取自 `version.mojo`），`/docs` 提供 Swagger UI（需能访问 unpkg CDN）。
- **CORS**：默认允许前端在 `http://localhost:3000` 跨域调用，包含 `OPTIONS` 预检。
- **一键验证**：`pixi run test`（11 项 in-process 测试）+ `pixi run smoke`（8 步真实 HTTP 冒烟）。

## 截图

| 欢迎页 / 模型下拉 | 多轮对话（桌面端） |
| --- | --- |
| ![欢迎页](docs/images/screenshots/01-welcome.png) | ![多轮对话](docs/images/screenshots/02-conversation.png) |

| 移动端布局 | 演示视频 |
| --- | --- |
| ![移动端](docs/images/screenshots/03-mobile.png) | [demo.webm](docs/images/screenshots/demo.webm) |

## 架构

```
┌──────────────┐   POST /api/chat(stream)   ┌──────────────────┐
│  Next.js     │ ──────────────────────────▶ │  Nova (Mojo)     │
│  前端 :3000   │ ◀────────────────────────── │  后端 :8091       │
│  React 19    │        SSE data: 帧         │  OpenAICompat    │
│  Tailwind    │                             │  Provider        │
└──────────────┘                             └────────┬─────────┘
                                                      │ OpenAI 兼容 API
                                                      ▼
                                          OpenAI / vLLM / Ollama / 任意兼容端点
```

## 快速开始

```bash
pixi install
pixi run server        # 构建并监听 127.0.0.1:8091
```

Nova 5.x 的 HTTP server core 直接调用 CPython C-API；`mojo run main.mojo` 的 JIT 缺少 `PyGILState_*`，会启动失败。`pixi run server` 因此先执行 `scripts/build.sh`（链接 `libpython3.14`）再运行 `nova_chat_bin`。也可单独构建：

```bash
pixi run bin
./nova_chat_bin
```

推荐用 `./start.sh` 启动：先加载 `OPENAI_*` 配置再运行二进制，避免 shell 中残留的旧 export 静默覆盖正式配置。配置来源优先级：`$NOVA_CHAT_ENV` → `./nova_chat.env` → `~/.env`。

前端：

```bash
cd frontend
npm install
npm run dev            # http://localhost:3000
```

`NEXT_PUBLIC_API_BASE` 指向后端（默认 `http://localhost:8091`），本地配置在 `frontend/.env.local`（不入库）。

| 环境变量 | 默认值 | 说明 |
| --- | --- | --- |
| `OPENAI_BASE_URL` | `http://127.0.0.1:11434/v1` | OpenAI 兼容端点根地址 |
| `OPENAI_DEFAULT_MODEL` | `llama2` | 默认模型；请求留空时生效 |
| `OPENAI_API_KEY` | （空） | 需要鉴权的端点才设置 |
| `NOVA_CHAT_ECHO` | （空） | `1` 时本地回显，测试无需 LLM |

### 连接真实 vLLM（Qwen3.6 等推理模型）

Qwen3.6 默认把思考过程放在 `reasoning` 字段里，Nova 5.0.2 的 `OpenAICompatProvider` 会把这些增量也推给前端，导致 `content` 为空。项目附带一个轻量本地代理，注入 `chat_template_kwargs={"enable_thinking": false}` 后再转发（含 SSE）：

```bash
VLLM_UPSTREAM=http://10.107.6.50:8889/v1 \
VLLM_API_KEY=... \
python3 scripts/vllm_no_thinking_proxy.py --port 8890
```

```bash
OPENAI_BASE_URL=http://127.0.0.1:8890/v1 \
OPENAI_API_KEY=... \
OPENAI_DEFAULT_MODEL=/app/public_models/Qwen3.6-27B \
./nova_chat_bin
```

若 shell 里有 `http_proxy` / `ALL_PROXY`（例如 `socks://...`），provider 会报 `UrlParseError: unsupported scheme 'socks'`；启动后端时请 `env -u http_proxy -u https_proxy -u all_proxy -u ALL_PROXY ...`。本页截图与视频均按这条真实链路采集。

## 目录结构

```
nova_chat/
├── main.mojo                  # 入口：app.run(host="127.0.0.1", port=8091)
├── pixi.toml                  # 依赖 + 任务（test/bin/server/smoke/build/publish）
├── src/nova_chat/
│   ├── app.mojo               # build_app()：CORS + 路由 + OpenAPI
│   ├── handlers.mojo          # health/models/chat_json/chat_stream + 输入校验
│   ├── llm.mojo               # provider() 与模型环境变量配置
│   └── version.mojo           # 统一版本常量（OpenAPI 也用它）
├── scripts/
│   ├── build.sh               # 链接 libpython，构建 nova_chat_bin
│   ├── test.sh                # 11 个后端测试（回显模式）
│   ├── smoke.sh               # 8 步 HTTP 冒烟
│   ├── vllm_no_thinking_proxy.py  # 推理模型关闭 thinking 的本地代理
│   └── publish.sh             # 上传 conda 包到 mojo-force
├── docs/images/screenshots/   # 截图 + 演示视频
├── tests/test_chat.mojo       # TestClient 测试，无需真实 LLM
├── frontend/                  # Next.js 15 + React 19 + Tailwind
└── CHANGELOG.md
```

## API

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/health` | 健康检查 |
| GET | `/api/models` | 可用模型列表 + 默认模型 |
| POST | `/api/chat` | 一次性对话，返回 `{"content","model","usage"}` |
| POST | `/api/chat/stream` | SSE 流式对话，每增量一个 `data:` 帧 |
| GET | `/openapi.json` | OpenAPI 3.0 规范 |
| GET | `/docs` | Swagger UI |

请求体（两个 POST 端点相同，`model`/`temperature`/`max_tokens` 均可选）：

```json
{ "messages": [{"role": "user", "content": "你好"}], "model": "gpt-4o" }
```

`messages[]` 中每项的 `role`/`content` 必须是非空字符串，格式错误统一返回 400；`model` 留空时使用 `OPENAI_DEFAULT_MODEL`。非流式 `/api/chat` 返回的是本项目自定义格式，不是 OpenAI 的 `choices` 结构。

## 测试

```bash
pixi run test                  # 11 项：health/models/chat/chat_multiturn/stream/
                               #        validation/cors/docs/model 回退/非法输入/多帧 SSE
pixi run bin && pixi run smoke # 8 步 HTTP 冒烟（无需 LLM）
```

`scripts/test.sh` 每次先删 `/tmp/nova_chat_test` 再编译，避免编译失败时误跑上一次的旧二进制。

真实链路：

```bash
curl -s -X POST http://127.0.0.1:8091/api/chat \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"用一句话介绍你自己"}],"model":"gpt-4o"}'
```

## 安装已发布版本

发布包托管在 [prefix.dev `mojo-force` channel](https://prefix.dev/channels/mojo-force)：

先在 `pixi.toml` 的 `[channels]` 中加入频道，再添加依赖：

```toml
[channels]
- https://prefix.dev/mojo-force
```

```bash
pixi add nova_chat
```

## 打包发布

```bash
make package           # precompile src/nova_chat
make build             # rattler-build 构建 conda 包
make test && make smoke
make publish           # 上传到 prefix.dev mojo-force（需 PREFIX_API_KEY）
```

`src/recipe.yaml` 的 `requirements.host` / `run` 与 `pixi.toml` 是两处独立 pin：改依赖必须同步，消费者实际安装到的是 recipe 里的约束。

## Why Nova

Nova Chat 展示了一个真实的全栈应用如何只用 Nova 提供中间件链、CORS、SSE、OpenAPI 与 HTTP 服务核心，把模型接入和产品体验留给应用本身。如果这个项目对你评估 Mojo Web 有帮助，欢迎给 [Nova](https://github.com/mojothon/nova) 点个星。

- [Nova on GitHub](https://github.com/mojothon/nova)
- [Mojo language](https://www.modular.com/mojo)
- [Nova package channel](https://prefix.dev/channels/mojo-force)

## 参与贡献

欢迎提交 [Issue](https://github.com/mojothon/nova_chat/issues) 或 Pull Request；开发前请先读 [CONTRIBUTING.md](CONTRIBUTING.md)。

## License

MIT
