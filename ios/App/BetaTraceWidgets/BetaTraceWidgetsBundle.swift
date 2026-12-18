import WidgetKit
import SwiftUI

@main
struct BetaTraceWidgetsBundle: WidgetBundle {
    var body: some Widget {
        QuickLogWidget()
        GlucoseWidget()
    }
}

// Neutral graphite palette, same as the BetaTrace app. Glucose colours are only for glucose state.
enum Palette {
    static func adaptive(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let bg = adaptive(0x0F1011, 0xFFFFFF)
    static let tile = adaptive(0x17181A, 0xF1F1F2)
    static let text = adaptive(0xEDEDEF, 0x17181A)
    static let muted = Color(UIColor(hex: 0xA0A3A8))
    static let normal = Color(UIColor(hex: 0x3DBE8B))
    static let high = Color(UIColor(hex: 0xE5A93B))
    static let low = Color(UIColor(hex: 0xEC6B85))

    static func glucose(_ s: GlucoseState) -> Color {
        switch s { case .low: low; case .normal: normal; case .high: high }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension WidgetFamily {
    var isAccessory: Bool { self == .accessoryCircular || self == .accessoryRectangular || self == .accessoryInline }
}

extension View {
    /// Graphite on the Home Screen; Lock Screen accessories stay transparent so iOS can tint them.
    func betaTraceBackground(_ family: WidgetFamily) -> some View {
        containerBackground(for: .widget) { family.isAccessory ? Color.clear : Palette.bg }
    }
}
