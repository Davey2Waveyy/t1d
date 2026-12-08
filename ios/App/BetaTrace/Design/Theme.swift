import SwiftUI
import UIKit

// Spec §1.1. Exact values from src/styles/tokens.css.
extension Color {
    // name                         dark (default)           light
    static let surfaceBase    = Color(dark: 0x0F1011,       light: 0xF7F7F5)
    static let surfaceRaised  = Color(dark: 0x17181A,       light: 0xFFFFFF)
    static let surfaceOverlay = Color(dark: 0x1F2023,       light: 0xF0F0EE)
    static let surfaceInput   = Color(dark: 0x0B0B0C,       light: 0xF3F3F1)
    static let ink            = Color(dark: 0xEDEDEF,       light: 0x16171A)   // app tint (--primary)
    static let onInk          = Color(dark: 0x111214,       light: 0xFAFAFA)   // text on ink buttons
    static let glucoseNormal  = Color(dark: 0x3DBE8B,       light: 0x17967A)
    static let glucoseHigh    = Color(dark: 0xE5A93B,       light: 0xA86E10)
    static let glucoseLow     = Color(dark: 0xEC6B85,       light: 0xBB4A63)
    // ponytail: carbs/insulin kept as names but neutral — colour is reserved for glucose state; charts tell them apart by marker shape.
    static let carbs          = Color(dark: 0xEDEDEF,       light: 0x16171A)
    static let insulin        = Color(dark: 0xA0A3A8,       light: 0x5F6268)
    static let textPrimary    = Color(dark: 0xEDEDEF,       light: 0x16171A)
    static let textSecondary  = Color(dark: 0xA0A3A8,       light: 0x5F6268)
    static let textMuted      = Color(dark: 0x6E7177,       light: 0x8C8F94)
    static let borderSubtle   = Color(dark: 0xFFFFFF, 0.06, light: 0x000000, 0.07)
    static let borderDefault  = Color(dark: 0xFFFFFF, 0.10, light: 0x000000, 0.12)
    static let borderStrong   = Color(dark: 0xFFFFFF, 0.18, light: 0x000000, 0.22)

    init(dark: UInt32, _ da: Double = 1, light: UInt32, _ la: Double = 1) {
        func c(_ h: UInt32, _ a: Double) -> UIColor {
            UIColor(red: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: a)
        }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .light ? c(light, la) : c(dark, da) })
    }
}

extension GlucoseState {
    var color: Color { self == .low ? .glucoseLow : self == .high ? .glucoseHigh : .glucoseNormal }
    var symbol: String { self == .low ? "arrow.down.circle.fill" : self == .high ? "arrow.up.circle.fill" : "checkmark.circle.fill" }
}

struct CardStyle: ViewModifier {   // .card()
    func body(content: Content) -> some View {
        content.padding(16).background(Color.surfaceRaised, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.borderSubtle))
    }
}
extension View { func card() -> some View { modifier(CardStyle()) } }
