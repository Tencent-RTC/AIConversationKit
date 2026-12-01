// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - AI 对话 2.0 REST 请求（创建 / 删除语音对话任务）
//
// 客户端直连腾讯云 API 3.0（TC3-HMAC-SHA256 签名），与 Android 的 AIConversationRequest 对应。
//
// 安全提示：云 API 密钥放客户端仅适用于本地调试，会被打进 App 包且容易被逆向获取。
// 正式环境应由业务服务端调用本接口，App 只请求自己的服务端。
//
// 线程：start / stop 都是异步的，方法立即返回；签名与网络请求在后台完成，
// 成功/失败统一回调到主线程。

import CryptoKit
import Foundation
import os.log

enum AIConversationRequest {

    /// 调试开关：打印最终发送的请求体。请求体含 UserSig、LLM APIKey 等凭据，
    /// 仅在本地排查参数时打开，正式包必须保持 false。
    private static let dumpRequestPayload = false

    private static let log = OSLog(subsystem: "com.tencent.trtc.aiconversation.app",
                                   category: "AIConversationRequest")

    // MARK: - 腾讯云 API 3.0 公共参数

    private static let host = "trtc.tencentcloudapi.com"
    private static let endpoint = URL(string: "https://trtc.tencentcloudapi.com/")!
    private static let service = "trtc"
    private static let actionCreate = "CreateVoiceConversation"
    private static let actionDelete = "DeleteVoiceConversation"
    private static let version = "2019-07-22"
    private static let algorithm = "TC3-HMAC-SHA256"
    private static let contentType = "application/json; charset=utf-8"
    private static let signedHeaders = "content-type;host"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        return URLSession(configuration: config)
    }()

    // MARK: - 请求体的固定配置

    private static let roomIdTypeString = 1
    private static let conversationModeCascade = "Cascade"
    private static let conversationModeS2S = "S2S"
    private static let maxIdleTimeSeconds = 60
    private static let subtitleModeFast = 0
    private static let turnDetectionAuto = "auto"
    private static let interruptModeAuto = 0
    private static let interruptSpeechDurationMs = 200
    /// LLM 请求超时，2.0 单位是毫秒，范围 [1000,60000]。
    private static let llmTimeoutMs = 60_000
    /// LLM 采样温度。
    private static let llmTemperature = 0.7

    // MARK: - STT / TTS 配置

    /// ASR 服务商。
    static let sttProvider = "trtc"
    /// ASR 参数 JSON 字符串。
    static let sttParams = #"{"engine_model_type":"bigmodel","language":"zh","vad_silence_time":"1000","max_speak_time":"60000"}"#
    /// TTS 服务商。
    static let ttsProvider = "trtc"
    /// TTS 推流机器人 UserId，作为 AgentConfig.TTSPushRoomParams.UserId。
    private static let ttsBotUserId = "tts-bot-001"

    // MARK: - S2S（端到端）配置
    // trtc-hy（TRTC 自研 S2S / 混元）的 Params 合法字段由云 API 校验：
    //   voice / instructions / vad_type / asr / hosted_search
    // 注意：文档 140385 的 Model / APIKey / SystemPrompt / VoiceId 是 doubao 的字段，不适用于 trtc-hy。

    /// S2S 服务商。
    static let s2sProvider = "trtc-hy"
    /// S2S 音色（Params.voice）。
    private static let s2sVoice = "f1"
    /// S2S 托管联网搜索（Params.hosted_search）。
    private static let s2sHostedSearch = true
    /// S2S 默认欢迎语，场景未指定欢迎语时使用。
    private static let s2sDefaultWelcome = "你好呀"

    // MARK: - 回调错误码

    /// 云 API 凭据（SecretId / SecretKey / Region）未传或为空。
    static let errNotConfigured = -1
    /// 请求参数不满足协议必填项 / 取值非法。
    static let errInvalidParam = -2
    /// HTTP 非 2xx。
    static let errHTTP = -3
    /// HTTP 200，但云 API 返回了 Error，或响应格式异常。
    static let errAPI = -4
    /// 网络 IO / 签名计算异常。
    static let errNetwork = -5

    struct RequestError: Error, CustomStringConvertible {
        let code: Int
        let message: String
        var description: String { "[\(code)] \(message)" }
    }

    /// 成功返回 TaskId（stop 时回显入参）；在主线程回调。
    typealias Callback = (Result<String, RequestError>) -> Void

    // MARK: - 请求参数（按 140624 / 140623 输入参数 + 44055 数据结构）

    /// 云 API 公共参数：TC3 签名所需的密钥与地域。
    struct Credentials {
        let secretId: String
        let secretKey: String
        let region: String

        /// 从 AppConfig 读取。
        static var fromAppConfig: Credentials {
            Credentials(secretId: AppConfig.cloudSecretId, secretKey: AppConfig.cloudSecretKey,
                        region: AppConfig.cloudRegion)
        }
    }

    /// 创建 AI 对话任务的入参：配置值（SDKAppId、LLM 配置）与本次会话的动态值
    /// （房间号、机器人身份、场景提示词 / 音色）。start 只用这些值组装请求体。
    struct RequestParams {
        /// 必选：TRTC 应用 ID。
        var sdkAppId: Int
        /// 必选：大模型类型，如 "openai"。
        var llmType: String
        /// 必选：模型名称。
        var llmModel: String
        /// 模型 API 地址。
        var llmApiUrl: String?
        /// 模型 API 密钥。
        var llmApiKey: String?

        /// 必选：TRTC 房间号。
        var roomId: String
        /// 必选：AI 机器人 UserId。
        var agentUserId: String
        /// 必选：AI 机器人 UserId 对应的 UserSig。
        var agentUserSig: String
        /// 必选：机器人拉流目标，即本地用户 UserId。
        var targetUserId: String
        /// 场景系统提示词。
        var llmSystemPrompt: String?
        /// 场景 TTS 参数 JSON。
        var ttsParams: String
        /// 欢迎语。级联下发到 DialogConfig.WelcomeMessage（为空不下发）；
        /// S2S 下发到 S2SConfig.WelcomeMessage（为空时用默认欢迎语）。
        var welcomeMessage: String?
        /// 是否使用端到端（S2S）模式。true 时只下发 S2SConfig（llmSystemPrompt 作为
        /// instructions），LLM 相关字段可留空。
        var s2s: Bool = false
    }

    /// 140624 CreateVoiceConversation 输入参数。必填：sdkAppId、roomId、roomIdType、agentConfig。
    struct Params {
        var sdkAppId: Int
        var roomId: String
        /// 0 数字房间号，1 字符串房间号。
        var roomIdType: Int
        var agentConfig: AgentConfig
        /// "Cascade"（级联，默认）或 "S2S"（端到端）。
        var conversationMode: String?
        /// S2S 模式下必选。
        var s2sConfig: ProviderConfig?
        var s2sWelcomeMessage: String?
        /// Cascade 模式必选。
        var sttConfig: ProviderConfig?
        var llmConfig: LLMConfig?
        var ttsConfig: ProviderConfig?
        var dialogConfig: DialogConfig?
        var visionConfig: VisionConfig?
    }

    /// 140623 DeleteVoiceConversation 输入参数：SdkAppId + TaskId 都必填。
    struct StopParams {
        var sdkAppId: Int
        var taskId: String
    }

    /// 44055 VoiceConversationConfig：AI 机器人配置。
    struct AgentConfig {
        /// 必选：机器人 UserId，房间内必须唯一。
        var userId: String
        /// 必选：机器人 UserId 对应的 UserSig。
        var userSig: String
        /// 必选：机器人拉流目标，当前仅支持一个。
        var targetUserId: [String]
        /// 必选：TTS 推流机器人 UserId（TTSPushRoomParams.UserId）。
        var ttsPushRoomUserId: String
        /// 无推流超过该秒数自动关闭任务，范围 [5,86400]，默认 30。
        var maxIdleTime: Int?
        /// 过滤 LLM 输出中的括号内容，1~5。
        var filterBracketsContent: [Int]?
        /// 字幕模式，0 尽快显示，1 句子级实时显示。
        var subtitleMode: Int?
        /// 断句模式，"auto" / "manual"；S2S 模式下云 API 不允许下发。
        var turnDetectionMode: String?
    }

    /// STT / TTS / S2S 共用的 Provider + Params 结构。
    struct ProviderConfig {
        var provider: String
        /// 参数 JSON 字符串。
        var params: String
    }

    /// 44055 VoiceConversationLLMConfig：大模型配置。
    struct LLMConfig {
        var llmType: String
        var model: String
        var apiUrl: String?
        var apiKey: String?
        var systemPrompt: String?
        var failureMessage: String?
        var maxTokens: Int?
        var thinkingMode: Bool?
        var maxHistory: Int?
        var maxToolRound: Int?
        /// 请求超时，单位毫秒，范围 1000~60000，默认 10000。
        var timeout: Int?
        /// 采样温度，范围 0.0~2.0，默认 1.0。
        var temperature: Double?
        /// 采样概率，范围 0.0~1.0，默认 1.0。
        var topP: Double?
        var customHeaders: [(key: String, value: String)]?
        var customFields: [(key: String, value: String)]?
        /// 预置历史消息。
        var historyMessages: [(role: String, content: String)]?
    }

    /// 44055 VoiceConversationDialogConfig：对话管理配置。
    struct DialogConfig {
        /// 0 服务端自动打断（默认），1 端上发打断信令。
        var interruptMode: Int?
        /// 打断判定语音时长，单位 ms，默认 200。
        var interruptSpeechDuration: Int?
        var interruptKeywords: [String]?
        /// 静音多少秒后 Bot 主动追问，范围 0~300，0 表示关闭（默认）。
        var silenceFollowUp: Int?
        var silenceFollowUpText: String?
        var welcomeMessage: String?
    }

    /// 44055 VoiceConversationVisionConfig：视觉理解配置。
    struct VisionConfig {
        var enable: Bool
        /// 0 不落存储，1 落云存储。
        var storageType: Int?
    }

    // MARK: - 对外入口（均为异步）

    /// 异步创建 AI 对话任务（CreateVoiceConversation，140624）。
    /// 请求体在本方法内部组装，随后完成参数校验、TC3 签名与 HTTPS 请求，结果回调到主线程。
    static func start(_ credentials: Credentials, _ context: RequestParams, callback: @escaping Callback) {
        do {
            try validateContext(context)
            let params = try buildParams(context)
            try validateStart(credentials, params)
            let payload = try serialize(buildPayload(params))
            if dumpRequestPayload {
                logPayload(actionCreate, payload)
            }
            execute(credentials, action: actionCreate, payload: payload) { result in
                callback(result.flatMap { response in
                    guard let taskId = response["TaskId"] as? String, !taskId.isBlank else {
                        return .failure(RequestError(code: errAPI, message: "响应缺少 TaskId：\(truncate("\(response)"))"))
                    }
                    info("\(actionCreate) 成功，TaskId=\(taskId)，RequestId=\(response["RequestId"] as? String ?? "")")
                    return .success(taskId)
                })
            }
        } catch let error as RequestError {
            fail(callback, error)
        } catch {
            fail(callback, RequestError(code: errNetwork, message: "请求异常：\(error.localizedDescription)"))
        }
    }

    /// 异步删除 AI 对话任务（DeleteVoiceConversation，140623）。
    /// 建议在用户结束对话、离开通话页时调用，避免任务继续占用计费资源。
    static func stop(_ credentials: Credentials, _ params: StopParams, callback: @escaping Callback) {
        do {
            try validateStop(credentials, params)
            let payload = try serialize(["SdkAppId": params.sdkAppId, "TaskId": params.taskId])
            execute(credentials, action: actionDelete, payload: payload) { result in
                callback(result.map { response in
                    info("\(actionDelete) 成功，TaskId=\(params.taskId)，RequestId=\(response["RequestId"] as? String ?? "")")
                    return params.taskId
                })
            }
        } catch let error as RequestError {
            fail(callback, error)
        } catch {
            fail(callback, RequestError(code: errNetwork, message: "请求异常：\(error.localizedDescription)"))
        }
    }

    // MARK: - 校验

    private static func validateCredentials(_ c: Credentials) throws {
        if c.secretId.isBlank || c.secretKey.isBlank || c.region.isBlank {
            throw RequestError(code: errNotConfigured, message: "Credentials 需要 SecretId / SecretKey / Region")
        }
    }

    /// 入参必填项校验；协议层必填由 validateStart 统一覆盖。
    private static func validateContext(_ c: RequestParams) throws {
        if c.roomId.isBlank || c.agentUserId.isBlank || c.agentUserSig.isBlank || c.targetUserId.isBlank {
            throw RequestError(code: errInvalidParam, message: "RequestParams 需要 RoomId / 机器人身份 / 目标用户")
        }
        if c.sdkAppId <= 0 {
            throw RequestError(code: errInvalidParam, message: "RequestParams 需要 SdkAppId")
        }
        // LLM 配置只有级联模式需要
        if !c.s2s && (c.llmType.isBlank || c.llmModel.isBlank) {
            throw RequestError(code: errInvalidParam, message: "级联模式需要 LLMType / Model")
        }
    }

    /// 按 140624 必填项校验。
    private static func validateStart(_ credentials: Credentials, _ p: Params) throws {
        try validateCredentials(credentials)
        if p.sdkAppId <= 0 {
            throw RequestError(code: errInvalidParam, message: "SdkAppId 必须为正数")
        }
        if p.roomId.isBlank {
            throw RequestError(code: errInvalidParam, message: "RoomId 不能为空")
        }
        if p.roomIdType != 0 && p.roomIdType != 1 {
            throw RequestError(code: errInvalidParam, message: "RoomIdType 只能为 0 或 1")
        }
        let agent = p.agentConfig
        if agent.userId.isBlank || agent.userSig.isBlank {
            throw RequestError(code: errInvalidParam, message: "AgentConfig 需要 UserId / UserSig")
        }
        if agent.targetUserId.isEmpty {
            throw RequestError(code: errInvalidParam, message: "AgentConfig.TargetUserId 必填（当前仅支持一个）")
        }
        let botId = agent.userId.trimmingCharacters(in: .whitespaces)
        if agent.targetUserId.contains(where: { $0.trimmingCharacters(in: .whitespaces) == botId }) {
            throw RequestError(code: errInvalidParam, message: "机器人 UserId 不能与 TargetUserId 相同（房间内必须唯一）")
        }
        if agent.ttsPushRoomUserId.isBlank {
            throw RequestError(code: errInvalidParam, message: "AgentConfig.TTSPushRoomParams.UserId 必填")
        }
        if p.conversationMode?.caseInsensitiveCompare("S2S") == .orderedSame {
            if p.s2sConfig == nil {
                throw RequestError(code: errInvalidParam, message: "ConversationMode=S2S 时 S2SConfig 必填")
            }
        } else if p.sttConfig == nil || p.llmConfig == nil || p.ttsConfig == nil {
            // 140624：STTConfig / LLMConfig / TTSConfig 仅 Cascade 模式必填（默认模式）
            throw RequestError(code: errInvalidParam,
                               message: "ConversationMode=Cascade 时 STTConfig / LLMConfig / TTSConfig 必填")
        }
        try validateProvider("STTConfig", p.sttConfig)
        try validateProvider("TTSConfig", p.ttsConfig)
        try validateProvider("S2SConfig", p.s2sConfig)
    }

    private static func validateProvider(_ name: String, _ config: ProviderConfig?) throws {
        guard let config = config else { return }
        if config.provider.isBlank || config.params.isBlank {
            throw RequestError(code: errInvalidParam, message: "\(name) 的 Provider / Params 必须同时填写")
        }
    }

    /// 按 140623 必填项校验：SdkAppId + TaskId。
    private static func validateStop(_ credentials: Credentials, _ p: StopParams) throws {
        try validateCredentials(credentials)
        if p.taskId.isBlank {
            throw RequestError(code: errInvalidParam, message: "TaskId 不能为空")
        }
        if p.sdkAppId <= 0 {
            throw RequestError(code: errInvalidParam, message: "SdkAppId 必须为正数")
        }
    }

    // MARK: - 请求体组装

    /// 按 140624 组装完整 Params：全部取值都来自 RequestParams 与常量。
    /// 按 RequestParams.s2s 选择级联或端到端。
    private static func buildParams(_ c: RequestParams) throws -> Params {
        var agent = AgentConfig(userId: c.agentUserId, userSig: c.agentUserSig,
                                targetUserId: [c.targetUserId], ttsPushRoomUserId: ttsBotUserId,
                                maxIdleTime: maxIdleTimeSeconds, filterBracketsContent: nil,
                                subtitleMode: nil, turnDetectionMode: nil)

        if c.s2s {
            // S2S：只带 S2SConfig，不带 STT / LLM / TTS / Dialog / Vision（见 140332 / 140385）。
            // AgentConfig.SubtitleMode / TurnDetectionMode 在 S2S 下会被云 API 拒绝
            //（InvalidParameter），不能下发；AgentConfig 只保留与 index.py 一致的字段。
            let s2sParams = try buildS2SParams(c.llmSystemPrompt)
            let welcome = (c.welcomeMessage?.isBlank ?? true) ? s2sDefaultWelcome : c.welcomeMessage
            return Params(sdkAppId: c.sdkAppId, roomId: c.roomId, roomIdType: roomIdTypeString,
                          agentConfig: agent, conversationMode: conversationModeS2S,
                          s2sConfig: ProviderConfig(provider: s2sProvider, params: s2sParams),
                          s2sWelcomeMessage: welcome)
        }

        // 字幕模式与括号过滤都只对级联生效
        agent.subtitleMode = subtitleModeFast
        agent.filterBracketsContent = [1, 2]
        var llm = LLMConfig(llmType: c.llmType, model: c.llmModel)
        llm.apiUrl = c.llmApiUrl
        llm.apiKey = c.llmApiKey
        llm.timeout = llmTimeoutMs
        llm.temperature = llmTemperature
        llm.systemPrompt = c.llmSystemPrompt

        var dialog = DialogConfig()
        dialog.interruptMode = interruptModeAuto
        dialog.interruptSpeechDuration = interruptSpeechDurationMs
        dialog.welcomeMessage = c.welcomeMessage

        return Params(sdkAppId: c.sdkAppId, roomId: c.roomId, roomIdType: roomIdTypeString,
                      agentConfig: agent, conversationMode: conversationModeCascade,
                      sttConfig: ProviderConfig(provider: sttProvider, params: sttParams),
                      llmConfig: llm,
                      ttsConfig: ProviderConfig(provider: ttsProvider, params: c.ttsParams),
                      dialogConfig: dialog,
                      visionConfig: VisionConfig(enable: true))
    }

    /// 组装 trtc-hy 的 S2SConfig.Params（JSON 字符串）：voice + hosted_search 固定下发，
    /// instructions（系统提示词）仅在非空时下发。
    private static func buildS2SParams(_ instructions: String?) throws -> String {
        var o: [String: Any] = ["voice": s2sVoice, "hosted_search": s2sHostedSearch]
        o.putIfNotBlank("instructions", instructions)
        return try serialize(o)
    }

    /// 组装 CreateVoiceConversation 的 JSON 请求体。
    private static func buildPayload(_ p: Params) -> [String: Any] {
        var root: [String: Any] = [
            "SdkAppId": p.sdkAppId,
            "RoomId": p.roomId,
            "RoomIdType": p.roomIdType,
            "AgentConfig": buildAgentConfig(p.agentConfig),
        ]
        root.putIfNotBlank("ConversationMode", p.conversationMode)
        if let s2s = p.s2sConfig {
            var o: [String: Any] = ["Provider": s2s.provider, "Params": s2s.params]
            o.putIfNotBlank("WelcomeMessage", p.s2sWelcomeMessage)
            root["S2SConfig"] = o
        }
        if let stt = p.sttConfig {
            root["STTConfig"] = ["Provider": stt.provider, "Params": stt.params]
        }
        if let llm = p.llmConfig {
            root["LLMConfig"] = buildLlmConfig(llm)
        }
        if let tts = p.ttsConfig {
            root["TTSConfig"] = ["Provider": tts.provider, "Params": tts.params]
        }
        if let dialog = p.dialogConfig {
            root["DialogConfig"] = buildDialogConfig(dialog)
        }
        if let vision = p.visionConfig {
            var o: [String: Any] = ["Enable": vision.enable]
            o.putIfNotNil("StorageType", vision.storageType)
            root["VisionConfig"] = o
        }
        return root
    }

    private static func buildAgentConfig(_ a: AgentConfig) -> [String: Any] {
        var o: [String: Any] = [
            "UserId": a.userId,
            "UserSig": a.userSig,
            "TargetUserId": a.targetUserId,
            "TTSPushRoomParams": ["UserId": a.ttsPushRoomUserId],
        ]
        o.putIfNotNil("MaxIdleTime", a.maxIdleTime)
        if let brackets = a.filterBracketsContent, !brackets.isEmpty {
            o["FilterBracketsContent"] = brackets
        }
        o.putIfNotNil("SubtitleMode", a.subtitleMode)
        o.putIfNotBlank("TurnDetectionMode", a.turnDetectionMode)
        return o
    }

    private static func buildLlmConfig(_ l: LLMConfig) -> [String: Any] {
        var o: [String: Any] = ["LLMType": l.llmType, "Model": l.model]
        o.putIfNotBlank("APIUrl", l.apiUrl)
        o.putIfNotBlank("APIKey", l.apiKey)
        o.putIfNotBlank("SystemPrompt", l.systemPrompt)
        o.putIfNotBlank("FailureMessage", l.failureMessage)
        o.putIfNotNil("MaxTokens", l.maxTokens)
        o.putIfNotNil("ThinkingMode", l.thinkingMode)
        o.putIfNotNil("MaxHistory", l.maxHistory)
        o.putIfNotNil("MaxToolRound", l.maxToolRound)
        o.putIfNotNil("Timeout", l.timeout)
        o.putIfNotNil("Temperature", l.temperature)
        o.putIfNotNil("TopP", l.topP)
        if let headers = l.customHeaders, !headers.isEmpty {
            o["CustomHeaders"] = headers.map { ["Key": $0.key, "Value": $0.value] }
        }
        if let fields = l.customFields, !fields.isEmpty {
            o["CustomFields"] = fields.map { ["Key": $0.key, "Value": $0.value] }
        }
        if let history = l.historyMessages, !history.isEmpty {
            o["HistoryMessages"] = history.map { ["Role": $0.role, "Content": $0.content] }
        }
        return o
    }

    private static func buildDialogConfig(_ d: DialogConfig) -> [String: Any] {
        var o: [String: Any] = [:]
        o.putIfNotNil("InterruptMode", d.interruptMode)
        o.putIfNotNil("InterruptSpeechDuration", d.interruptSpeechDuration)
        if let keywords = d.interruptKeywords, !keywords.isEmpty {
            o["InterruptKeywords"] = keywords
        }
        o.putIfNotNil("SilenceFollowUp", d.silenceFollowUp)
        o.putIfNotBlank("SilenceFollowUpText", d.silenceFollowUpText)
        o.putIfNotBlank("WelcomeMessage", d.welcomeMessage)
        return o
    }

    private static func serialize(_ object: [String: Any]) throws -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let json = String(data: data, encoding: .utf8)
        else {
            throw RequestError(code: errAPI, message: "组装请求体失败")
        }
        return json
    }

    /// 打印最终发送的 JSON，按固定长度分片输出，避免单条日志被截断。
    /// 注意：payload 内含 LLM APIKey、UserSig 等敏感信息。
    private static func logPayload(_ action: String, _ payload: String) {
        info("PAYLOAD \(action), len=\(payload.count)")
        let chunkSize = 1000
        let chars = Array(payload)
        let total = (chars.count + chunkSize - 1) / chunkSize
        for i in 0..<total {
            let start = i * chunkSize
            let end = min(start + chunkSize, chars.count)
            info("PAYLOAD[\(i + 1)/\(total)]: \(String(chars[start..<end]))")
        }
    }

    // MARK: - TC3-HMAC-SHA256 签名（腾讯云 API 3.0 签名方法 v3）

    private static func buildAuthorization(payload: String, timestamp: Int, credentials: Credentials) -> String {
        let date = utcDate(timestamp)
        let credentialScope = "\(date)/\(service)/tc3_request"

        // CanonicalHeaders 中的 header 名必须小写、值去首尾空格、按字典序排列、每行以 \n 结尾
        let canonicalHeaders = "content-type:\(contentType)\nhost:\(host)\n"
        let canonicalRequest = "POST\n/\n\n\(canonicalHeaders)\n\(signedHeaders)\n\(sha256Hex(payload))"

        let stringToSign = "\(algorithm)\n\(timestamp)\n\(credentialScope)\n\(sha256Hex(canonicalRequest))"

        let secretDate = hmacSHA256(key: Data(("TC3" + credentials.secretKey).utf8), message: date)
        let secretService = hmacSHA256(key: secretDate, message: service)
        let secretSigning = hmacSHA256(key: secretService, message: "tc3_request")
        let signature = hex(hmacSHA256(key: secretSigning, message: stringToSign))

        return "\(algorithm) Credential=\(credentials.secretId)/\(credentialScope), "
            + "SignedHeaders=\(signedHeaders), Signature=\(signature)"
    }

    private static func utcDate(_ timestamp: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    private static func hmacSHA256(key: Data, message: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: key)))
    }

    private static func sha256Hex(_ text: String) -> String {
        hex(Data(SHA256.hash(data: Data(text.utf8))))
    }

    private static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - HTTPS POST + 响应解析

    /// 签名 + POST + 公共响应校验；成功时返回 Response 对象供各接口提取字段。回调在主线程。
    private static func execute(_ credentials: Credentials, action: String, payload: String,
                                completion: @escaping (Result<[String: Any], RequestError>) -> Void) {
        let timestamp = Int(Date().timeIntervalSince1970)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        // Content-Type 必须与参与签名的 canonicalHeaders 完全一致
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue(host, forHTTPHeaderField: "Host")
        request.setValue(buildAuthorization(payload: payload, timestamp: timestamp, credentials: credentials),
                         forHTTPHeaderField: "Authorization")
        request.setValue(action, forHTTPHeaderField: "X-TC-Action")
        request.setValue(String(timestamp), forHTTPHeaderField: "X-TC-Timestamp")
        request.setValue(version, forHTTPHeaderField: "X-TC-Version")
        request.setValue(credentials.region, forHTTPHeaderField: "X-TC-Region")
        request.httpBody = Data(payload.utf8)

        session.dataTask(with: request) { data, response, error in
            let result: Result<[String: Any], RequestError>
            if let error = error {
                warn("request failed: \(error.localizedDescription)")
                result = .failure(RequestError(code: errNetwork, message: "网络请求失败：\(error.localizedDescription)"))
            } else {
                let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let httpCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                if !(200..<300).contains(httpCode) {
                    result = .failure(RequestError(code: errHTTP, message: "HTTP \(httpCode)：\(truncate(body))"))
                } else {
                    result = parseResponse(data ?? Data(), body: body)
                }
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    /// 校验所有云 API 共用的响应外壳。
    /// 正常：{"Response":{...}}；业务失败：{"Response":{"Error":{"Code":..,"Message":..}}}。
    private static func parseResponse(_ data: Data, body: String) -> Result<[String: Any], RequestError> {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(RequestError(code: errAPI, message: "响应 JSON 解析失败：\(truncate(body))"))
        }
        guard let response = root["Response"] as? [String: Any] else {
            return .failure(RequestError(code: errAPI, message: "响应缺少 Response 字段：\(truncate(body))"))
        }
        if let error = response["Error"] as? [String: Any] {
            let code = error["Code"] as? String ?? "Unknown"
            let message = error["Message"] as? String ?? "无错误描述"
            return .failure(RequestError(code: errAPI, message: "\(code)：\(message)"))
        }
        return .success(response)
    }

    private static func fail(_ callback: @escaping Callback, _ error: RequestError) {
        DispatchQueue.main.async { callback(.failure(error)) }
    }

    private static func truncate(_ text: String) -> String {
        text.count <= 300 ? text : String(text.prefix(300)) + "…"
    }

    private static func info(_ message: String) {
        os_log("%{public}@", log: log, type: .info, message)
    }

    private static func warn(_ message: String) {
        os_log("%{public}@", log: log, type: .default, "[W] " + message)
    }
}

private extension Dictionary where Key == String, Value == Any {
    mutating func putIfNotNil<T>(_ key: String, _ value: T?) {
        if let value = value { self[key] = value }
    }

    mutating func putIfNotBlank(_ key: String, _ value: String?) {
        if let value = value, !value.isBlank { self[key] = value }
    }
}
