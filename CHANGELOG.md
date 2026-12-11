# Changelog

All notable changes to nova_chat are documented here.

## [Unreleased]

## [0.2.0] - 2026-12-11

### Changed

- **升级到 Nova 5.0.2 / Mojo 1.2.0**，与 `nova_starter` 0.6.0、`nova_oauth` 0.3.0、
  `nova-demo` 同一依赖线。`pixi.toml` 与 `src/recipe.yaml` 的 pin 同步为
  `nova >=5.0.2,<6` + `mojo >=1.2.0,<1.3`，并补齐 `flare >=0.4.2,<0.5`、
  `json >=0.2.1,<0.3`、`max >=26.5.0,<27`、`python >=3.14.11,<3.15`。旧的 `<1.1` mojo 上界
  与 Nova 5.0.2 的 run pin 无交集，解算必炸；**两处 pin 必须同步改**。
- **移除本地开发树依赖**：`test` / `server` / `bin` 任务不再带 `-I ../nova/src`，
  直接用发布包构建。
- 版本号统一抬到 **0.2.0**：`src/nova_chat/version.mojo` 的 `__version__` 同时
  供 OpenAPI 规范使用，`pixi.toml` / `recipe.yaml` / 文档同步。

### Fixed

- **`mojo run main.mojo` 启动失败**：Nova 5.x 的 HTTP server core 直接调用
  `PyGILState_Ensure` / `Release`，JIT 里没有这些符号。新增 `scripts/build.sh`
  链接 `libpython3.14` 后再运行二进制，`pixi run server` 走这条链路。
- **Python 版本导致的运行时崩溃**：`python 3.14.0` / `python-gil 3.14.7` 的
  libpython 会触发 `PyRun_SimpleString symbol not found`；pin 到 `>=3.14.11,<3.15`
  后测试稳定通过。
- **空 `model` 字段**：请求体不带 `model` 时旧实现回 `"model":""`（与文档承诺的
  默认模型优先级矛盾）。现在统一回退到 `OPENAI_DEFAULT_MODEL`。
- **非法消息体 500**：`messages` 不是数组、消息缺少 `role` / `content` 时，旧实现
  抛 Python `KeyError` 并返回带内部细节的 500。现在校验后统一返回 400。
- **回显 SSE 单帧**：回显模式改为按 2 字符分片推送，贴近真实 LLM 的打字机效果；
  旧断言按整段文本匹配，已改为按帧拼接后校验。
- **前端 SSE 尾帧丢失**：按 `\n\n` 分帧时残留的最后一帧未在流结束时处理；同时
  兼容 CRLF 帧，失败时保留输入框内容以便重试。
- **窄屏标题断行**：模型路径很长时（如 `/app/public_models/Qwen3.6-27B`）移动端
  标题被挤成两行；下拉框限制宽度、隐藏副标题与图标，`title` 保留完整模型名。
- **测试旧二进制误判**：`scripts/test.sh` 每次先删 `/tmp/nova_chat_test` 再编译，
  编译失败不再伪装成上一次的通过结果。
- **recipe 解析失败**：`about.summary` 含未引用的冒号；`--skip-existing=all`
  会强制下载 conda-forge 全量 repodata（本机失败），改用 `local` 查重。
- **发布脚本吞错**：`scripts/publish.sh` 改用 `set -euo pipefail` 与 `sort -V`
  选最高版本，找不到包时明确失败。
- 去掉 `handlers.mojo` 里借用值转移的编译警告；文档站移除不存在的 favicon/logo 引用。

### Added

- `scripts/build.sh`（链接 libpython 的二进制构建）、`scripts/test.sh`、
  `scripts/smoke.sh`（8 步 HTTP 冒烟：health/models/chat/SSE/校验/非法消息/OpenAPI/docs）。
- `docs/images/screenshots/`：欢迎页、多轮对话、移动端三张截图和 27 秒 WebM 演示视频；
  全部来自真实 vLLM（`10.107.6.50:8889`，Qwen3.6-27B）链路，不再是回显假数据。
  README / docs 按 `nova_starter` 模式加入徽章、主图、截图表与视频链接。
- `scripts/vllm_no_thinking_proxy.py`：本地 OpenAI 兼容代理，为 Qwen3.6 等推理模型
  注入 `chat_template_kwargs={"enable_thinking": false}`，并在 `[DONE]` 后关闭 SSE，
  避免前端一直处于加载状态。
- 新增回归测试：缺省模型回退、非法消息结构、SSE 多帧；`test_chat_stream` 改为按帧
  拼接后校验完整文本。
- `CHANGELOG.md`、版本兼容表，README 与 docs 更新到 5.0.2 栈。
- `.gitignore` 补齐 `nova_chat_bin`、前端构建产物与 `.env.local`。
- `src/recipe.yaml` 增加 host 依赖与 `-I ${PREFIX}/lib/mojo` 预编译参数；测试门禁
  改为 `package_contents`，不再在测试目录联网重建环境。

### Verified

- `pixi run test`：11/11 通过（回显模式）。
- `pixi run bin && pixi run smoke`：8 步 HTTP 冒烟全过（SSE 实测 6 帧，SMOKE PASS）。
- 真实 vLLM 实测：`/api/chat` 与 `/api/chat/stream` 均返回 Qwen3.6-27B 的正式回答；
  浏览器多轮对话、跨域预检 204、移动端布局正常，截图与视频据此重采。
- `pixi run test` / `pixi run smoke` 为回显模式，仍 11/11 + 8/8 通过。
- `pixi run build`：conda 包构建成功，`lib/mojo/nova_chat.mojoc` 通过 contents 门禁。

## [0.1.0] - 2026-08-21

- 初版：Nova 0.5.x 后端 + Next.js 前端，打通 `/api/chat` 与 SSE 流式对话。
