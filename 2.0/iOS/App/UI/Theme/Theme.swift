// Copyright (c) 2026 Tencent. All rights reserved.
// AI Conversation Demo - 全局配色（取自设计稿「AI 对话Demo-亮色版本」）

import SwiftUI

extension Color {
    /// 0xAARRGGBB 形式构造颜色，与 Android Compose 的 Color(0xFF...) 写法一致。
    init(argb: UInt32) {
        let a = Double((argb >> 24) & 0xFF) / 255
        let r = Double((argb >> 16) & 0xFF) / 255
        let g = Double((argb >> 8) & 0xFF) / 255
        let b = Double(argb & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

enum Palette {
    static let background = Color(argb: 0xFFF5F7FB)
    static let card = Color(argb: 0xFFFFFFFF)
    static let line = Color(argb: 0xFFDFE5EF)

    static let ink = Color(argb: 0xFF182230)
    static let muted = Color(argb: 0xFF667085)

    static let brand = Color(argb: 0xFF236CA8)
    static let brandInk = Color(argb: 0xFF123F63)
    static let brandSoft = Color(argb: 0xFFB1E2FF)
    static let brandSoftLine = Color(argb: 0xFF8BCBF3)

    static let danger = Color(argb: 0xFFF17683)
    static let offBg = Color(argb: 0xFFE9EEF5)
    static let offLine = Color(argb: 0xFFCBD5E1)

    static let bubble = Color(argb: 0xFFE2F1FF)
    static let bubbleLine = Color(argb: 0xFFC4DEF5)
    static let bubbleInk = Color(argb: 0xFF24445F)
}
