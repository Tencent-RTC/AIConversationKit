// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation SDK - 唯一对外入口（单例）
//
// 只负责 TRTC 侧的编排：进房 → 状态/字幕回调 → interrupt → 退房。进房成功后
// 自动订阅字幕流，业务侧无需调用 enableSubtitle()（重连等场景仍可手动重订阅）。
// AI 对话任务的创建与停止由业务侧调用云 API 完成，凭证通过 start(_:robotId:) 传入。
//
// 线程：本类内部不做任何线程切换。所有方法必须在主线程调用，回调也在主线程触发
// （TRTCCloud 的 delegate 回调默认在主队列）。
// 本类不提供超时机制：若 SDK 迟迟不回调，会话会停留在连接中，
// 需要超时处理的调用方可在调用 start 后自行计时并调用 stop()。
//
// 生命周期：TRTCCloud 单例随本 Client 常驻进程；stop() 退房并回到 idle，
// 可再次 start。注意 AI 任务需由业务自行停止。

import Foundation
import UIKit
import os.log
import TXLiteAVSDK_Professional

public final class AIConversationClient: NSObject {

    // MARK: - 常量

    private static let log = OSLog(subsystem: "com.tencent.trtc.aiconversation",
                                   category: "AIConversationClient")

    /// 对外 API 日志统一前缀，便于按关键字过滤调用链。
    private static let apiIn = "API --> "
    private static let apiOut = "API <-- "

    private static let eventNameAIConversation = "onAIConversationEvent"
    private static let apiAIConversation = "aiConversation"
    /// 服务端协议名，作用是订阅机器人字幕，并非建立对话连接。
    private static let commandConnect = "connect"
    private static let commandInterrupt = "interrupt"
    /// 视觉理解：把一帧画面（JPEG + Base64）上行给 AI，见文档 140387。
    private static let commandSendImage = "sendImage"
    private static let imageFormatJPEG = "jpeg"
    /// 文档示例的 JPEG 压缩质量。
    private static let imageJPEGQuality: CGFloat = 0.8

    /// 进房前下发的音频场景配置：setAudioQualityEx 实验性接口及其两个参数值。
    private static let apiSetAudioQualityEx = "setAudioQualityEx"
    private static let audioQualitySystemVolumeType = 1
    private static let audioQualityAudioScene = 64

    /// 声纹降噪：enableVoiceprintDenoise 实验性接口。
    private static let apiEnableVoiceprintDenoise = "enableVoiceprintDenoise"

    /// 进房前下发的网络/音频私有配置：setPrivateConfig 实验性接口及其配置项。
    private static let apiSetPrivateConfig = "setPrivateConfig"
    private static let configKeyBandwidthSavingMode = "Liteav.Audio.common.bandwidth.saving.mode"
    private static let configKeyEosPacketInDtx = "Liteav.Audio.common.enable.send.eos.packet.in.dtx"
    private static let configKeyAudioMinCache = "Liteav.Network.audio.min.cache.anchor.v2"
    private static let configKeyAudioMaxCache = "Liteav.Network.audio.max.cache.anchor.v2"
    private static let privateConfigDefault = "0"
    private static let privateConfigValue = "0"
    private static let audioMinCacheMs = "100"
    private static let audioMaxCacheMs = "300"

    /// AI 回声消除模型类型（setPrivateConfig）。
    private static let configKeyAiEcModelType = "Liteav.Audio.common.ai.ec.model.type"
    private static let aiEcModelTypeValue = "7"
    private static let aiEcModelTypeDefault = "4"
    /// 关闭麦克风 SNR 选路（setPrivateConfig）。
    private static let configKeyDisableMicSnrSelection = "Liteav.Audio.common.disable.microphone.snr.selection"
    private static let disableMicSnrSelectionValue = "1024"
    private static let disableMicSnrSelectionDefault = "1"

    // MARK: - 单例与字段

    public static let shared = AIConversationClient()

    /// 监听器弱引用，避免单例反向持有页面。
    private weak var listener: AIConversationListener?
    private var trtc: TRTCCloud?

    private var sessionState: SessionState = .idle
    private var agentState: AgentState = .idle

    private var robotId: String?

    /// 已主动调用 exitRoom()、正等 SDK 的 onExitRoom 确认。该回调异步到达时
    /// 可能已经 start 了新会话，不能靠 isInRoom 判断它属于哪一届。
    private var expectingExitRoom = false

