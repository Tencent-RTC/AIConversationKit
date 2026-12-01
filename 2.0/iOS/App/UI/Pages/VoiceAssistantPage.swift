// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - AI 助手页

import AVFoundation
import SwiftUI
import UIKit

/// AI 助手页。摄像头 / 字幕开关决定舞台区展示聊天记录、能量球还是实时文本卡，
/// 状态与交互逻辑见 `VoiceAssistantViewModel`。
struct VoiceAssistantPage: View {
    @StateObject private var viewModel = VoiceAssistantViewModel()
    /// 结束对话后回调，由上层导航返回首页。
    let onEnd: () -> Void

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            // 摄像头开：本地摄像头画面铺在最底层，底部渐隐到背景色以衬托控制区
            if viewModel.cameraOn {
                CameraPreview(viewModel: viewModel)
                    .ignoresSafeArea()
                VStack {
                    Spacer()
                    LinearGradient(colors: [Color(argb: 0x00F5F7FB), Color(argb: 0xD1F5F7FB)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 284)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                NavBar(title: "AI 助手") {
                    // 切换摄像头入口只在摄像头开启时出现，位于「字」按钮左侧
                    if viewModel.cameraOn {
                        SwitchCameraButton(action: viewModel.switchCamera)
                    }
                    SubtitleButton(on: viewModel.subtitleOn, action: viewModel.toggleSubtitle)
                }

                ZStack(alignment: .top) {
                    if viewModel.showChat {
                        ChatList(messages: viewModel.messages, typing: viewModel.talking)
                    } else if viewModel.showOrb {
                        VoiceOrb().padding(.top, 87)
                    } else if viewModel.showCompact {
                        CompactCard(user: viewModel.latestUserText, ai: viewModel.latestAiText)
                            .padding(.top, 328)
                    }
                    Color.clear
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)

                InterruptButton(text: viewModel.statusText, talking: viewModel.talking,
                                action: viewModel.toggleInterrupt)

                HStack(spacing: 14) {
                    MicButton(micOn: viewModel.micOn, action: viewModel.toggleMic)
                    ControlButton(label: viewModel.cameraOn ? "摄像头开" : "摄像头已关",
                                  systemImage: viewModel.cameraOn ? "video.fill" : "video.slash.fill",
                                  style: viewModel.cameraOn ? .normal : .off,
                                  action: toggleCamera)
                    EndCallButton(action: endCall)
                }
                .padding(.top, 20)
                .padding(.bottom, 24)
            }
        }
        .bindAIConversationSession(viewModel)
    }

    private func endCall() {
        viewModel.reset()
        onEnd()
    }

    /// 摄像头权限在首次打开时才申请；拒绝授权则保持关闭，只记日志不弹提示。
    private func toggleCamera() {
        if viewModel.cameraOn {
            viewModel.toggleCamera()
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            viewModel.toggleCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async {
                    if granted {
                        viewModel.toggleCamera()
                    } else {
                        AIConversationViewModel.warn("相机未授权，无法开启本地摄像头")
                    }
                }
            }
        default:
            AIConversationViewModel.warn("相机未授权，无法开启本地摄像头")
        }
    }
}

// MARK: - 本地摄像头预览

/// 本地摄像头画面。出现时开启预览，消失（关闭摄像头或离开页面）时关闭。
/// 渲染 view 必须在预览期间保持挂载，所以由 UIViewRepresentable 持有同一个实例。
private struct CameraPreview: UIViewRepresentable {
    let viewModel: AIConversationViewModel

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        // 等视图挂到窗口后再开预览
        DispatchQueue.main.async { viewModel.startCameraPreview(view) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.viewModel.stopCameraPreview()
    }

    func makeCoordinator() -> Coordinator { Coordinator(viewModel: viewModel) }

    final class Coordinator {
        let viewModel: AIConversationViewModel
        init(viewModel: AIConversationViewModel) { self.viewModel = viewModel }
    }
}

// MARK: - 聊天记录

private struct ChatList: View {
    let messages: [VoiceMessage]
    let typing: Bool

