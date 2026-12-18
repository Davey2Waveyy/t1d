import Foundation
import WidgetKit

/// App → widget config (shared Keychain item). Contract §3.5.
enum WidgetSync {
    /// Load-merge-save WidgetConfigStore, then reload widgets. low/high only when low < high (mg/dL). Callers debounce.
    static func push(_ s: Settings) {
        var c = WidgetConfigStore.load() ?? WidgetConfig()
        c.unit = s.unit == .mmol ? "mmol" : "mgdl"
        if s.low < s.high { c.low = s.low; c.high = s.high }
        WidgetConfigStore.save(c)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Stamps dexcomSavedAt = now when non-nil (clears the widget's lockout guard on an explicit sign-in).
    static func setDexcom(_ login: DexcomLogin?) {
        var c = WidgetConfigStore.load() ?? WidgetConfig()
        c.dexcom = login
        if login != nil { c.dexcomSavedAt = Date().timeIntervalSince1970 }
        WidgetConfigStore.save(c)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