    /// 本地摄像头预览是否开启。预览独立于会话，由调用方负责在界面销毁时关闭。
    public private(set) var isLocalPreviewing = false

    /// 当前是否使用前置摄像头，每次开启预览都从后置开始。
    private var frontCamera = false

    private override init() {
        super.init()
        Self.info("AIConversationClient instance created")
    }

    // MARK: - 对外 API

    /// 设置事件监听器，同一时刻只有一个，后设置的会覆盖前者。传 nil 表示不再接收回调。
    /// 内部弱引用持有，页面释放后自动失效。
    public func setListener(_ listener: AIConversationListener?) {
        Self.info(Self.apiIn + "setListener(\(Self.typeOf(listener)))")
        self.listener = listener
    }

    /// 进房并启动 AI 对话。进房结果通过 onConversationStarted 的 errorCode 表达：
    /// codeOK 表示 AI 对话已可用，否则为进房错误码。仅在会话空闲时可调用。
    ///
    /// 参数或状态不合法时不产生任何回调，直接返回错误码。
    ///
    /// 进房成功后自动订阅字幕流，业务侧一般无需调用 enableSubtitle()；仅在
    /// 重连等需要重新订阅的场景手动调用即可。订阅失败只影响 onSubtitle 回调，
    /// 不影响 ASR / LLM / TTS 等对话能力。
    ///
    /// - Parameters:
    ///   - startParams: 进房凭证与房间号
    ///   - robotId: AI 机器人的 UserId，即创建任务时的 AgentConfig.UserId，
    ///     用于字幕订阅指令以及过滤本机器人的回调
    /// - Returns: codeOK 表示已发起进房；否则为 code* 错误码
    @discardableResult
    public func start(_ startParams: StartParams, robotId: String) -> Int {
        Self.info(Self.apiIn + "start(\(Self.describe(startParams)), robotId=\(robotId), state=\(sessionState.rawValue))")
        if isInRoom {
            return Self.logApiResult("start", AIConversationError.codeIllegalState, "already in room")
        }
        if !startParams.isValid || robotId.isBlank {
            return Self.logApiResult("start", AIConversationError.codeInvalidParam,
                                     "startParams=\(Self.describe(startParams)), robotId=\(robotId)")
        }

        self.robotId = robotId
        sessionState = .connecting
        enterRoom(startParams)
        return Self.logApiResult("start", AIConversationError.codeOK, "entering room")
    }

    /// 退房并结束会话。幂等，可在任意状态调用。
    /// 注意：AI 对话任务需由业务侧调用自己的后端停止，本方法不负责。
    public func stop() {
        Self.info(Self.apiIn + "stop(state=\(sessionState.rawValue), robotId=\(robotId ?? "nil"))")
        guard isInRoom else {
            Self.info(Self.apiOut + "stop ignored: not in room")
            return
        }
        // 主动停止，需要退房。
        endSession(needExitRoom: true)
        Self.info(Self.apiOut + "stop done, state=\(sessionState.rawValue)")
    }

    /// 打断 AI 当前播报。仅 ready 状态有效；状态不合法时不产生任何回调，直接
    /// 返回错误码。返回 codeOK 只表示指令已发出，不代表服务端执行成功。
    @discardableResult
    public func interrupt() -> Int {
        Self.info(Self.apiIn + "interrupt(state=\(sessionState.rawValue), robotId=\(robotId ?? "nil"))")
        guard sessionState == .ready, let robotId = robotId else {
            return Self.logApiResult("interrupt", AIConversationError.codeIllegalState, "requires READY")
        }
        sendAIConversationCommand(Self.commandInterrupt, botId: robotId)
        return Self.logApiResult("interrupt", AIConversationError.codeOK, "command sent")
    }

    /// 订阅 AI 机器人的字幕流。不调用它仅仅收不到 onSubtitle，ASR / LLM / TTS
    /// 等对话能力不受影响。可在会话进行中重复调用（例如重连后重新订阅）。
    /// 返回 codeOK 只表示指令已发出，不代表服务端订阅成功。
    @discardableResult
    public func enableSubtitle() -> Int {
        Self.info(Self.apiIn + "enableSubtitle(state=\(sessionState.rawValue), robotId=\(robotId ?? "nil"))")
        guard isInRoom, let robotId = robotId else {
            return Self.logApiResult("enableSubtitle", AIConversationError.codeIllegalState,
                                     "requires an active session")
        }
        sendAIConversationCommand(Self.commandConnect, botId: robotId)
        return Self.logApiResult("enableSubtitle", AIConversationError.codeOK, "command sent")
    }

