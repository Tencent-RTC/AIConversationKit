# TRTC Web AI 语音对话 Demo（2.0）

本示例演示 **AI 助手（三段式）** 和 **AI 陪伴（混元 S2S）**。两种场景使用 Android 2.0 Demo 的请求参数，调用 `CreateVoiceConversation` 和 `DeleteVoiceConversation`。场景在进房前选择。

## 1. 准备本地配置

需要 Node.js 20 或更新版本。克隆本仓库后进入 `2.0/Web`，通过 npm 安装 `trtc-sdk-v5`（`^5.22.0`）；包内已包含 AI 对话插件和 WASM 资源。完整下载、配置与排错步骤见 [Web Demo Quick Start](../Web%20Demo%20Quick%20Start.md)。

在 Demo 目录复制配置模板。

macOS / Linux：

```sh
cp -n config.example.json config.json
```

Windows PowerShell：

```powershell
if (!(Test-Path config.json)) { Copy-Item config.example.json config.json }
```

编辑 `config.json` 并填写以下字段。该文件已被 Git 忽略，仅保存在本地。JSON 不支持注释或末尾逗号。若只看交互预览，可跳过配置。

| 字段 | 填什么 |
| --- | --- |
| `SDK_APP_ID` | [TRTC 控制台](https://console.cloud.tencent.com/trtc)的应用 ID，填数字，不加引号。 |
| `SDK_APP_KEY` | 同一 TRTC 应用的 `SDKSecretKey`。Node 用它生成本地用户和机器人的 `UserSig`。 |
| `CLOUD_SECRET_ID` / `CLOUD_SECRET_KEY` | [腾讯云访问管理](https://console.cloud.tencent.com/cam/capi)的 CAM `SecretId` / `SecretKey`。这是另一组密钥，用于签名云 API 请求；请使用只授予 TRTC 创建、删除对话任务权限的测试凭据。 |
| `CLOUD_REGION` | 与应用匹配的地域。支持 `ap-guangzhou`（默认）、`ap-beijing`、`ap-shanghai`、`ap-hongkong`。 |
| `LLM_TYPE` / `LLM_MODEL` | 仅三段式使用。按服务商设置类型（默认 `openai`）和模型名称。 |
| `LLM_API_URL` / `LLM_API_KEY` | 仅三段式使用。若服务商要求，填写完整的 `chat/completions` 地址和模型 API Key；留空的字段不会发送。 |

如只试 **AI 陪伴**，可以留空 LLM 配置，但 TRTC 应用须先开通 `trtc-hy` 混元 S2S 能力，参见 [S2S 接入文档](https://cloud.tencent.com/document/product/647/140332)。

## 2. 启动并体验

继续在 Demo 目录运行：

```sh
npm ci
npm start
```

打开 **<http://127.0.0.1:3180/>**。不能直接双击 `index.html`，也不能用纯静态服务代替 Node。页面会显示所选场景的配置检查结果。按页面顺序进房、授权麦克风、准备插件、创建任务。三段式的摄像头是可选的；S2S 不支持视觉理解。不配置凭据也可以点「体验交互预览」，用手机区域里的「切换 AI 状态」查看动效。模拟预览不会调用云 API 或访问设备。

体验完请先执行第五步「结束任务 / 退房」，再用 `Ctrl+C` 停止服务。若删除失败，可在第五步重试；如果页面已关闭，可重新打开页面，在删除请求页签填入原 `TaskId`，再从第五步提交。需要任务对应的 `SDK_APP_ID`、地域和 CAM 凭据；无需填写 `SDK_APP_KEY` 或 LLM 配置。修改配置后请**重启 Node 服务并刷新页面**。

## 常见问题

| 现象 | 怎么处理 |
| --- | --- |
| 页面提示配置未找到、无法读取或无法解析 | 确认已创建 `config.json` 并检查 JSON 格式；修改后重启服务。 |
| 无法连接本地服务 | 确认终端已运行 `npm start`，从终端显示的 `127.0.0.1` 地址打开。 |
| 3180 端口被占用 | 停掉占用端口的进程，或在 macOS/Linux 上运行 `AI_DEMO_PORT=3181 npm start`；PowerShell 可运行 `$env:AI_DEMO_PORT='3181'; npm start`。然后打开 <http://127.0.0.1:3181/>。 |
| 云 API 鉴权失败 / S2S 创建失败 | 检查 CAM 密钥和权限、应用 ID 与地域；S2S 还要确认应用已开通混元 S2S。仍有问题时用页面显示的 `RequestId` 排查。 |
| SDK 没有加载 | 确认已执行 `npm ci` 或 `npm install`，并且 `node_modules/trtc-sdk-v5/` 中包含 SDK、`plugins/ai-conversation/` 和 `assets/`。安装不完整时，删除 `node_modules/` 后重新执行 `npm ci`。 |
| 麦克风或摄像头不可用 | 检查浏览器站点权限和系统设备设置。AI 降噪启动失败时会自动使用原始麦克风音频，不影响后续对话。 |

浏览器只拿到本地用户的 `UserSig` 和脱敏的请求预览，不会收到长期密钥或机器人 `UserSig`。这个 Node 服务只监听本机回环地址，不要部署到公网。

