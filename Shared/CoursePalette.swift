import SwiftUI

/// 课名 → 固定颜色。主 App 的课表网格与 Widget 共用，保证同一个课在两边颜色一致。
enum CoursePalette {
    private static func hue(for name: String) -> Double {
        var hash: UInt64 = 5381
        for byte in name.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        return Double(hash % 360) / 360.0
    }

    static func color(for name: String) -> Color {
        Color(hue: hue(for: name), saturation: 0.55, brightness: 0.85)
    }

    // 保持课表色相，浅底加深、深底提亮，让小字号的时间也能读清。
    static func textColor(for name: String, scheme: ColorScheme) -> Color {
        Color(hue: hue(for: name), saturation: scheme == .dark ? 0.29 : 0.73,
              brightness: scheme == .dark ? 1 : 0.39)
    }
}
