# AIConversationKit

基于腾讯云 [TRTC](https://cloud.tencent.com/product/trtc) 的 AI 实时语音对话 Demo，提供 **iOS / Android / Web 三端完整源码**：三大对话场景、实时字幕、语音打断、摄像头视觉理解，以及从云 API 创建 AI 对话任务到 TRTC 进房通话的完整调用链。

> AIConversationKit provides iOS, Android & Web sample apps for building real-time, AI-powered voice conversations on top of Tencent RTC.

**请直接使用 `2.0/` 目录**：`2.0/Android`、`2.0/iOS` 与 `2.0/Web` 是可运行的完整场景 Demo。`1.0/` 为旧版 UI 组件库，仅作存档参考，见文末[历史版本](#历史版本10)。

## 效果预览

<table>
<tr>
<td><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/838b4029e97d11f1b89c525400ecee81.jpeg" alt="Demo 界面 1" /></td>
<td><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/838c8b61e97d11f19b16525400370dda.jpeg" alt="Demo 界面 2" /></td>
<td><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/838a2fa5e97d11f18e8352540073fd3b.jpeg" alt="Demo 界面 3" /></td>
<td><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/838aea73e97d11f1837a52540008be5a.jpeg" alt="Demo 界面 4" /></td>
</tr>
</table>

以上为 Android 端截图，iOS 端界面与场景基本一致，详见 [iOS Demo Quick Start](./2.0/iOS%20Demo%20Quick%20Start.md)。

## 功能特性

- **三大场景**：AI 客服（级联 `Cascade`）、AI 陪伴（端到端 `S2S`，`trtc-hy`）、AI 助手（级联 + 摄像头视觉理解）
- **实时字幕**：流式 ASR 字幕、字幕聊天记录、可开关的字幕浮层
- **自然交互**：自动轮次检测、点击或说话打断、AI 状态指示（聆听 / 思考 / 播报）
- **视觉理解**：摄像头预览、前后置切换、画面截图上行（`sendImage`）
- **音频能力**：麦克风开关、AI 回声消除、声纹降噪、音量 / 能量球动画
- **可配置**：LLM 服务商 / 模型 / 提示词、STT 参数、TTS 音色、空闲超时，三套场景提示词各自独立
- **三端一致**：Android、iOS 与 Web 的场景划分和配置字段基本对应

## 快速开始

### 环境准备

| 项目 | Android | iOS | Web |
| --- | --- | --- | --- |
| 开发环境 | Android Studio 2024.1+ | macOS + Xcode 15+ | Chrome / Edge |
| 工具链 | JDK **17**、Gradle 8.9（自带 wrapper） | CocoaPods 1.16.2+ | Node.js 20+、npm |
| SDK | Android SDK Platform 34、minSdk 24 | iOS 15.0+ | `trtc-sdk-v5` 5.22.0+ |
| 设备 | Android 7.0 (API 24+) **真机** | iOS 15.0+ **真机** | 电脑 |

> 模拟器无法真实验证麦克风与摄像头，请使用真机。工程请解压 / 克隆到**不含中文和空格**的路径。

### 1. 获取代码

```bash
git clone https://github.com/Tencent-RTC/AIConversationKit.git
```

也可在仓库首页 `Code → Download ZIP` 下载。

### 2. 开通服务并填写配置

1. 按[开通服务](https://cloud.tencent.com/document/product/647/140388)创建 TRTC 应用（已有应用可跳过）。
2. 打开配置文件并填入以下 7 项：

   | 平台 | 配置文件 |
   | --- | --- |
   | Android | `2.0/Android/app/src/main/java/com/tencent/trtc/aiconversation/app/config/AppConfig.java` |
   | iOS | `2.0/iOS/App/Config/AppConfig.swift` |
   | Web | `2.0/Web/config.json`（复制自 `config.example.json`） |

   | 字段（Android、Web / iOS） | 说明 |
   | --- | --- |
   | `SDK_APP_ID` / `sdkAppId` | [TRTC 控制台](https://console.cloud.tencent.com/trtc/app) → 应用管理，创建应用后获得 |
   | `SDK_APP_KEY` / `sdkAppKey` | 同页面「密钥」，用于本地计算 UserSig |
   | `CLOUD_SECRET_ID` / `cloudSecretId` | [腾讯云 CAM](https://console.cloud.tencent.com/cam/capi) → API 密钥 SecretId |
   | `CLOUD_SECRET_KEY` / `cloudSecretKey` | 同上 SecretKey |
   | `LLM_API_URL` / `llmApiUrl` | LLM 服务商 `chat/completions` 完整地址 |
   | `LLM_API_KEY` / `llmApiKey` | LLM 服务商 API Key |
   | `LLM_MODEL` / `llmModel` | 实际使用的模型名称 |

   其余字段（`CLOUD_REGION`、`LLM_TYPE`、场景提示词、TTS 音色、房间号等）保持默认即可。仓库中凭据字段**均为空**，不填写无法启动 AI 对话任务。

> [!WARNING]
> **安全提醒**：`SDK_APP_KEY`、`CLOUD_SECRET_KEY` 写在客户端会被打进安装包，容易被逆向获取。Demo 中的云 API 直连类位于 Android 的 `debug` 包 / iOS 的 `App/Debug/` 目录，**仅供本地调试**。正式环境必须把 UserSig 计算与云 API 调用放到业务服务端，App 只请求自己的服务端，参见 [UserSig 生成与校验](https://cloud.tencent.com/document/product/647/17275)。切勿将真实凭据提交到公开仓库。

### 3. 编译运行

**Android**：用 Android Studio `File > Open` 选择 `2.0/Android`，等待 Gradle Sync 完成，连接开启 USB 调试的真机后点击 `Run`（`Shift + F10`）。命令行可用：

```bash
cd 2.0/Android
./gradlew assembleDebug        # macOS / Linux
gradlew.bat assembleDebug      # Windows
```

**iOS**：

```bash
cd 2.0/iOS
pod install
open AIConversationDemo.xcworkspace
```

在 Xcode 中选中 `AIConversationDemo` target，于 `Signing & Capabilities` 登录 Apple ID 并选择自己的 Team，连接真机后按 `Cmd + R`。**务必打开 `.xcworkspace` 而非 `.xcodeproj`**，否则找不到本地 TRTC SDK。

**Web**：

```bash
cd 2.0/Web
npm ci
npm start
```

浏览器打开 <http://127.0.0.1:3180/>。

首次进入通话页需允许麦克风权限；使用 AI 助手视觉理解时还需允许相机权限。

更详细的步骤与排错见：

- [Android Demo Quick Start](./2.0/Android%20Demo%20Quick%20Start.md)
- [iOS Demo Quick Start](./2.0/iOS%20Demo%20Quick%20Start.md)
- [Web Demo Quick Start](./2.0/Web%20Demo%20Quick%20Start.md)

## 目录结构

```
AIConversationKit/
├── 2.0/
│   ├── Android/
│   │   ├── app/                      # Demo App（Compose 页面、ViewModel、AppConfig、debug 云 API）
│   │   ├── aiconversation/           # SDK 封装层（AIConversationClient 等 5 个类）
│   │   └── libs/                     # LiteAVSDK_Professional_13.6.0.20757.aar
│   ├── iOS/
│   │   ├── App/                      # Demo App（SwiftUI 页面、ViewModel、AppConfig、Debug）
│   │   ├── AIConversation/           # SDK 封装层（5 个 Swift 文件）
│   │   ├── AIConversationDemo.xcodeproj/
│   │   ├── libs/                     # TXLiteAVSDK_Professional 本地 pod
│   │   └── Podfile / Podfile.lock / project.yml
│   ├── Web/                          # Web Demo（Node.js + 原生 HTML / JavaScript）
│   ├── Android Demo Quick Start.md
│   ├── iOS Demo Quick Start.md
│   └── Web Demo Quick Start.md
├── 1.0/                              # 旧版 UI 组件库（存档，不再维护）
├── LICENSE
└── README.md
```

## 历史版本（1.0）

`1.0/` 是早期以「带 UI 的组件库」形态提供的版本（`1.0/Android/aiconversationkit`、`1.0/iOS/AIConversationKit.podspec`），只提供单一 AI 语音通话页，使用旧云 API `StartAIConversation`。现仅作存档，不再维护，建议统一基于 2.0 开发。另注：`1.0/iOS/README.md` 是历史遗留的无关文档（SuperPlayer），请勿参考。

## 常见问题

| 现象 | 排查方向 |
| --- | --- |
| 能进房但 AI 不说话 | 检查云 API 凭据与 `LLM_API_URL / LLM_API_KEY / LLM_MODEL`；过滤日志 `AIConversationRequest`，看「AI 对话任务创建失败」的具体错误码 |
| 进房失败 / 听不到声音 | 检查 `SDK_APP_ID` / `SDK_APP_KEY` 是否填写、设备网络、TRTC SDK 是否完整 |
| 字幕不显示 | 字幕依赖 AI 任务创建成功后的订阅指令，确认创建成功日志，并检查页面「字」开关 |
| iOS 找不到 TRTC SDK 头文件 | 确认打开的是 `.xcworkspace`，`libs/TXLiteAVSDK_Professional` 完整，必要时删除 `Pods/` 与 `Podfile.lock` 后重新 `pod install` |
| Android Gradle Sync 失败 | 确认 `JAVA_HOME` 指向 JDK 17，且 `libs/` 下 `.aar` 存在、`settings.gradle.kts` 的 `flatDir` 未被改动 |
| 多人串房 | Demo 用设备标识拼接房间号，同型号设备可能冲突，修改 `DEFAULT_ROOM_ID` / `DEFAULT_USER_ID`（iOS 为 `defaultRoomId` / `defaultUserId`） |

完整排错清单见三份 Quick Start 文档。

## 相关文档

- [开通 TRTC AI 对话服务](https://cloud.tencent.com/document/product/647/140388)
- [UserSig 生成与校验](https://cloud.tencent.com/document/product/647/17275)
- [TRTC 控制台](https://console.cloud.tencent.com/trtc/app) · [腾讯云 API 密钥](https://console.cloud.tencent.com/cam/capi)
- [问题反馈 Issues](https://github.com/Tencent-RTC/AIConversationKit/issues)

## License

[MIT](./LICENSE) © Tencent RTC Community
