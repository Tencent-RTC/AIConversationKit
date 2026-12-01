// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 通话页 ViewModel 基类
//
// 三个通话页（AI 助手 / AI 客服 / AI 陪伴）共有的状态：麦克风开关，
// 以及 AIConversationClient 会话接入：
//   onPageEnter()  进房（SDK 在进房成功后自动订阅字幕）
//   onConversationStarted(codeOK) → AIConversationRequest 直连云 API 创建 AI 任务
//   onPageLeave()  注销监听并退房、直连云 API 停止 AI 任务
//
// AI 任务由客户端直连腾讯云 API 3.0 创建（级联 / S2S），凭据与 LLM 配置取自 AppConfig，
// 场景提示词 / 欢迎语 / TTS 参数由各通话页覆盖。

import Combine
import Foundation
import UIKit
import os.log

/// 一条聊天记录。`key` 由字幕的 roundId + 角色生成，用于定位同一轮次；
/// `text` 是该行「截至当前的完整文本」，流式片段会拼接到这里。
struct VoiceMessage: Identifiable, Equatable {
    let key: String
    let fromMe: Bool
    var text: String
    var isFinal: Bool = true

    var id: String { key }
}

class AIConversationViewModel: ObservableObject, AIConversationListener {

    static let log = OSLog(subsystem: "com.tencent.trtc.aiconversation.app",
                           category: "AIConversationViewModel")

    private static let robotIdSuffix = "_bot"

    // MARK: - 子类可覆盖的场景配置

    /// 是否使用端到端（S2S）模式创建 AI 任务。默认 false 走级联；
    /// 端到端只下发 S2SConfig，不下发 LLM / TTS 配置。
    var useS2S: Bool { false }

    /// 场景 LLM 系统提示词：级联作为 LLMConfig.SystemPrompt，S2S 作为 instructions 下发。
    var llmSystemPrompt: String { AppConfig.llmVoiceAssistantSystemPrompt }

    /// 场景欢迎语；nil 表示不下发（S2S 下使用默认欢迎语）。
    var welcomeMessage: String? { nil }

    /// 场景 TTS 参数 JSON 字符串。
    var ttsParams: String { AppConfig.ttsParams }

    // MARK: - UI 状态

    /// 麦克风是否开启。
    @Published private(set) var micOn = true

    /// 实时字幕驱动的聊天记录；同一轮次（roundId + 角色）流式更新时原位替换。
    @Published private(set) var messages: [VoiceMessage] = []

    /// 机器人状态，用于展示「正在说话 / 思考中」。
    @Published private(set) var agentState: AgentState = .idle

    /// 云 API 返回的 AI 任务 ID，供后续停止任务使用。
    private(set) var taskId: String?

    /// 最近一轮的用户发言；还没有字幕时给占位文案。
    var latestUserText: String {
        messages.last(where: { $0.fromMe })?.text ?? "等待你的发言…"
    }

    /// 最近一轮的 AI 回复。AI 回复可能按句流式下发成多行，要拼出「本轮完整回复」，
    /// 只取最后一行会丢掉前半句。
    var latestAiText: String {
        let lastUserIndex = messages.lastIndex(where: { $0.fromMe }) ?? -1
        let reply = messages[(lastUserIndex + 1)...]
            .filter { !$0.fromMe }
            .map(\.text)
            .joined()
        return reply.isEmpty ? "AI 正在聆听…" : reply
    }

    // MARK: - 会话

    /// 会话期间持有的单例引用；离开页面后置空。
    private var client: AIConversationClient?
    private(set) var sessionStarted = false

    /// 本次会话的房间 / 用户 / 机器人标识，进房与创建任务必须共用同一套。
    private let roomId = AppConfig.defaultRoomId
    private let localUserId = AppConfig.defaultUserId
    private lazy var robotUserId: String =
        AppConfig.robotId.isBlank ? localUserId + Self.robotIdSuffix : AppConfig.robotId

    // MARK: - 字幕合并状态：USER(ASR) 与 AGENT(LLM) 的拼接规则不同，各自独立维护

    /// 用户本轮已稳定的识别文本。
    private var userStableText = ""
    /// 用户本轮尚未稳定、可被后续结果替换的文本。
    private var userPendingText = ""
    private var userRoundKey: String?
    /// AI 本轮「截至当前的完整回复文本」。
    private var agentText = ""
    /// 当前逻辑轮次 ID（不随换行加后缀，用于判断轮次是否变化）。
    private var agentRoundKey: String?
    /// 当前这一行在 messages 里的 key，可能与 agentRoundKey 不同（带序号后缀）。
    private var agentLineKey: String?
    /// end=true 后本轮已结束，下一帧即使 roundId 相同也要另起一行。
    private var agentRoundClosed = false

    // MARK: - AIConversationListener

