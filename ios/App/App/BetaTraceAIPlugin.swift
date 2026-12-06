import Foundation
import Capacitor

/// JS: registerPlugin('BetaTraceAI'). On-device Apple Foundation Models + Vision; see AICore.
/// Errors: call.reject(message, code) with the contract's codes (unavailable, contextFull, guardrail,
/// refused, busy, cancelled, badInput, failed).
@objc(BetaTraceAIPlugin)
public class BetaTraceAIPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "BetaTraceAIPlugin"
    public let jsName = "BetaTraceAI"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "chat", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "insights", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "foodLabels", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "estimateMeal", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "cancel", returnType: CAPPluginReturnPromise),
    ]

    private let lock = NSLock()
    private var tasks: [String: Task<Void, Never>] = [:]

    @objc func status(_ call: CAPPluginCall) {
        call.resolve(["status": AICore.status()])
    }

    @objc func chat(_ call: CAPPluginCall) {
        guard case let (id, instructions, prompt)? = textArgs(call) else { return }
        guard #available(iOS 26.0, *) else { return call.reject("osTooOld", "unavailable") }
        guard modelReady(call) else { return }
        run(id, call) { [weak self] in
            let text = try await AICore.chat(instructions: instructions, prompt: prompt) { snapshot in
                self?.notifyListeners("aiChunk", data: ["id": id, "text": snapshot])
            }
            return ["id": id, "text": text]
        }
    }

    @objc func insights(_ call: CAPPluginCall) {
        guard case let (id, instructions, prompt)? = textArgs(call) else { return }
        guard #available(iOS 26.0, *) else { return call.reject("osTooOld", "unavailable") }
        guard modelReady(call) else { return }
        run(id, call) {
            let r = try await AICore.insights(instructions: instructions, prompt: prompt)
            return ["headline": r.headline, "points": r.points.map { ["text": $0.text, "kind": $0.kind] }]
        }
    }

    @objc func foodLabels(_ call: CAPPluginCall) {
        guard let id = nonEmpty(call, "id") else { return }
        guard let b64 = nonEmpty(call, "imageBase64") else { return }
        guard let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else {
            return call.reject("imageBase64 is not valid base64", "badInput")
        }
        // ponytail: no VNClassifyImageRequest fallback for iOS 17; the photo estimate needs iOS 26 anyway.
        guard #available(iOS 18.0, *) else { return call.reject("osTooOld", "unavailable") }
        run(id, call) {
            let labels = try await AICore.foodLabels(data)
            return ["labels": labels.map { ["id": $0.0, "confidence": Double($0.1)] }]
        }
    }

    @objc func estimateMeal(_ call: CAPPluginCall) {
        guard case let (id, instructions, prompt)? = textArgs(call) else { return }
        guard #available(iOS 26.0, *) else { return call.reject("osTooOld", "unavailable") }
        guard modelReady(call) else { return }
        run(id, call) {
            let e = try await AICore.estimate(instructions: instructions, prompt: prompt)
            return ["foodName": e.foodName, "carbs": e.carbs, "protein": e.protein, "fat": e.fat,
                    "confidence": e.confidence, "note": e.note]
        }
    }

    @objc func cancel(_ call: CAPPluginCall) {
        guard let id = nonEmpty(call, "id") else { return }
        lock.withLock { tasks[id] }?.cancel()
        call.resolve()
    }

    // MARK: - helpers

    private func nonEmpty(_ call: CAPPluginCall, _ key: String) -> String? {
        guard let v = call.getString(key), !v.isEmpty else {
            call.reject("\(key) must be a non-empty string", "badInput")
            return nil
        }
        return v
    }

    private func textArgs(_ call: CAPPluginCall) -> (String, String, String)? {
        guard let id = nonEmpty(call, "id"), let ins = nonEmpty(call, "instructions"),
              let prompt = nonEmpty(call, "prompt") else { return nil }
        return (id, ins, prompt)
    }

    private func modelReady(_ call: CAPPluginCall) -> Bool {
        let s = AICore.status()
        if s != "available" { call.reject(s, "unavailable") }
        return s == "available"
    }

    /// One model/vision task at a time (JS also serialises). The Task is created while the lock is held and
    /// removes itself under the same lock, so it is always inserted before it can be removed (no stale entries).
    private func run(_ id: String, _ call: CAPPluginCall, _ work: @escaping () async throws -> [String: Any]) {
        lock.lock()
        defer { lock.unlock() }
        guard tasks.isEmpty else { return call.reject("busy", "busy") }
        tasks[id] = Task { [weak self] in
            let result: Result<[String: Any], Error>
            do { result = .success(try await work()) } catch { result = .failure(error) }
            self?.lock.withLock { _ = self?.tasks.removeValue(forKey: id) }
            switch result {
            case .success(let dict): call.resolve(dict)
            case .failure(let error):
                let (code, message) = AICore.describe(error)
                call.reject(message, code)
            }
        }
    }
}
