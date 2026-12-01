// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation SDK - 公共类型定义（对应 Android 的 AIConversationDef）

import Foundation

/// 进房参数。业务侧调用自己的后端创建 AI 对话任务后，把凭证填入即可。
///
/// ```swift
/// let params = StartParams(sdkAppId: sdkAppId, userId: userId, userSig: userSig, roomId: roomId)
/// AIConversationClient.shared.start(params, robotId: robotId)
/// ```
///
/// 房间统一使用字符串房间号（官方文档推荐，对应创建任务时的 RoomIdType=1）。
public struct StartParams {
    public var sdkAppId: Int
    public var userId: String
    public var userSig: String
    public var roomId: String

    public init(sdkAppId: Int, userId: String, userSig: String, roomId: String) {
        self.sdkAppId = sdkAppId
        self.userId = userId
        self.userSig = userSig
        self.roomId = roomId
    }

    /// 各字段是否已填好：sdkAppId 为正，三个字符串均非空白。
    public var isValid: Bool {
        sdkAppId > 0 && !userId.isBlank && !userSig.isBlank && !roomId.isBlank
    }
}

/// 一条字幕，不可变。
///
/// 字段见文档 140338「实时字幕（客户端）」。同一个 `roundId` + `role` 会被多次回调：
/// `text` 是「该句(ASR) / 本轮(LLM) 截至当前的完整文本」，不是增量片段；
/// `isEnd` 来自 payload 的 end 字段，false 为中间结果、true 表示该句识别完成 / 本轮回复结束。
/// `roundId` 是对话轮次 ID（同一轮的 ASR 与 LLM 字幕相同），
/// `taskId` 是 AI 对话任务 ID（一个任务含多轮），两者不能混用。
public struct SubtitleItem: CustomStringConvertible {

    /// 字幕的说话方。
    public enum Role: String {
        /// 用户（ASR 识别结果）。
        case user = "USER"
        /// AI 机器人（LLM 回复文本）。
        case agent = "AGENT"
    }

    public let roundId: String
    public let role: Role
    public let text: String
    public let isEnd: Bool
    public let taskId: String
    /// 毫秒时间戳。用户字幕取 ASR 的 start_utc_ms；机器人字幕取本地接收时间。
    public let timestampMs: Int64

    public var description: String {
        "SubtitleItem{roundId='\(roundId)', role=\(role.rawValue), text='\(text)', isEnd=\(isEnd)}"
    }
}

/// 会话生命周期（内部使用）。失败后直接回到 idle，不单独设状态。
enum SessionState: String {
    /// 空闲，可调用 start。
    case idle = "IDLE"
    /// 正在进房；进房成功即进入 ready。
    case connecting = "CONNECTING"
    /// 连接成功，可以对话。
    case ready = "READY"
}

/// AI 机器人状态（agentState 消息的 state.code）。
public enum AgentState: Int, CustomStringConvertible {
    case idle = 0
    case listening = 1
    case thinking = 2
    case speaking = 3
    case interrupted = 4
    case finished = 5
    case unknown = -1

    public static func from(code: Int) -> AgentState {
        AgentState(rawValue: code) ?? .unknown
    }

    public var description: String {
        switch self {
        case .idle: return "IDLE"
        case .listening: return "LISTENING"
        case .thinking: return "THINKING"
        case .speaking: return "SPEAKING"
        case .interrupted: return "INTERRUPTED"
        case .finished: return "FINISHED"
        case .unknown: return "UNKNOWN"
        }
    }
}

extension String {
    /// 是否为空或只含空白字符。
    var isBlank: Bool {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
