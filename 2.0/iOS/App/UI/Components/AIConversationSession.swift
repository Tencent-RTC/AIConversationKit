// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 通话页权限申请与 AIConversationClient 会话的生命周期绑定

import AVFoundation
import SwiftUI

/// 把通话页的出现 / 消失绑定到权限申请与 `AIConversationViewModel` 会话生命周期：
///
/// - 进入页面时才申请麦克风权限（进房成功后 startLocalAudio 需要），拿到结果后再进房；
/// - 离开页面（结束对话、返回首页）时注销监听并退房。
///
/// AIConversationClient 是单例且监听器全局唯一，必须由页面显式释放。
private struct AIConversationSessionModifier: ViewModifier {
    let viewModel: AIConversationViewModel
    /// 权限弹框可能比页面存活更久，用标志位丢弃迟到结果，避免退房后又发起一次进房。
    @State private var active = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                active = true
                requestMicrophone { granted in
                    guard active else { return }
                    if !granted {
                        AIConversationViewModel.warn("麦克风未授权，进房后无法采集本地语音")
                    }
                    // 拒绝授权也继续进房，只是本地音频不可用；用户可在系统设置里补授权
                    viewModel.onPageEnter()
                }
            }
            .onDisappear {
                active = false
                viewModel.onPageLeave()
            }
    }

    private func requestMicrophone(_ completion: @escaping (Bool) -> Void) {
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted:
            completion(true)
        case .denied:
            completion(false)
        default:
            session.requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }
}

extension View {
    func bindAIConversationSession(_ viewModel: AIConversationViewModel) -> some View {
        modifier(AIConversationSessionModifier(viewModel: viewModel))
    }
}
