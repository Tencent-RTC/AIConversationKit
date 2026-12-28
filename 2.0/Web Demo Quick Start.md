本文介绍如何快速运行腾讯云 TRTC AIConversation Demo（Web 版）。

Web 版包含 AI 助手（Cascade）和 AI 陪伴（S2S）两种场景。AI 助手支持实时字幕、语音打断和视觉理解；AI 陪伴使用腾讯混元端到端语音模型。

## 环境准备

| 项目 | 要求 |
| --- | --- |
| 操作系统 | Windows / macOS / Linux |
| Node.js | 20 或更高版本，npm 随 Node.js 一起安装 |
| 浏览器 | 最新版 Chrome / Edge |
| 设备 | 带麦克风的电脑；体验视觉理解时需要摄像头 |

## 下载 Demo

【ZIP 下载】

1. 下载 Demo 的 [ZIP 包](https://liteav.sdk.qcloud.com/customer/AIConversation/latest/TRTC_AIConversation_latest.zip)。
2. 解压到本地，进入 `2.0/Web/`。

【GitHub 下载】

```bash
git clone https://github.com/Tencent-RTC/AIConversationKit.git
cd AIConversationKit/2.0/Web
```

也可以在 <https://github.com/Tencent-RTC/AIConversationKit> 选择 `Code` → `Download ZIP`，解压后进入 `AIConversationKit-main/2.0/Web/`。

## 配置 Demo

1. 按 [开通服务](https://cloud.tencent.com/document/product/647/140388) 创建 TRTC 应用，已有应用可跳过。

2. 在 `2.0/Web` 目录复制配置模板：

   macOS / Linux：

   ```bash
   cp -n config.example.json config.json
   ```

   Windows PowerShell：

   ```powershell
   if (!(Test-Path config.json)) { Copy-Item config.example.json config.json }
   ```

3. 打开 `config.json`，填写应用和模型信息：

   | 字段 | 说明 |
   | --- | --- |
   | `SDK_APP_ID` | [TRTC 控制台](https://console.cloud.tencent.com/trtc/app)中的应用 ID，填写数字 |
   | `SDK_APP_KEY` | 同一应用的 SDKSecretKey，用于生成 UserSig |
   | `CLOUD_SECRET_ID` / `CLOUD_SECRET_KEY` | [腾讯云 CAM](https://console.cloud.tencent.com/cam/capi) 中的 API 密钥，用于调用云 API |
   | `CLOUD_REGION` | 默认 `ap-guangzhou`，可选 `ap-beijing`、`ap-shanghai`、`ap-hongkong` |
   | `LLM_TYPE` | AI 助手使用的模型类型，默认 `openai` |
   | `LLM_MODEL` | AI 助手使用的模型名称 |
   | `LLM_API_URL` | 模型服务的 `chat/completions` 地址，按服务商要求填写 |
   | `LLM_API_KEY` | 模型服务的 API Key，按服务商要求填写 |

   AI 陪伴使用混元 S2S，LLM 字段可以留空。使用前需在 TRTC 应用中开通 `trtc-hy` 能力，详见 [S2S 接入文档](https://cloud.tencent.com/document/product/647/140332)。需要模型服务时，也可使用[腾讯云 TokenHub](https://cloud.tencent.com/act/pro/tokenplan)。

   `config.json` 已被 Git 忽略，可留在本地使用。配置文件采用标准 JSON 格式，正式环境的 UserSig 和云 API 调用由业务服务端完成。

## 安装与运行

在 `2.0/Web` 目录执行：

```bash
npm install
npm start
```

`trtc-sdk-v5` 5.22.0 及以上版本会随依赖一起安装，AI 对话插件和 AI 降噪资源也包含在该 npm 包中。

服务启动后，用浏览器打开 <http://127.0.0.1:3180/>。选择 AI 助手或 AI 陪伴，按照页面提示完成进房、插件准备和 AI 任务创建。首次进房时允许浏览器使用麦克风；AI 助手场景可按需开启摄像头。

体验结束后，在页面点击「结束任务 / 退房」，然后回到终端按 `Ctrl+C`。修改配置后，重启服务并刷新页面即可生效。

只想查看界面时，可以直接点击「体验交互预览」，无需填写凭据。

## 常见问题

1. **页面提示配置未找到或格式错误**

   确认 `2.0/Web/config.json` 已创建，并检查 JSON 中是否有多余的注释或逗号。修改配置后需要重启服务。

2. **3180 端口被占用**

   macOS / Linux 可以换一个端口启动：

   ```bash
   AI_DEMO_PORT=3181 npm start
   ```

   Windows PowerShell：

   ```powershell
   $env:AI_DEMO_PORT='3181'; npm start
   ```

   然后打开 <http://127.0.0.1:3181/>。

3. **页面提示 SDK 或 AI 对话插件未加载**

   在 `2.0/Web` 重新执行 `npm install`。如果依赖目录曾手动改动，可以删除 `node_modules/` 后执行 `npm ci`。

4. **进房失败或听不到声音**

   检查 `SDK_APP_ID`、`SDK_APP_KEY` 和网络，并确认浏览器已获得麦克风权限。具体错误可以在浏览器开发者工具的 Console 和 Network 中查看。

5. **能进房但 AI 不说话**

   检查 CAM 密钥、`CLOUD_REGION` 和应用 ID。AI 助手还需要检查 LLM 配置；AI 陪伴需要确认应用已开通混元 S2S。云 API 返回错误时，可记录页面中的 `RequestId` 进一步排查。

6. **字幕不显示**

   先确认 AI 任务创建成功，再检查页面上的字幕开关。

7. **麦克风或摄像头不可用**

   检查浏览器站点权限和系统设备设置，以及其他应用是否正在占用设备。AI 降噪启动失败时会自动使用原始麦克风音频，不影响后续对话。

8. **关闭页面后还需要删除 AI 任务**

   重新打开页面，在删除请求页签填入原 `TaskId`，再执行「结束任务 / 退房」。此时配置文件中保留应用 ID、地域和 CAM 密钥即可。
