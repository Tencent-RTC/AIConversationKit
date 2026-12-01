// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - AI 陪伴页

import SwiftUI

/// AI 陪伴页：全屏数字人画面铺底，只在底部悬浮麦克风与结束对话两个按钮。
struct CompanionPage: View {
    @StateObject private var viewModel = CompanionViewModel()
    /// 结束对话后回调，由上层导航返回首页。
    let onEnd: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Palette.background.ignoresSafeArea()

            GeometryReader { proxy in
                Image("companion_full")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            .accessibilityLabel("AI 陪伴画面")

            HStack(spacing: 56) {
                MicButton(micOn: viewModel.micOn, action: viewModel.toggleMic)
                EndCallButton(iconTint: Color(argb: 0xFF241913), action: endCall)
            }
            .padding(.bottom, 24)
        }
        .bindAIConversationSession(viewModel)
    }

    private func endCall() {
        viewModel.reset()
        onEnd()
    }
}