    /// 静音/取消静音本地音频。仅在会话进行中有效；状态不合法时直接返回错误码。
    @discardableResult
    public func muteLocalAudio(_ muted: Bool) -> Int {
        Self.info(Self.apiIn + "muteLocalAudio(muted=\(muted), state=\(sessionState.rawValue))")
        guard isInRoom else {
            return Self.logApiResult("muteLocalAudio", AIConversationError.codeIllegalState, "not in room")
        }
        trtcCloud.muteLocalAudio(muted)
        return Self.logApiResult("muteLocalAudio", AIConversationError.codeOK, "applied")
    }

    /// 开启本地摄像头预览（初始为后置）。画面只在本地显示，不向房间推送视频流。
    /// 调用方需先取得相机权限，并保证 view 在预览期间一直挂载在界面上。
    /// 重复调用会以新的 view 重新开启预览。
    @discardableResult
    public func startLocalPreview(_ view: UIView?) -> Int {
        Self.info(Self.apiIn + "startLocalPreview(view=\(view == nil ? "nil" : "present"))")
        guard let view = view else {
            return Self.logApiResult("startLocalPreview", AIConversationError.codeInvalidParam, "view is nil")
        }
        let cloud = trtcCloud
        cloud.muteLocalVideo(.big, mute: true)
        frontCamera = false
        cloud.startLocalPreview(frontCamera, view: view)
        isLocalPreviewing = true
        return Self.logApiResult("startLocalPreview", AIConversationError.codeOK, "preview started")
    }

    /// 切换前后摄像头，仅在预览开启时有效。
    /// - Returns: 切换后是否为前置摄像头；预览未开启时保持原状态不变
    @discardableResult
    public func switchCamera() -> Bool {
        Self.info(Self.apiIn + "switchCamera(previewing=\(isLocalPreviewing))")
        guard isLocalPreviewing else { return frontCamera }
        frontCamera.toggle()
        _ = trtcCloud.getDeviceManager().switchCamera(frontCamera)
        return frontCamera
    }

    /// 截取当前本地摄像头画面并发送给 AI，AI 会结合用户随后的语音提问理解画面。
    /// 需要会话处于 ready 且本地预览已开启；创建任务时必须启用 VisionConfig，
    /// 且 LLM 必须是多模态模型，否则画面不会被理解。
    ///
    /// 截图是异步的。发送成功没有回调，失败时服务端经 onCommand 事件返回错误码。
    /// 返回 codeOK 只表示已开始截图，不代表图片已送达。
    @discardableResult
    public func sendVideoSnapshot() -> Int {
        Self.info(Self.apiIn + "sendVideoSnapshot(state=\(sessionState.rawValue), previewing=\(isLocalPreviewing), robotId=\(robotId ?? "nil"))")
        guard sessionState == .ready, let targetRobotId = robotId else {
            return Self.logApiResult("sendVideoSnapshot", AIConversationError.codeIllegalState, "requires READY")
        }
        guard isLocalPreviewing else {
            return Self.logApiResult("sendVideoSnapshot", AIConversationError.codeIllegalState,
                                     "local preview is not started")
        }
        // 截图回调是异步的，期间会话可能已结束或换了机器人，所以发送时用截图瞬间的 robotId。
        trtcCloud.snapshotVideo(nil, type: .big, sourceType: .view) { [weak self] image in
            let captured: UIImage? = image
            DispatchQueue.main.async {
                self?.onSnapshotCaptured(captured, targetRobotId: targetRobotId)
            }
        }
        return Self.logApiResult("sendVideoSnapshot", AIConversationError.codeOK, "snapshot requested")
    }

    /// 关闭本地摄像头预览。幂等；不随会话结束自动关闭，需由调用方显式调用。
    public func stopLocalPreview() {
        Self.info(Self.apiIn + "stopLocalPreview(previewing=\(isLocalPreviewing))")
        guard isLocalPreviewing else { return }
        isLocalPreviewing = false
        trtcCloud.stopLocalPreview()
    }

    // MARK: - 截图

