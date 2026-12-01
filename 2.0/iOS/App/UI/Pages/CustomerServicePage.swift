// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - AI 客服页

import SwiftUI

/// AI 客服页：数字人画面 + 底部实时字幕，字幕可通过右上角「字」按钮开关。
struct CustomerServicePage: View {
    @StateObject private var viewModel = CustomerServiceViewModel()
    /// 结束对话后回调，由上层导航返回首页。
    let onEnd: () -> Void

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                NavBar(title: "AI 客服") {
                    SubtitleButton(on: viewModel.subtitleOn, action: viewModel.toggleSubtitle)
                }

                ZStack(alignment: .bottom) {
                    GeometryReader { proxy in
                        Image("agent_cam")
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                    }
                    .accessibilityLabel("AI 客服画面")

                    if viewModel.subtitleOn {
                        SubtitlePanel(user: viewModel.latestUserText, agent: viewModel.latestAiText)
                            .padding(16)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .animation(.easeInOut(duration: 0.25), value: viewModel.subtitleOn)

                HStack(alignment: .center, spacing: 14) {
                    MicButton(micOn: viewModel.micOn, action: viewModel.toggleMic)
                    // 状态指示，非按钮；文案与动画随 agentState 变化
                    AiStatusIndicator(label: viewModel.statusLabel, active: viewModel.statusActive)
                    EndCallButton(action: endCall)
                }
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .bindAIConversationSession(viewModel)
    }

    private func endCall() {
        viewModel.reset()
        onEnd()
    }
}

/// 画面底部的深色实时字幕面板：用户语音识别 + AI 回复。
private struct SubtitlePanel: View {
    let user: String
    let agent: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("实时字幕")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Color(argb: 0xFFB9DFFC))
            SubtitleLine(role: "我 · 语音识别", text: user,
                         background: Color(argb: 0xFF294052), roleColor: Color(argb: 0xFFB8DDF7))
            SubtitleLine(role: "AI 客服 · 回复", text: agent,
                         background: Color(argb: 0xFF204C6C), roleColor: Color(argb: 0xFFB8E4FF))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(argb: 0xE00D1726)))
    }
}

private struct SubtitleLine: View {
    let role: String
    let text: String
    let background: Color
    let roleColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(role)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(roleColor)
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(background))
    }
}
