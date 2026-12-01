// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation SDK - onAIConversationEvent 消息解析（内部使用）
//
// 协议见官方文档：
//  - onCommand：指令执行结果（connect / interrupt / sendImage）
//  - agentState (10102)：机器人状态
//  - asrSubtitle (10100) / llmSubtitle (10101)：字幕

import Foundation

/// 解析结果。
enum AIConversationEvent {
    /// 指令执行结果。
    case command(command: String, robotId: String, errCode: Int, errMsg: String)
    /// 机器人状态变化。
    case agent(robotId: String, state: AgentState)
    /// 字幕。
    case subtitle(robotId: String, item: SubtitleItem)

    var name: String {
        switch self {
        case .command: return "CommandEvent"
        case .agent: return "AgentEvent"
        case .subtitle: return "SubtitleEvent"
        }
    }
}

enum AIConversationEventParser {

    private static let eventOnCommand = "onCommand"
    private static let eventAgentState = "agentState"
    private static let eventAsrSubtitle = "asrSubtitle"
    private static let eventLlmSubtitle = "llmSubtitle"

    /// 解析 params JSON；无法识别或格式错误时返回 nil。
    static func parse(_ params: String) -> AIConversationEvent? {
        guard let data = params.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        else {
            return nil
        }
        let robotId = string(root["robotid"])
        let event = string(root["event"])

        switch event {
        case eventOnCommand:
            return .command(command: string(root["command"]),
                            robotId: robotId,
                            errCode: int(root["errCode"]) ?? 0,
                            errMsg: string(root["errMsg"]))
        case eventAgentState:
            guard let payload = payload(of: root),
                  let state = payload["state"] as? [String: Any],
                  let code = int(state["code"])
            else {
                return nil
            }
            return .agent(robotId: robotId, state: AgentState.from(code: code))
        case eventAsrSubtitle:
            return parseSubtitle(root, robotId: robotId, role: .user)
        case eventLlmSubtitle:
            return parseSubtitle(root, robotId: robotId, role: .agent)
        default:
            return nil
        }
    }

    private static func parseSubtitle(_ root: [String: Any], robotId: String,
                                      role: SubtitleItem.Role) -> AIConversationEvent? {
        guard let payload = payload(of: root) else { return nil }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let timestamp: Int64
        if role == .user {
            timestamp = int64(payload["start_utc_ms"]) ?? now
        } else {
            timestamp = now
        }
        let text = string(payload["text"]).trimmingCharacters(in: .whitespacesAndNewlines)
        let taskId = string(payload["taskid"])
        let roundId = string(payload["roundid"])
        let isEnd = payload["end"] as? Bool ?? false
        let item = SubtitleItem(roundId: roundId, role: role, text: text,
                                isEnd: isEnd, taskId: taskId, timestampMs: timestamp)
        return .subtitle(robotId: robotId, item: item)
    }

    private static func payload(of root: [String: Any]) -> [String: Any]? {
        (root["data"] as? [String: Any])?["payload"] as? [String: Any]
    }

    // MARK: - 宽松取值（与 Android 的 optString / optInt 行为一致）

    private static func string(_ value: Any?) -> String {
        switch value {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return ""
        }
    }

    private static func int(_ value: Any?) -> Int? {
        switch value {
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s)
        default: return nil
        }
    }

    private static func int64(_ value: Any?) -> Int64? {
        switch value {
        case let n as NSNumber: return n.int64Value
        case let s as String: return Int64(s)
        default: return nil
        }
    }
}
