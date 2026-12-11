# 版本兼容表

nova_chat `0.2.0` 目标 Nova `5.0.2` 框架线与 Mojo `1.2` 工具链，与 `nova_starter` `0.6.0`、`nova_oauth` `0.3.0`、`nova-demo` 使用同一套依赖。

| 组件 | 约束 | 说明 |
| --- | --- | --- |
| Nova | `>=5.0.2,<6` | `nova.mojoc` 由 Mojo 1.2.0 预编译 |
| Mojo | `>=1.2.0,<1.3` | 旧的 `<1.1` 区间与 Nova 5.0.2 run pin 无交集 |
| flare | `>=0.4.2,<0.5` | Nova 5.0.2 的 host/run 依赖（SSE API） |
| json | `>=0.2.1,<0.3` | Nova 5.0.2 的 host/run 依赖（file-scope import） |
| max | `>=26.5.0,<27` | `nova.mojoc` 公开闭包引用 `max.pipelines` |
| Python | `>=3.14.11,<3.15` | 链接行写死 `-lpython3.14`；3.14.0/3.14.7 会触发 `PyRun_SimpleString` 缺失 |

约束写在**两处**：`pixi.toml`（开发）与 `src/recipe.yaml`（`requirements.host` + `requirements.run`，消费者实际安装到的是后者）。改版本必须同时改，否则预编译或解算会失败。

## 历史

| nova_chat | Nova | Mojo | 状态 |
| --- | --- | --- | --- |
| `0.2.0` | `>=5.0.2,<6` | `>=1.2.0,<1.3` | 当前 |
| `0.1.0` | `>=0.5.4,<0.6` | `>=1.0.0` | 旧版，不再维护 |

完整变更见 [CHANGELOG](../CHANGELOG.md)。
