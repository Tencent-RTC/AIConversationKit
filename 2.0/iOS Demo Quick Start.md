本文主要介绍如何快速运行腾讯云 TRTC AIConversation Demo（iOS 版）。
<table>
<tr>
<td rowspan="2" colspan="1" ><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/5eda7051ed6f11f1837a52540008be5a.jpeg" alt="" /></td>

<td rowspan="2" colspan="1" ><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/5ee3ff1fed6f11f1a6c5525400a31896.jpeg" alt="" /></td>

<td rowspan="2" colspan="1" ><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/5eec5707ed6f11f1837a52540008be5a.jpeg" alt="" /></td>

<td rowspan="2" colspan="1" ><img src="https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/5ed92e98ed6f11f1b99a525400df33b8.jpeg" alt="" /></td>
</tr>

<tr></tr>
</table>

## 环境准备

|项目|要求|说明|
|---------|---------|---------|
|操作系统|**macOS**|Xcode 只能运行在 macOS 上|
|Xcode|**15 或更高**|用于打开工程、签名并安装到真机|
|iOS 设备|**iOS 15.0+ 真机**|模拟器无法真实验证麦克风与摄像头，也无法验证视觉理解|
|CocoaPods|建议 1.16.2|`brew install cocoapods`，用于生成本地 SDK 依赖和 `.xcworkspace`|
|Apple Developer 账号|免费账号即可|需要在 Xcode 中配置自己的开发者 Team，并在真机上信任证书|
|XcodeGen|**不需要**|仓库已提交 `AIConversationDemo.xcodeproj`，只有维护者修改 `project.yml` 时才需要|

## 下载 Demo