    func onConversationStarted(errorCode: Int, errorMessage: String) {
        guard errorCode == AIConversationError.codeOK else {
            Self.warn("进房失败，跳过创建 AI 任务：\(errorCode) \(errorMessage)")
            return
        }
        Self.info("进房成功，开始创建云端 AI 对话任务")
        startAiConversationTask()
    }

    func onSubtitle(_ item: SubtitleItem) {
        guard sessionStarted else {
            Self.warn("SUBTITLE ignored: 会话未启动, \(item)")
            return
        }
        let merged = item.role == .user ? mergeUserAsr(item) : mergeAgentReply(item)

        // 服务端在 VAD 起始、轮次收尾时会下发 text 为空的字幕帧。合并状态机
        // 照常更新（end / roundId 语义不能丢），但空帧既不新增行，也不能把
        // 已经显示的那一行清空，否则聊天列表会多出一条空白行。
        if item.text.isBlank || merged.text.isBlank {
            if item.isEnd {
                // 空定稿帧同样要收敛上一行的流式光标。它常带着新 roundId，
                // 这时按同角色最后一行兜底，否则光标会一直挂着。
                let index = messages.firstIndex(where: { $0.key == merged.key })
                    ?? messages.lastIndex(where: { $0.fromMe == merged.fromMe })
                if let index = index, !messages[index].isFinal {
                    messages[index].isFinal = true
                }
            }
            Self.info("SUBTITLE skip-empty key=\(merged.key) role=\(item.role.rawValue) isEnd=\(item.isEnd) action=\(merged.action) count=\(messages.count)")
            return
        }

        let message = VoiceMessage(key: merged.key, fromMe: merged.fromMe,
                                   text: merged.text, isFinal: item.isEnd)
        if let index = messages.firstIndex(where: { $0.key == merged.key }) {
            messages[index] = message
        } else {
            messages.append(message)
        }
        Self.info("SUBTITLE key=\(merged.key) role=\(item.role.rawValue) isEnd=\(item.isEnd) taskId=\(item.taskId) ts=\(item.timestampMs) action=\(merged.action) count=\(messages.count) delta=\(item.text) merged=\(merged.text)")
    }

    func onAgentStateChanged(_ state: AgentState) {
        let previous = agentState
        guard sessionStarted else {
            Self.warn("AGENT_STATE ignored: 会话未启动, \(previous) -> \(state)")
            return
        }
        agentState = state
        Self.info("AGENT_STATE \(previous) -> \(state)")
    }

    func onConversationStopped() {
        Self.info("会话结束")
    }

    func onError(_ error: AIConversationError) {
        Self.warn("AIConversationClient error: \(error)")
    }

    // MARK: - 字幕合并

    /// 合并结果：定位用的 key、是否用户消息、最终展示文本、以及日志用的动作名。
    private struct SubtitleMerge {
        let key: String
        let fromMe: Bool
        let text: String
        let action: String
    }

    /// 用户本段话（asrSubtitle）的合并，和 AI 回复的规则完全不同：
    ///  - isEnd=false：本次识别尚不稳定，text 是「本段话截至当前的完整结果」，
    ///    要替换掉上一次不稳定的结果（不是拼接）；
    ///  - isEnd=true：本次识别已稳定，先用它替换掉之前不稳定的数据，
    ///    再把它拼接到「上一个稳定片段」之后，成为新的稳定文本。
    /// 展示文本 = 稳定文本 + 当前不稳定文本。同一轮次只占一行。
    private func mergeUserAsr(_ item: SubtitleItem) -> SubtitleMerge {
        let prefix = SubtitleItem.Role.user.rawValue + "|"
        let key: String
        if !item.roundId.isBlank {
            key = prefix + item.roundId
        } else {
            key = userRoundKey ?? (prefix + String(item.timestampMs))
        }
        if key != userRoundKey {
            // 新一轮发言：清空上一轮的稳定/不稳定缓冲，另起一行
            userRoundKey = key
            userStableText = ""
            userPendingText = ""
            // 用户开口问问题时补一帧最新画面，让 AI 回答「你看这个」这类问题时
            // 有当下的画面可用；没开摄像头时 sendVideoSnapshot 会直接拒绝，无副作用。
            if !item.text.isBlank { sendCameraSnapshot() }
        }

        // 空文本帧只携带 end / roundId 语义，不能替换掉已经显示的识别结果。
        if item.text.isBlank {
            return SubtitleMerge(key: key, fromMe: true, text: userStableText + userPendingText,
                                 action: "empty-keep")
        }

        let action: String
        if item.isEnd {
            // 稳定：替换掉不稳定数据，并接到上一个稳定片段之后。
            // 若服务端在稳定帧下发的是「含之前稳定内容的全量文本」，直接替换避免重复。
            if !userStableText.isEmpty && item.text.hasPrefix(userStableText) {
                userStableText = item.text
                action = "stable-replace-full"
            } else {
                userStableText += item.text
                action = "stable-append"
            }
            userPendingText = ""
        } else {
            // 不稳定：整体替换上一片不稳定结果
            userPendingText = item.text
            action = "unstable-replace"
        }
        return SubtitleMerge(key: key, fromMe: true, text: userStableText + userPendingText, action: action)
    }

