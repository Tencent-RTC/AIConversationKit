// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation SDK - 事件监听器
//
// 所有方法均有空默认实现，按需实现。所有回调都在主线程触发。

import Foundation

public protocol AIConversationListener: AnyObject {

    /// 进房结果。
    /// - Parameters:
    ///   - errorCode: `AIConversationError.codeOK` 表示成功，否则为错误码
    ///   - errorMessage: 错误描述，成功时为空串
    func onConversationStarted(errorCode: Int, errorMessage: String)

    /// 会话结束。主动 stop，或启动失败、被移出房间等导致会话被清理时触发。
    /// 失败场景下会先收到 `onError`。
    func onConversationStopped()

    /// AI 机器人状态变化（空闲 / 聆听 / 思考 / 说话 / 被打断 / 已说完）。
    func onAgentStateChanged(_ state: AgentState)

    /// 字幕更新，见 `SubtitleItem`。
    func onSubtitle(_ item: SubtitleItem)

    /// 错误。致命错误（启动失败、被移出房间等）之后，会紧跟一次
    /// `onConversationStopped()`；非致命错误（如 interrupt 失败）会话继续。
    func onError(_ error: AIConversationError)
}

public extension AIConversationListener {
    func onConversationStarted(errorCode: Int, errorMessage: String) {}
    func onConversationStopped() {}
    func onAgentStateChanged(_ state: AgentState) {}
    func onSubtitle(_ item: SubtitleItem) {}
    func onError(_ error: AIConversationError) {}
}