【ZIP 下载】
1. 下载 Demo 的 [ZIP 包](https://liteav.sdk.qcloud.com/customer/AIConversation/latest/TRTC_AIConversation_latest.zip)。

2. 解压到一个**不含中文和空格**的路径，例如：

``` bash
/Users/you/workspace/AIConversationKit-main
```
3. 进入 `AIConversationKit-main/2.0/iOS`，确认目录中有 `Podfile`、`Podfile.lock`、`project.yml`、`AIConversationDemo.xcodeproj`、`App/`、`AIConversation/`、`libs/TXLiteAVSDK_Professional/`。

> **说明：**
> 
> `xcworkspace` 和 `Pods/` 不随仓库提交，由客户本地执行 `pod install` 生成。路径含中文或空格时，CocoaPods / Xcode 工具链可能出现问题。
> 

【Github 下载】

**克隆仓库**：
``` bash
git clone https://github.com/Tencent-RTC/AIConversationKit.git
cd AIConversationKit/2.0/iOS
```

**或直接下载 ZIP**：
1. 打开 <https://github.com/Tencent-RTC/AIConversationKit>

2. 点击绿色按钮 `Code` → `Download ZIP`

3. 解压后进入 `AIConversationKit-main/2.0/iOS/`

## 配置 Demo
1. 获取 TRTC 应用信息，请根据 [开通服务](https://cloud.tencent.com/document/product/647/140388) 创建应用（如果已有 TRTC 应用，跳过此步骤）。

2. Demo 的账号信息集中在 `AppConfig.swift`：

   ``` bash
   App/Config/AppConfig.swift
   ```

   用文本编辑器打开，填写以下 8 项：

   |字段|获取位置|
   |---------|---------|
   |`SDK_APP_ID`|[TRTC 控制台](https://console.cloud.tencent.com/trtc/app) → 应用管理，创建应用后得到|
   |`SDK_APP_KEY`|同一页面的"密钥"字段，用于本地计算 UserSig|
   |`CLOUD_SECRET_ID`|[腾讯云 CAM 控制台](https://console.cloud.tencent.com/cam/capi) → API 密钥|
   |`CLOUD_SECRET_KEY`|同上|
   |`LLM_TYPE`|LLM 接入类型：openai（默认）/ hunyuan / deepseek / custom|
   |`LLM_API_URL`|LLM 服务商提供的 chat/completions 完整地址|
   |`LLM_API_KEY`|LLM 服务商的 API Key|
   |`LLM_MODEL`|实际使用的模型名称|

   其余字段（`CLOUD_REGION`、场景提示词、TTS 音色等）保持默认即可；如果没有LLM，建议使用[腾讯云TokenHub](https://cloud.tencent.com/act/pro/tokenplan)提供的LLM。
   > **警告：**
   > 
   > **安全提醒**：`sdkAppKey` 和 `cloudSecretKey` 写在客户端会被打进 App 包，容易被逆向获取。仓库里这些字段是**空的**，仅本地调试时填写。正式环境必须把 UserSig 计算和云 API 调用放到业务服务端，参考 [UserSig 生成与校验](https://cloud.tencent.com/document/product/647/17275)。
   > 

## 编译与运行
1. 终端进入 `2.0/iOS` 目录，执行：

   ``` bash
   pod install
   open AIConversationDemo.xcworkspace
   ```

   > **说明：**
   > 
   > 必打开生成的 `.xcworkspace`，**不要**直接打开 `.xcodeproj`，否则找不到 TRTC SDK。`pod install` 会读取 `Podfile` 中 `libs/TXLiteAVSDK_Professional` 的本地依赖，生成 `Pods/` 和 `.xcworkspace`。
   > 

2. 在 Xcode 中选中 `AIConversationDemo` target，在 `Signing & Capabilities` 里把自己的 Apple ID 登录到 Xcode，并选择自己的 **Team**（Bundle Identifier 为 `com.tencent.trtc.aiconversation.app`，如与已有 App 冲突请改成唯一值）。

   ![](https://write-document-release-1258344699.cos.ap-guangzhou.tencentcos.cn/100027984178/6e196368ed7b11f1837a52540008be5a.png)

3. 用数据线连接 iOS 15+ 真机，在真机上信任开发者证书，顶部设备栏选中该设备，按 `Cmd + R` 编译安装。

4. 首次进入通话页时，在弹窗中允许**麦克风**权限；使用 AI 助手（视觉理解）场景时还需允许**相机**权限。首页三张卡片分别进入 AI 客服 / AI 陪伴（S2S）/ AI 助手（支持摄像头视觉理解），点击「结束对话」回到首页。

## 常见问题
1. `pod install` **报找不到** `TXLiteAVSDK_Professional`

   确认 `libs/TXLiteAVSDK_Professional/` 目录存在且完整，`Podfile` 中的 `pod 'TXLiteAVSDK_Professional', :path => 'libs/TXLiteAVSDK_Professional'` 未被改动。也可删除 `Pods/` 和 `Podfile.lock` 后重新 `pod install`。

2. **Xcode 报签名失败 / 无法安装到真机**

   确认已在 Xcode 中登录 Apple ID 并选择自己的 Team；首次安装需在真机的 `设置 > 通用 > VPN 与设备管理` 中信任该开发者证书。免费账号的 App 有 7 天有效期，过期需重新安装。

3. **打开工程后找不到 TRTC SDK 头文件**

   确认打开的是 `AIConversationDemo.xcworkspace`，而不是 `AIConversationDemo.xcodeproj`。

4. **进房失败 / 听不到声音**

   确认 `sdkAppId` 和 `sdkAppKey` 已正确填写（未填写时 UserSig 会计算失败并返回空字符串），并检查设备网络。可用 macOS 的「控制台」App 按 subsystem `com.tencent.trtc.aiconversation` 过滤 `AIConversationClient` 日志，关注 `onEnterRoom` 返回码。

5. **能进房但 AI 不说话**

   检查 `AppConfig.swift` 里的云 API 密钥（`cloudSecretId` / `cloudSecretKey`）和 LLM 配置是否填对。在「控制台」App 中过滤 subsystem `com.tencent.trtc.aiconversation.app`、category `AIConversationRequest`：

   - 看到"AI 对话任务创建失败"：通常是云 API 凭据或 LLM 配置有误，日志中的 `[code] message` 会给出具体原因（如 `-1` 表示凭据未填写，`-4` 表示云 API 返回错误）。

   - 看到"进房失败，跳过创建 AI 任务"：回到上一条检查 TRTC 配置与网络。

6. **字幕不显示**

   字幕依赖 AI 对话任务创建成功后下发的订阅指令。确认日志中有 `CreateVoiceConversation 成功`，再检查页面上的字幕按钮是否处于开启状态。

7. **房间号冲突**

   Demo 用 `identifierForVendor` 前 8 位拼接房间号和用户 ID（见 `AppConfig.swift` 的 `defaultRoomId` / `defaultUserId`），同一台设备重装后可能变化。如需固定，直接修改这两个值即可；同一房间内本地用户 ID 与机器人 UserId（`robotId` 为空时默认为 `<本地 UserId>_bot`）必须唯一。

8. **需要重新生成 Xcode 工程**

   只有维护者修改了 `project.yml`、或 Xcode 版本与生成工程时差异过大导致工程不兼容时，才需要：

   ``` bash
   brew install xcodegen
   cd iOS
   xcodegen generate
   pod install
   ```