    /// AI 回复（llmSubtitle）的合并，见文档 140338：
    /// text 是「本轮回复截至当前的完整文本」，end=true 表示本轮回复结束。
    /// SubtitleMode=1（句子级同步）时每句单独回调，文本不以旧文本开头，
    /// 这时必须拼接才能保留前面已播报的句子；SubtitleMode=0 下发全量累积文本，
    /// 以旧文本开头则直接替换。两种形态都要兼容。
    private func mergeAgentReply(_ item: SubtitleItem) -> SubtitleMerge {
        let prefix = SubtitleItem.Role.agent.rawValue + "|"
        let roundId: String
        if !item.roundId.isBlank {
            roundId = prefix + item.roundId
        } else {
            roundId = agentRoundKey ?? (prefix + String(item.timestampMs))
        }
        let startNewLine = roundId != agentRoundKey || agentRoundClosed || agentLineKey == nil
        let key: String
        if startNewLine {
            // 同一 roundId 内另起一行时必须换 key，否则会覆盖上一行
            key = messages.contains(where: { $0.key.hasPrefix(roundId) })
                ? "\(roundId)|\(item.timestampMs)"
                : roundId
            agentRoundKey = roundId // 逻辑轮次不带后缀，避免下一帧被误判成新一轮
            agentLineKey = key
            agentText = ""
            agentRoundClosed = false
        } else {
            key = agentLineKey ?? roundId
        }
        // 空文本帧只更新轮次/结束状态，不改写本轮已累积的回复文本。
        if item.text.isBlank {
            if item.isEnd { agentRoundClosed = true }
            return SubtitleMerge(key: key, fromMe: false, text: agentText, action: "empty-keep")
        }
        let action: String
        if agentText.isEmpty {
            agentText = item.text
            action = "new-round"
        } else if item.text.hasPrefix(agentText) {
            agentText = item.text
            action = "replace-full"
        } else {
            agentText += item.text
            action = "append-fragment"
        }
        // 本轮回复结束。roundid 缺失时靠这个标志把下一帧分成新的一行。
        if item.isEnd { agentRoundClosed = true }
        return SubtitleMerge(key: key, fromMe: false, text: agentText, action: action)
    }

    // MARK: - 页面生命周期

    /// 进入通话页时调用：设置监听并进房。重复调用不会重复进房。
    func onPageEnter() {
        guard !sessionStarted else { return }
        let instance = AIConversationClient.shared
        client = instance

        let userSig = GenerateTestUserSig.genTestUserSig(
            sdkAppId: AppConfig.sdkAppId, secretKey: AppConfig.sdkAppKey, userId: localUserId)
        let startParams = StartParams(sdkAppId: AppConfig.sdkAppId, userId: localUserId,
                                      userSig: userSig, roomId: roomId)
        instance.setListener(self)
        let code = instance.start(startParams, robotId: robotUserId)
        guard code == AIConversationError.codeOK else {
            Self.warn("启动会话失败：\(code)")
            instance.setListener(nil)
            client = nil
            return
        }
        sessionStarted = true
    }

    /// 离开通话页时调用：停止云侧 AI 任务、注销监听、退房。幂等。
    func onPageLeave() {
        guard sessionStarted else { return }
        sessionStarted = false
        // 先停云侧任务再退房。若 start 的结果还没回来（taskId 为空），
        // 由 startAiConversationTask 的迟到回调补发 stop，避免任务残留计费。
        if let id = taskId { Self.stopAiConversationTask(id) }
        taskId = nil
        client?.setListener(nil)
        client?.stopLocalPreview()
        client?.stop()
        client = nil
        messages.removeAll()
        resetSubtitleMergeState()
        agentState = .idle
    }

    /// 清空两套字幕合并缓冲，避免下次会话沿用上一轮的 roundId 和累积文本。
    private func resetSubtitleMergeState() {
        userStableText = ""
        userPendingText = ""
        userRoundKey = nil
        agentText = ""
        agentRoundKey = nil
        agentLineKey = nil
        agentRoundClosed = false
    }

    // MARK: - 摄像头

    /// 开启本地摄像头预览（仅本地显示，不上行）。需要会话已启动且已取得相机权限；
    /// `view` 由界面创建并在预览期间保持挂载，ViewModel 不持有它。
    func startCameraPreview(_ view: UIView) {
        guard let current = client else {
            Self.warn("startCameraPreview: 会话未启动，未开启预览")
            return
        }
        let code = current.startLocalPreview(view)
        if code != AIConversationError.codeOK {
            Self.warn("startCameraPreview: 返回 \(code)，预览未开启")
        }
    }

