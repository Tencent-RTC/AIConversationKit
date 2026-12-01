// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - App 入口与页面路由

import SwiftUI

@main
struct AIConversationApp: App {
    var body: some Scene {
        WindowGroup {
            AppNavigation()
                .preferredColorScheme(.light)
        }
    }
}

/// 页面路由。首页三张卡片分别进入 AI 客服 / AI 陪伴 / AI 助手通话页；
/// 通话页没有返回按钮，「结束对话」后回到首页。
enum Route {
    case home
    case agent      // AI 客服
    case companion  // AI 陪伴
    case voice      // AI 助手
}

struct AppNavigation: View {
    @State private var screen: Route = .home
    /// 启动页只在冷启动时展示。
    @State private var showSplash = true
    @StateObject private var homeViewModel = HomeViewModel()

    var body: some View {
        ZStack {
            if showSplash {
                SplashPage { withAnimation(.easeInOut) { showSplash = false } }
                    .transition(.opacity)
            } else {
                // 每个通话页在出现时创建自己的 ViewModel、消失时退房，切换用淡入淡出
                Group {
                    switch screen {
                    case .agent:
                        CustomerServicePage(onEnd: backToHome)
                    case .companion:
                        CompanionPage(onEnd: backToHome)
                    case .voice:
                        VoiceAssistantPage(onEnd: backToHome)
                    case .home:
                        HomePage(viewModel: homeViewModel,
                                 onAgent: { navigate(.agent) },
                                 onCompanion: { navigate(.companion) },
                                 onVoice: { navigate(.voice) })
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: screen)
    }

    private func navigate(_ route: Route) {
        screen = route
    }

    private func backToHome() {
        screen = .home
        homeViewModel.onCallEnded()
    }
}
