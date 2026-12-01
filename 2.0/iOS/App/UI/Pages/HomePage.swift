// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 首页

import SwiftUI

/// 首页：品牌标题 + 三张功能卡片（AI 客服 / AI 陪伴 / AI 助手）。
/// 点击事件通过回调交给上层导航处理。
struct HomePage: View {
    @ObservedObject var viewModel: HomeViewModel
    let onAgent: () -> Void
    let onCompanion: () -> Void
    let onVoice: () -> Void

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    BrandRow()
                    Welcome()
                    AgentCard(onClick: onAgent)
                    CompanionCard(onClick: onCompanion)
                    VoiceCard(onClick: onVoice)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }

            ToastView(message: viewModel.toast, onDismiss: viewModel.dismissToast)
        }
    }
}

// MARK: - Header

private struct BrandRow: View {
    var body: some View {
        HStack {
            Text("TRTC AI Conversation")
                .font(.system(size: 23, weight: .bold))
                .foregroundColor(Palette.ink)
            Spacer()
        }
        .frame(height: 44)
    }
}

private struct Welcome: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("不止对话，更有陪伴。")
                .font(.system(size: 25, weight: .semibold))
                .foregroundColor(Palette.ink)
            Text("让智能有回应，让陪伴有温度")
                .font(.system(size: 13))
                .foregroundColor(Palette.muted)
        }
        .padding(.top, 4)
    }
}

// MARK: - Cards

private let cardRadius: CGFloat = 28

/// 卡片内的标题 / 描述 / 标签三行文案。
private struct CardTexts: View {
    let title: String
    let desc: String?
    let tag: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Palette.ink)
                .frame(height: 32, alignment: .leading)
            if let desc = desc {
                Text(desc)
                    .font(.system(size: 12))
                    .foregroundColor(Palette.muted)
                    .padding(.top, 7)
                    .padding(.bottom, 10)
            } else {
                Spacer().frame(height: 1)
            }
            Text(tag)
                .font(.system(size: 11))
                .foregroundColor(Palette.brand)
        }
        .padding(.leading, 20)
        .padding(.top, 19)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// 卡片底部的胶囊按钮。
private struct CardCta<Content: View>: View {
    let onClick: () -> Void
    var ghost = false
    var spaceBetween = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack {
            Spacer()
            Button(action: onClick) {
                HStack(spacing: 8) {
                    if spaceBetween {
                        content()
                    } else {
                        Spacer(minLength: 0)
                        content()
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, ghost ? 16 : 0)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(Capsule().fill(ghost ? Palette.brandSoft.opacity(0.92) : Palette.brandSoft))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }
}

private struct CtaText: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(Color(argb: 0xFF09131A))
    }
}

private struct CtaIcon: View {
    let systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(Color(argb: 0xFF09131A))
    }
}

private struct AgentCard: View {
    let onClick: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            CardTexts(title: "AI 客服", desc: "有问题随时问，贴心解答", tag: "随时解答 · 高效服务")
            Image("agent_avatar")
                .resizable()
                .scaledToFill()
                .frame(width: 78, height: 78)
                .clipShape(Circle())
                .padding(.trailing, 20)
                .padding(.top, 28)
                .accessibilityLabel("AI 客服")
            CardCta(onClick: onClick) { CtaText(text: "立即咨询") }
        }
        .frame(height: 190)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardRadius, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }
}

private struct CompanionCard: View {
    let onClick: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(argb: 0xFFE7F4FF)
            GeometryReader { proxy in
                Image("companion_card")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
            .accessibilityLabel("AI 陪伴")
            // 右侧渐隐遮罩，保证右侧文字可读
            LinearGradient(
                stops: [
                    .init(color: Color(argb: 0x1FE7F4FF), location: 0),
                    .init(color: Color(argb: 0x00E7F4FF), location: 0.48),
                    .init(color: Color(argb: 0xF0E7F4FF), location: 1),
                ],
                startPoint: .leading, endPoint: .trailing)

            CardTexts(title: "AI 陪伴 - HY Realtime", desc: nil, tag: "真实神态 · 自然互动")

            VStack(alignment: .leading, spacing: 2) {
                Text("你的 AI 伙伴")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Palette.ink)
                Text("AI 生成形象，非真人")
                    .font(.system(size: 11))
                    .foregroundColor(Palette.muted)
            }
            .padding(.leading, 20)
            .padding(.top, 98)

            CardCta(onClick: onClick, ghost: true, spaceBetween: true) {
                CtaText(text: "与 Ta 面对面")
                Spacer()
                CtaIcon(systemName: "arrow.right")
            }
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
    }
}

private struct VoiceCard: View {
    let onClick: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            CardTexts(title: "AI 助手", desc: "开口即聊，灵感实时回应", tag: "语音 · 自然交流")
            VoiceWave()
                .frame(width: 106, height: 79)
                .padding(.trailing, 16)
                .padding(.top, 27)
            CardCta(onClick: onClick) {
                CtaText(text: "开始对话")
                CtaIcon(systemName: "mic.fill")
            }
        }
        .frame(height: 190)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cardRadius, style: .continuous).stroke(Palette.line, lineWidth: 1))
    }
}

/// AI 助手卡片右上角的声波装饰：淡蓝径向光晕 + 一组渐变圆头声波条。
/// 条高由中间向两端收窄，并随相位缓慢起伏，呼应「开口即聊」。
private struct VoiceWave: View {
    private static let period: TimeInterval = 2.2

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = t.truncatingRemainder(dividingBy: Self.period) / Self.period * 2 * .pi
            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let cy = h * 0.52
                let center = CGPoint(x: w * 0.5, y: cy)

                // 光晕：让装饰与白色卡片之间有一层柔和过渡
                let glowRadius = w * 0.46
                let glowRect = CGRect(x: center.x - glowRadius, y: center.y - glowRadius,
                                      width: glowRadius * 2, height: glowRadius * 2)
                ctx.fill(Path(ellipseIn: glowRect), with: .radialGradient(
                    Gradient(colors: [Palette.brandSoft.opacity(0.42), Palette.brandSoft.opacity(0)]),
                    center: center, startRadius: 0, endRadius: glowRadius))

                let count = 11
                let step = w * 0.072
                let startX = (w - step * CGFloat(count - 1)) / 2
                let endX = startX + step * CGFloat(count - 1)
                let barWidth = w * 0.032
                let maxHalf = h * 0.34
                let accent = Color(argb: 0xFF6F63C9)

                // 两端淡、中心浓的对称渐变：主色沿用主题蓝，中心落一笔柔紫作为焦点
                let gradient = Gradient(colors: [
                    Palette.brand.opacity(0.30), Palette.brand.opacity(0.90), accent,
                    Palette.brand.opacity(0.90), Palette.brand.opacity(0.30),
                ])

                for i in 0..<count {
                    let ti = CGFloat(i) / CGFloat(count - 1)
                    let envelope = pow(sin(.pi * ti), 0.85)
                    let ripple = CGFloat(0.62 + 0.38 * sin(phase + Double(i) * 0.62))
                    let half = max(maxHalf * envelope * ripple, 3)
                    let x = startX + step * CGFloat(i)
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: cy - half))
                    line.addLine(to: CGPoint(x: x, y: cy + half))
                    var layer = ctx
                    layer.opacity = Double(0.35 + 0.65 * envelope)
                    layer.stroke(line,
                                 with: .linearGradient(gradient,
                                                       startPoint: CGPoint(x: startX, y: cy),
                                                       endPoint: CGPoint(x: endX, y: cy)),
                                 style: StrokeStyle(lineWidth: barWidth, lineCap: .round))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
