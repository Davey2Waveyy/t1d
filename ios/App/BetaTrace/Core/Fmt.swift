import Foundation

// Contract §3.1b. Pure, LogicCheck-tested; used by EntryRow and every screen.
enum Fmt {
    /// "just now" (<1 min) / "N min ago" / "N h ago" / "N d ago"
    static func age(_ at: Date, now: Date) -> String {
        let m = Int(max(0, now.timeIntervalSince(at)) / 60)
        if m < 1 { return "just now" }
        if m < 60 { return "\(m) min ago" }
        if m < 24 * 60 { return "\(m / 60) h ago" }
        return "\(m / (24 * 60)) d ago"
    }

    /// "8:42 AM" in the device locale.
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    /// "31 g" (0 dp), "12.5 g" when fractional.
    static func grams(_ g: Double) -> String { "\(oneDecimal(g)) g" }

    /// "4.5 u" (≤1 dp)
    static func units(_ u: Double) -> String { "\(oneDecimal(u)) u" }

    /// 31 → "31", 12.46 → "12.5", 12.04 → "12"
    static func oneDecimal(_ x: Double) -> String {
        let r = (x * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(format: "%.1f", r)
    }
}
