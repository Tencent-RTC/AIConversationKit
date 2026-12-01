// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 启动页

import SwiftUI

/// 启动页：全屏铺满启动背景图，停留片刻后回调进入首页。
struct SplashPage: View {
    /// 启动页停留时长（秒）。
    private static let duration: TimeInterval = 1.8

    let onFinished: () -> Void

    var body: some View {
        GeometryReader { proxy in
            Image("splash_bg")
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
        }
        .ignoresSafeArea()
        .task {
            try? await Task.sleep(nanoseconds: UInt64(Self.duration * 1_000_000_000))
            onFinished()
        }
    }
}
