// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation SDK - 统一错误

import Foundation

/// 统一错误，不可变。
///
/// `code` 可能是 SDK 自定义的错误常量，也可能是透传的底层错误码
/// （进房结果、connect / interrupt 的 errCode、TRTC 的 onError 错误码）。
/// `message` 是可用于提示或日志的描述。
public struct AIConversationError: Error, CustomStringConvertible {

    /// start / interrupt 等同步接口的成功返回码。
    public static let codeOK = 0

    // SDK 自定义错误码用正数，便于与透传的底层错误码（多为负数）区分。
    public static let codeIllegalState = 1001
    public static let codeInvalidParam = 1004
    public static let codeRoomExited = 1005

    public let code: Int
    public let message: String

    public init(code: Int, message: String) {
        self.code = code
        self.message = message
    }

    public var description: String {
        "AIConversationError{code=\(code), message='\(message)'}"
    }
}
