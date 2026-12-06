import Foundation
import Capacitor
import WidgetKit

/// JS: registerPlugin('BetaTraceNative'). iOS only.
@objc(BetaTraceNativePlugin)
public class BetaTraceNativePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "BetaTraceNativePlugin"
    public let jsName = "BetaTraceNative"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "setWidgetConfig", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "reloadWidgets", returnType: CAPPluginReturnPromise),
    ]

    /// Omitted key = keep stored value; `dexcom: null` deletes the stored Dexcom login.
    @objc func setWidgetConfig(_ call: CAPPluginCall) {
        var config = WidgetConfigStore.load() ?? WidgetConfig()
        if call.options.keys.contains(where: { ($0 as? String) == "dexcom" }) {
            if let d = call.getObject("dexcom") {
                guard let name = d["accountName"] as? String, !name.isEmpty,
                      let pass = d["password"] as? String, !pass.isEmpty,
                      let region = d["region"] as? String, ["ous", "us", "jp"].contains(region) else {
                    return call.reject("dexcom needs accountName, password and region ('ous' | 'us' | 'jp')")
                }
                config.dexcom = DexcomLogin(accountName: name, password: pass, region: region)
                config.dexcomSavedAt = Date().timeIntervalSince1970
            } else {
                config.dexcom = nil
            }
        }
        if let unit = call.getString("unit") {
            guard unit == "mmol" || unit == "mgdl" else { return call.reject("unit must be 'mmol' or 'mgdl'") }
            config.unit = unit
        }
        // An inverted pair (mid-edit) is ignored on its own; the rest of the call still applies.
        let low = call.getDouble("low") ?? config.low, high = call.getDouble("high") ?? config.high
        if low < high { config.low = low; config.high = high }

        let status = WidgetConfigStore.save(config)
        guard status == errSecSuccess else { return call.reject("Keychain error \(status)") }
        WidgetCenter.shared.reloadAllTimelines()
        call.resolve()
    }

    @objc func reloadWidgets(_ call: CAPPluginCall) {
        WidgetCenter.shared.reloadAllTimelines()
        call.resolve()
    }
}