    /// 切换前后摄像头，仅预览开启时有效。
    func switchCamera() {
        client?.switchCamera()
    }

    /// 截取当前摄像头画面发给 AI（视觉理解）。需要会话 READY 且预览已开启，否则只记日志。
    func sendCameraSnapshot() {
        guard sessionStarted, let current = client else { return }
        // 没开摄像头是常态（其他页面、或用户关了摄像头），静默跳过，不刷日志
        guard current.isLocalPreviewing else { return }
        let code = current.sendVideoSnapshot()
        if code != AIConversationError.codeOK {
            Self.warn("sendCameraSnapshot: 返回 \(code)，画面未发送")
        }
    }

    /// 关闭本地摄像头预览，幂等。
    func stopCameraPreview() {
        client?.stopLocalPreview()
    }

    // MARK: - 控制

    /// 打断 AI 当前播报，供「说话或点击打断」使用。
    func requestInterrupt() {
        guard sessionStarted, let current = client else { return }
        let code = current.interrupt()
        if code != AIConversationError.codeOK {
            Self.warn("打断失败：\(code)")
        }
    }

    /// 点击麦克风按钮：切换 UI 状态并同步调用 AIConversationClient.muteLocalAudio。
    func toggleMic() {
        micOn.toggle()
        let muted = !micOn // micOn=false 表示关闭麦克风，对应 SDK 的 muted=true
        guard let current = client else {
            Self.warn("toggleMic: 会话未启动，未调用 muteLocalAudio(\(muted))")
            return
        }
        let code = current.muteLocalAudio(muted)
        if code != AIConversationError.codeOK {
            // 进房完成前调用会返回 codeIllegalState，此时 UI 与 SDK 静音状态不一致
            Self.warn("toggleMic: muteLocalAudio(\(muted)) 返回 \(code)，静音未生效")
        } else {
            Self.info("toggleMic: muteLocalAudio(\(muted)) 已生效")
        }
    }

    /// 结束对话后恢复到初始状态，下次进入页面时从头开始。
    func reset() {
        micOn = true
    }

    // MARK: - AI 任务（云 API 直连）

    /// 进房成功后直连云 API 异步创建 AI 对话任务（CreateVoiceConversation）。
    /// 按 useS2S 选择端到端或级联；端到端下 llmSystemPrompt 作为 instructions 下发。
    private func startAiConversationTask() {
        let botUserSig = GenerateTestUserSig.genTestUserSig(
            sdkAppId: AppConfig.sdkAppId, secretKey: AppConfig.sdkAppKey, userId: robotUserId)
        let context = AIConversationRequest.RequestParams(
            sdkAppId: AppConfig.sdkAppId,
            llmType: AppConfig.llmType,
            llmModel: AppConfig.llmModel,
            llmApiUrl: AppConfig.llmApiUrl,
            llmApiKey: AppConfig.llmApiKey,
            roomId: roomId,
            agentUserId: robotUserId,
            agentUserSig: botUserSig,
            targetUserId: localUserId,
            llmSystemPrompt: llmSystemPrompt,
            ttsParams: ttsParams,
            welcomeMessage: welcomeMessage,
            s2s: useS2S)

        AIConversationRequest.start(.fromAppConfig, context) { [weak self] result in
            switch result {
            case .success(let id):
                // 请求是异步的，期间用户可能已结束对话并离开页面（甚至页面已释放）。
                // 任务已在云端创建，必须补发 stop，否则会一直占用计费资源。
                guard let self = self, self.sessionStarted else {
                    Self.warn("页面已离开，补发停止任务，TaskId=\(id)")
                    Self.stopAiConversationTask(id)
                    return
                }
                self.taskId = id
                Self.info("AI 对话任务创建成功，TaskId=\(id)")
            case .failure(let error):
                Self.warn("AI 对话任务创建失败：\(error)")
            }
        }
    }

    /// 直连云 API 异步停止 AI 对话任务；结果只记日志，页面已退出不再改 UI 状态。
    private static func stopAiConversationTask(_ id: String) {
        AIConversationRequest.stop(.fromAppConfig,
                                   .init(sdkAppId: AppConfig.sdkAppId, taskId: id)) { result in
            switch result {
            case .success:
                info("AI 对话任务已停止，TaskId=\(id)")
            case .failure(let error):
                warn("AI 对话任务停止失败：\(error)")
            }
        }
    }

    // MARK: - 日志

    static func info(_ message: String) {
        os_log("%{public}@", log: log, type: .info, message)
    }

    static func warn(_ message: String) {
        os_log("%{public}@", log: log, type: .default, "[W] " + message)
    }
}
