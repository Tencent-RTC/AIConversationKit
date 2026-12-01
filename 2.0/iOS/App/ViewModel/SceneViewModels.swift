// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 三个通话页与首页的 ViewModel

import Foundation

// MARK: - AI 陪伴

/// 全屏数字人画面，只有麦克风与结束对话，无额外状态。本页使用端到端（S2S）模式创建 AI 任务。
final class CompanionViewModel: AIConversationViewModel {

    override var useS2S: Bool { true }

    override var llmSystemPrompt: String { AppConfig.llmCompanionSystemPrompt }
}

// MARK: - AI 客服

/// 字幕浮层与 AI 状态指示都来自 AIConversationClient 的回调（由基类汇总）：
///  - 字幕：latestUserText / latestAiText，随 onSubtitle 流式更新；
///  - AI 状态：agentState 映射为文案与是否播放波形动画。
final class CustomerServiceViewModel: AIConversationViewModel {

    override var llmSystemPrompt: String { AppConfig.llmCustomerServiceSystemPrompt }

    override var welcomeMessage: String? { "我是您的在线客服，有什么可以帮到您的？" }

    override var ttsParams: String { AppConfig.ttsParamsKefu }

    /// 实时字幕是否开启，进入页面时默认关闭。
    @Published private(set) var subtitleOn = false

    /// 状态指示下方的文案，由机器人状态驱动。
    var statusLabel: String {
        switch agentState {
        case .listening: return "AI 聆听中"
        case .thinking: return "AI 思考中"
        case .speaking: return "AI 回复中"
        case .interrupted: return "已打断"
        default: return "AI 待命"
        }
    }

    /// 思考 / 回复中波形条起伏，其余状态静止。
    var statusActive: Bool {
        agentState == .thinking || agentState == .speaking
    }

    /// 进房时 SDK 已自动订阅字幕流，这里只控制浮层显隐。
    func toggleSubtitle() {
        subtitleOn.toggle()
    }

    override func reset() {
        super.reset()
        subtitleOn = false
    }
}

// MARK: - AI 助手

/// 摄像头 / 字幕两个开关组合出四种布局：
///  - 摄像头关 + 字幕开：实时字幕聊天记录；
///  - 摄像头关 + 字幕关：纯语音活跃态能量球；
///  - 摄像头开 + 字幕开：全屏摄像头画面 + 紧凑的实时文本卡；
///  - 摄像头开 + 字幕关：仅全屏摄像头画面。
final class VoiceAssistantViewModel: AIConversationViewModel {

    override var welcomeMessage: String? { "你好，我是 AI 助手，有什么可以帮你？" }

    /// 摄像头是否开启。
    @Published private(set) var cameraOn = false

    /// 字幕 / 实时文本是否开启（仅控制 UI；SDK 没有取消订阅接口）。
    @Published private(set) var subtitleOn = true

    /// AI 是否正在播报，由机器人状态驱动，可点击打断。
    var talking: Bool { agentState == .speaking }

    /// 底部状态条文案，随机器人状态变化；AI 说话时提示可以说话或点击打断。
    var statusText: String {
        switch agentState {
        case .speaking: return "说话或点击打断"
        case .listening: return "正在聆听"
        case .thinking: return "正在思考"
        case .interrupted: return "已打断"
        default: return "AI 待命"
        }
    }

    var showChat: Bool { !cameraOn && subtitleOn }
    var showOrb: Bool { !cameraOn && !subtitleOn }
    var showCompact: Bool { cameraOn && subtitleOn }

    func toggleCamera() {
        cameraOn.toggle()
    }

    func toggleSubtitle() {
        subtitleOn.toggle()
    }

    /// 点击打断：交给 SDK 发打断指令，状态由 onAgentStateChanged 回调更新。
    func toggleInterrupt() {
        if talking { requestInterrupt() }
    }

    override func reset() {
        super.reset()
        cameraOn = false
        subtitleOn = true
    }
}

// MARK: - 首页

final class HomeViewModel: ObservableObject {

    /// 轻提示文案，为空表示不展示。
    @Published private(set) var toast = ""

    /// 从通话页结束对话回到首页后调用。
    func onCallEnded() {}

    func dismissToast() {
        toast = ""
    }
}