    private static let bottomAnchor = "chat-bottom"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if messages.isEmpty && !typing {
                        Text("说点什么，和 AI 聊聊天吧")
                            .font(.system(size: 14))
                            .foregroundColor(Palette.muted)
                            .padding(.top, 16)
                    }
                    ForEach(messages) { msg in
                        ChatRow(message: msg)
                    }
                    if typing { TypingDots() }
                    Color.clear.frame(height: 1).id(Self.bottomAnchor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // 字幕是流式更新的（同一条记录的 text 会变长），新内容到来时自动滚到底部
            .onChange(of: messages.last?.text) { _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.bottomAnchor, anchor: .bottom) }
            }
            .onChange(of: messages.count) { _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.bottomAnchor, anchor: .bottom) }
            }
        }
    }
}

private struct ChatRow: View {
    let message: VoiceMessage

    var body: some View {
        // 未结束的字幕追加光标，表示该句仍在流式输出
        let text = !message.isFinal && !message.fromMe ? message.text + " ▍" : message.text
        if message.fromMe {
            HStack {
                Spacer(minLength: 0)
                Text(text)
                    .font(.system(size: 14))
                    .lineSpacing(4)
                    .foregroundColor(Palette.bubbleInk)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        UnevenBubble()
                            .fill(Palette.bubble)
                            .overlay(UnevenBubble().stroke(Palette.bubbleLine, lineWidth: 1))
                    )
                    .frame(maxWidth: 290, alignment: .trailing)
            }
        } else {
            Text(text)
                .font(.system(size: 14))
                .lineSpacing(4)
                .foregroundColor(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 右下角为小圆角的气泡形状（18 / 18 / 4 / 18）。
private struct UnevenBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let big: CGFloat = 18
        let small: CGFloat = 4
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.minX + big, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - big, y: rect.minY))
        path.addArc(withCenter: CGPoint(x: rect.maxX - big, y: rect.minY + big), radius: big,
                    startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - small))
        path.addArc(withCenter: CGPoint(x: rect.maxX - small, y: rect.maxY - small), radius: small,
                    startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX + big, y: rect.maxY))
        path.addArc(withCenter: CGPoint(x: rect.minX + big, y: rect.maxY - big), radius: big,
                    startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + big))
        path.addArc(withCenter: CGPoint(x: rect.minX + big, y: rect.minY + big), radius: big,
                    startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        path.close()
        return Path(path.cgPath)
    }
}

/// AI 说话中的三点跳动动画。
private struct TypingDots: View {
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    // 550ms 往复，三点依次错开 160ms
                    let phase = (t - Double(index) * 0.16) / 1.1 * 2 * .pi
                    let alpha = 0.25 + 0.75 * (1 - cos(phase)) / 2
                    Circle()
                        .fill(Palette.brand.opacity(alpha))
                        .frame(width: 5, height: 5)
                }
            }
            .frame(height: 22)
        }
    }
}

// MARK: - 纯语音活跃态：能量球

private struct VoiceOrb: View {
    @State private var breathing = false

    var body: some View {
        Image("voice_orb")
            .resizable()
            .scaledToFill()
            .frame(width: 300, height: 300)
            .clipShape(Circle())
            .scaleEffect(breathing ? 1.015 : 1)
            .accessibilityLabel("AI 对话活跃态")
            .onAppear {
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) {
                    breathing = true
                }
            }
    }
}

// MARK: - 摄像头开 + 字幕开：紧凑实时文本卡

private struct CompactCard: View {
    let user: String
    let ai: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("实时文本 · VoiceAI 正在说话")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Palette.brand)
            Text("你：\(user)")
                .font(.system(size: 12))
                .foregroundColor(Palette.muted)
            Text(ai)
                .font(.system(size: 14))
                .foregroundColor(Palette.ink)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.line, lineWidth: 1))
    }
}

// MARK: - 说话或点击打断

private struct InterruptButton: View {
    let text: String
    let talking: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    if talking { PulseHalo() }
                    Circle()
                        .fill(talking ? Palette.brand : Color(argb: 0xFFC6C4E4))
                        .frame(width: 17, height: 17)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(argb: 0xFFF7F6FF))
                        .frame(width: 5, height: 5)
                }
                Text(text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(argb: 0xFF636B86))
            }
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