    private func onSnapshotCaptured(_ image: UIImage?, targetRobotId: String) {
        guard let image = image else {
            Self.warn("snapshotVideo returned nil image")
            return
        }
        // 会话已结束或已切换到别的机器人，这张图不应再发给旧会话。
        guard sessionState == .ready, targetRobotId == robotId else {
            Self.warn("snapshot dropped: session changed, state=\(sessionState.rawValue)")
            return
        }
        guard let jpeg = image.jpegData(compressionQuality: Self.imageJPEGQuality) else {
            Self.error("failed to encode snapshot as JPEG")
            return
        }
        let payload: [String: Any] = [
            "format": Self.imageFormatJPEG,
            "image": jpeg.base64EncodedString(),
        ]
        sendAIConversationCommand(Self.commandSendImage, botId: targetRobotId, payload: payload)
        Self.info("snapshot sent, jpeg bytes=\(jpeg.count), size=\(Int(image.size.width * image.scale))x\(Int(image.size.height * image.scale))")
    }

    // MARK: - 会话状态

    /// 是否有进行中的会话（已进房且尚未退房）。
    private var isInRoom: Bool {
        sessionState == .connecting || sessionState == .ready
    }

    /// 是否正在等进房结果。
    private var isEnteringRoom: Bool {
        sessionState == .connecting
    }

    /// 该 robotId 是否属于当前进行中的会话，用于过滤迟到的、其他机器人的事件。
    private func isActiveRobot(_ id: String) -> Bool {
        !id.isEmpty && id == robotId && isInRoom
    }

    /// 更新机器人状态；仅在值变化时通知 UI。
    private func updateAgentState(_ state: AgentState) {
        guard agentState != state else { return }
        agentState = state
        dispatch { $0.onAgentStateChanged(state) }
    }

    /// 致命错误：先通知错误，再结束会话。
    private func failSession(_ error: AIConversationError, needExitRoom: Bool) {
        notifyError(error)
        endSession(needExitRoom: needExitRoom)
    }

    /// 结束本次会话：重置内部状态、按需退房，回到 idle 并通知 UI。
    ///
    /// 幂等：状态已不是进行中时直接返回。listener 可能在 onError 回调里调用
    /// stop()，没有这层保护会嵌套执行两次，导致重复退房和重复 onConversationStopped。
    ///
    /// - Parameter needExitRoom: 是否需要退房；被踢出房间等被动场景下房间已经没了，传 false
    private func endSession(needExitRoom: Bool) {
        guard isInRoom else { return }
        robotId = nil
        agentState = .idle

        if needExitRoom {
            let cloud = trtcCloud
            expectingExitRoom = true
            cloud.stopLocalAudio()
            cloud.exitRoom()
        }
        sessionState = .idle
        dispatch { $0.onConversationStopped() }
    }

    // MARK: - TRTC 调用

    /// 首次使用时创建 TRTCCloud 并注册回调，之后复用。
    private var trtcCloud: TRTCCloud {
        if let cloud = trtc { return cloud }
        let cloud = TRTCCloud.sharedInstance()
        cloud.addDelegate(self)
        trtc = cloud
        return cloud
    }

    private func enterRoom(_ startParams: StartParams) {
        let cloud = trtcCloud
        applyAIConversationAudioConfig(cloud)
        applyAIConversationNetworkConfig(cloud)
        let roomParams = TRTCParams()
        roomParams.sdkAppId = UInt32(startParams.sdkAppId)
        roomParams.userId = startParams.userId
        roomParams.userSig = startParams.userSig
        roomParams.strRoomId = startParams.roomId
        roomParams.role = .anchor
        cloud.enterRoom(roomParams, appScene: .videoCall)
    }

    private func applyAIConversationAudioConfig(_ cloud: TRTCCloud) {
        callExperimentalAPI(cloud, api: Self.apiSetAudioQualityEx, params: [
            "systemVolumeType": Self.audioQualitySystemVolumeType,
            "audioScene": Self.audioQualityAudioScene,
        ], logRequest: true)

        callSetPrivateConfig(cloud, Self.privateConfigItem(Self.configKeyAiEcModelType, Self.aiEcModelTypeValue,
                                                           default: Self.aiEcModelTypeDefault))
        callSetPrivateConfig(cloud, Self.privateConfigItem(Self.configKeyDisableMicSnrSelection,
                                                           Self.disableMicSnrSelectionValue,
                                                           default: Self.disableMicSnrSelectionDefault))
    }

