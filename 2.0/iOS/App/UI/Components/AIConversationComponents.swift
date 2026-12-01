// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 通话页共用组件（导航栏 / 控制按钮 / 字幕开关 / AI 状态指示 / Toast）

import SwiftUI

// MARK: - 导航栏

/// 通话页顶部导航栏：居中标题 + 可选的右侧控件。
struct NavBar<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        ZStack {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Palette.ink)
            HStack(spacing: 8) {
                Spacer()
                trailing()
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 20)
    }
}

extension NavBar where Trailing == EmptyView {
    init(title: String) {
        self.title = title
        self.trailing = { EmptyView() }
    }
}

/// 导航栏右上角「字」字幕开关。
struct SubtitleButton: View {
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(on ? Palette.brandSoft : Palette.offBg)
                    .overlay(Circle().stroke(on ? Palette.brandSoftLine : Palette.offLine, lineWidth: 1))
                    .overlay(
                        Text("字")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(on ? Palette.brandInk : Palette.muted)
                    )
                if on {
                    Circle()
                        .fill(Palette.brand)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.system(size: 6, weight: .heavy))
                                .foregroundColor(.white)
                        )
                        .frame(width: 11, height: 11)
                        .offset(x: -3, y: -3)
                }
            }
            .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "关闭字幕" : "开启字幕")
    }
}

/// 导航栏「切换前后摄像头」按钮，仅在摄像头开启时才应显示。
struct SwitchCameraButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Palette.offBg)
                .overlay(Circle().stroke(Palette.offLine, lineWidth: 1))
                .overlay(
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Palette.muted)
                )
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换前后摄像头")
    }
}

// MARK: - 控制按钮

/// 圆形控制按钮的样式。
enum ControlStyle { case normal, off, danger }

/// 通话页底部圆形控制按钮（64pt 圆 + 下方文字标签）。
struct ControlButton: View {
    let label: String
    let systemImage: String
    let style: ControlStyle
    var dangerIconTint: Color = .white
    let action: () -> Void

    var body: some View {
        let colors = palette
        Button(action: action) {
            VStack(spacing: 8) {
                Circle()
                    .fill(colors.bg)
                    .overlay(Circle().stroke(colors.border, lineWidth: 1))
                    .overlay(
                        Image(systemName: systemImage)
                            .font(.system(size: 24, weight: .medium))
                            .foregroundColor(colors.icon)
                    )
                    .frame(width: 64, height: 64)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundColor(colors.label)
            }
            .frame(width: 80)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var palette: (bg: Color, border: Color, icon: Color, label: Color) {
        switch style {
        case .normal:
            return (Palette.brandSoft, Palette.brandSoft, Color(argb: 0xFF0B1621), Palette.brand)
        case .off:
            return (Palette.offBg, Palette.offLine, Color(argb: 0xFF7A8397), Palette.muted)
        case .danger:
            return (Palette.danger, Palette.danger, dangerIconTint, Palette.muted)
        }
    }
}

/// 麦克风按钮（三个通话页共用）。
struct MicButton: View {
    let micOn: Bool
    let action: () -> Void

    var body: some View {
        ControlButton(label: micOn ? "麦克风开" : "已静音",
                      systemImage: micOn ? "mic.fill" : "mic.slash.fill",
                      style: micOn ? .normal : .off,
                      action: action)
    }
}

/// 结束对话按钮（三个通话页共用）。
struct EndCallButton: View {
    var iconTint: Color = .white
    let action: () -> Void

    var body: some View {
        ControlButton(label: "结束对话", systemImage: "phone.down.fill", style: .danger,
                      dangerIconTint: iconTint, action: action)
    }
}

// MARK: - AI 状态指示

/// AI 客服的 AI 状态指示：非按钮，不可点击。
/// 实心蓝色对话气泡 + 三根白色波形条，下方为文字标签。
/// `active` 为 true 时波形条上下起伏（AI 思考 / 回复中），false 时静止。
struct AiStatusIndicator: View {
    let label: String
    let active: Bool

    private static let color = Color(argb: 0xFF286CAA)
    /// 波形条静止时的纵向缩放系数，与动画下限一致，切换时不会跳变。
    private static let restScale: CGFloat = 0.55

    var body: some View {
        VStack(spacing: 8) {
            TimelineView(.animation(paused: !active)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    // 设计稿基于 28 x 28 的 viewBox，按实际尺寸等比映射
                    let u = size.width / 28
                    let bubble = Path(roundedRect: CGRect(x: 4 * u, y: 7 * u, width: 21 * u, height: 17 * u),
                                      cornerRadius: 6 * u)
                    ctx.fill(bubble, with: .color(Self.color))
                    var tail = Path()
                    tail.move(to: CGPoint(x: 8.5 * u, y: 21.5 * u))
                    tail.addLine(to: CGPoint(x: 8.5 * u, y: 26.7 * u))
                    tail.addLine(to: CGPoint(x: 13.7 * u, y: 23.1 * u))
                    tail.closeSubpath()
                    ctx.fill(tail, with: .color(Self.color))

                    func bar(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ scaleY: CGFloat) {
                        let cy = (y + h / 2) * u
                        let height = h * u * scaleY
                        let rect = CGRect(x: x * u, y: cy - height / 2, width: 1.8 * u, height: height)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 0.9 * u), with: .color(.white))
                    }
                    bar(9.8, 13.4, 4.2, scale(t, delay: 0))
                    bar(13.8, 11.4, 8.2, scale(t, delay: 0.16))
                    bar(17.8, 13.4, 4.2, scale(t, delay: 0.32))
                }
                .frame(width: 28, height: 28)
            }
            .frame(width: 40, height: 30)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Self.color)
        }
        .frame(width: 80)
    }

    /// 0.55..1 之间往复，周期 1.2s，三根条依次错开 160ms。
    private func scale(_ t: TimeInterval, delay: TimeInterval) -> CGFloat {
        guard active else { return Self.restScale }
        let phase = (t - delay) / 1.2 * 2 * Double.pi
        let wave = CGFloat((1 - cos(phase)) / 2)
        return Self.restScale + (1 - Self.restScale) * wave
    }
}

// MARK: - 脉冲光圈

/// 循环脉冲 0..1，用于呼吸光圈。
struct PulseHalo: View {
    var size: CGFloat = 17
    var color: Color = Palette.brand
    var duration: TimeInterval = 1.4

    var body: some View {
        TimelineView(.animation) { context in
            let p = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: duration) / duration
            Circle()
                .fill(color.opacity(0.45 * (1 - p)))
                .frame(width: size, height: size)
                .scaleEffect(1 + 1.1 * p)
        }
    }
}

// MARK: - Toast

/// 底部居中的轻提示，`autoDismiss` 秒后自动触发 `onDismiss`。
struct ToastView: View {
    let message: String
    var autoDismiss: TimeInterval = 1.8
    let onDismiss: () -> Void

    var body: some View {
        VStack {
            Spacer()
            if !message.isEmpty {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(argb: 0xEB0F172A)))
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .task(id: message) {
                        try? await Task.sleep(nanoseconds: UInt64(autoDismiss * 1_000_000_000))
                        onDismiss()
                    }
            }
        }
        .padding(.bottom, 120)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.25), value: message)
    }
}