    private func applyAIConversationNetworkConfig(_ cloud: TRTCCloud) {
        callSetPrivateConfig(cloud, Self.privateConfigItem(Self.configKeyBandwidthSavingMode, Self.privateConfigValue))
        callSetPrivateConfig(cloud, Self.privateConfigItem(Self.configKeyEosPacketInDtx, Self.privateConfigValue))
        callSetPrivateConfig(cloud, Self.privateConfigItem(Self.configKeyAudioMinCache, Self.audioMinCacheMs))
        callSetPrivateConfig(cloud, Self.privateConfigItem(Self.configKeyAudioMaxCache, Self.audioMaxCacheMs))
    }

    private static func privateConfigItem(_ key: String, _ value: String,
                                          default defaultValue: String = privateConfigDefault) -> [String: Any] {
        ["default": defaultValue, "key": key, "value": value]
    }

    /// 下发只含一个配置项的 setPrivateConfig：{"api":"setPrivateConfig","params":{"configs":[item]}}。
    private func callSetPrivateConfig(_ cloud: TRTCCloud, _ item: [String: Any]) {
        callExperimentalAPI(cloud, api: Self.apiSetPrivateConfig, params: ["configs": [item]], logRequest: true)
    }

    private func sendAIConversationCommand(_ command: String, botId: String,
                                           payload: [String: Any]? = nil) {
        var params: [String: Any] = ["command": command, "robotid": botId]
        if let payload = payload {
            params["payload"] = payload
        }
        callExperimentalAPI(trtcCloud, api: Self.apiAIConversation, params: params)
    }

    /// 组装 {"api": ..., "params": {...}} 并调用实验性接口。
    /// sendImage 的请求体含整张图片的 Base64，所以默认不打印请求内容。
    private func callExperimentalAPI(_ cloud: TRTCCloud, api: String, params: [String: Any],
                                     logRequest: Bool = false) {
        let request: [String: Any] = ["api": api, "params": params]
        guard JSONSerialization.isValidJSONObject(request),
              let data = try? JSONSerialization.data(withJSONObject: request),
              let json = String(data: data, encoding: .utf8)
        else {
            Self.error("failed to build \(api) request")
            return
        }
        _ = cloud.callExperimentalAPI(json)
        if logRequest {
            Self.info("callExperimentalAPI \(json)")
        }
    }

    private func onEnterRoomResult(_ result: Int) {
        guard isEnteringRoom else { return }

        if result <= 0 {
            // 进房失败：先回调结果，再清理会话（回到 idle，可再次 start）。
            let code = result
            dispatch { $0.onConversationStarted(errorCode: code, errorMessage: "enter room failed: \(code)") }
            endSession(needExitRoom: false)
            return
        }

        trtcCloud.startLocalAudio(.speech)
        sessionState = .ready

        let code = enableSubtitle()
        if code != AIConversationError.codeOK {
            Self.warn("auto enableSubtitle failed: \(code)")
        }
        dispatch { $0.onConversationStarted(errorCode: AIConversationError.codeOK, errorMessage: "") }
    }

    private func onCommandEvent(command: String, robotId: String, errCode: Int, errMsg: String) {
        guard isActiveRobot(robotId) else { return }
        Self.debug("onCommand: \(command), errCode=\(errCode), errMsg=\(errMsg)")
    }

    // MARK: - 事件派发

    private func notifyError(_ error: AIConversationError) {
        Self.warn("error: \(error)")
        dispatch { $0.onError(error) }
    }

    private func notifySubtitle(_ item: SubtitleItem) {
        // 同一轮次会流式回调多次（text 是截至当前的完整文本），流式过程用 debug，
        // 句子定稿用 info，避免刷屏又能在常规日志里看到完整对话。
        let line = "SUBTITLE role=\(item.role.rawValue), roundId=\(item.roundId), end=\(item.isEnd), taskId=\(item.taskId), ts=\(item.timestampMs), text=\(item.text)"
        if item.isEnd {
            Self.info(line)
        } else {
            Self.debug(line)
        }
        dispatch { $0.onSubtitle(item) }
    }

    /// 派发给当前监听器。
    private func dispatch(_ action: (AIConversationListener) -> Void) {
        guard let current = listener else { return }
        action(current)
    }

    // MARK: - 工具

    /// 打印 API 返回值并原样返回，方便在每个 return 分支记录实际结果。
    private static func logApiResult(_ api: String, _ code: Int, _ detail: String) -> Int {
        info(apiOut + "\(api) result=\(codeName(code)) (\(code)), \(detail)")
        return code
    }

    /// 只打印进房参数的非敏感字段。userSig 是登录凭证，任何情况下都不能写日志。
    private static func describe(_ params: StartParams) -> String {
        "startParams{sdkAppId=\(params.sdkAppId), userId=\(params.userId), roomId=\(params.roomId), userSig=\(params.userSig.isBlank ? "empty" : "present"), valid=\(params.isValid)}"
    }

    private static func typeOf(_ value: AnyObject?) -> String {
        guard let value = value else { return "nil" }
        return String(describing: type(of: value))
    }

    /// 把 SDK 自定义错误码转成可读名字；透传的底层错误码保留数字。
    private static func codeName(_ code: Int) -> String {
        switch code {
        case AIConversationError.codeOK: return "OK"
        case AIConversationError.codeIllegalState: return "ILLEGAL_STATE"
        case AIConversationError.codeInvalidParam: return "INVALID_PARAM"
        case AIConversationError.codeRoomExited: return "ROOM_EXITED"
        default: return "SDK_ERR"
        }
    }

    private static func debug(_ message: String) {
        os_log("%{public}@", log: log, type: .debug, message)
    }

    private static func info(_ message: String) {
        os_log("%{public}@", log: log, type: .info, message)
    }

    private static func warn(_ message: String) {
        os_log("%{public}@", log: log, type: .default, "[W] " + message)
    }

    private static func error(_ message: String) {
        os_log("%{public}@", log: log, type: .error, message)
    }
}

// MARK: - TRTCCloudDelegate

extension AIConversationClient: TRTCCloudDelegate {

    public func onEnterRoom(_ result: Int) {
        onEnterRoomResult(result)
    }

    public func onExitRoom(_ reason: Int) {
        // exitRoom() 的确认回调。它可能晚于新的 start，届时 isInRoom 已重新
        // 为 true，不能用状态判断归属；用显式标志认领并忽略，只认领一次。
        if expectingExitRoom {
            expectingExitRoom = false
            return
        }
        guard isInRoom else { return }
        // 非主动退房（被踢、房间解散等）：房间已经没了，无需再调 exitRoom。
        failSession(AIConversationError(code: AIConversationError.codeRoomExited,
                                        message: "exit room, reason=\(reason)"),
                    needExitRoom: false)
    }

    public func onError(_ errCode: TXLiteAVError, errMsg: String?, extInfo: [AnyHashable: Any]?) {
        let message = errMsg ?? ""
        let code = Int(errCode.rawValue)
        // 进房失败时 SDK 会同时触发 onEnterRoom(<0) 和 onError，由 onEnterRoom 统一处理。
        if isEnteringRoom {
            Self.warn("trtc error while entering room: \(code) \(message)")
            return
        }
        if isInRoom {
            failSession(AIConversationError(code: code, message: message), needExitRoom: true)
            return
        }
        Self.warn("trtc error ignored in \(sessionState.rawValue): \(code) \(message)")
    }

    public func onExperimentalEvent(_ eventName: String, params: String?) {
        guard eventName == Self.eventNameAIConversation, let params = params, !params.isEmpty else {
            Self.debug("RAW ignored: eventName mismatch or empty params")
            return
        }
        guard let event = AIConversationEventParser.parse(params) else {
            Self.warn("RAW parse returned nil, payload=\(params)")
            return
        }
        Self.debug("RAW parsed -> \(event.name)")
        switch event {
        case let .command(command, robotId, errCode, errMsg):
            onCommandEvent(command: command, robotId: robotId, errCode: errCode, errMsg: errMsg)
        case let .agent(robotId, state):
            if isActiveRobot(robotId) {
                updateAgentState(state)
            }
        case let .subtitle(robotId, item):
            if isActiveRobot(robotId) {
                notifySubtitle(item)
            } else {
                // 记录被过滤的字幕，便于区分「SDK 没发字幕」与「robotId / 状态不匹配」
                Self.debug("SUBTITLE ignored: robotId=\(robotId), current=\(self.robotId ?? "nil"), state=\(sessionState.rawValue)")
            }
        }
    }
}
