import SwiftUI
import WebKit

enum MigrationResult { case notNeeded, done(ImportReport), failed(String) }

/// §3.6.2: one-time move of the Capacitor app's WebView data (origin capacitor://localhost, default data store) into FileStore.
/// Data-loss rules: raw dump written to legacy/ before parsing; insert-only import; counts and a re-read verified before the
/// flag is set; WebKit data is never deleted. Re-running after a failure is safe.
@MainActor final class CapacitorMigration: NSObject, WKURLSchemeHandler {
    static let flagKey = "migratedFromCapacitor.v1"

    /// Hosted by RootView's migration screen as a 1×1 view inside the window (never-windowed web views can be throttled).
    lazy var webView: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.setURLSchemeHandler(self, forURLScheme: "capacitor")
        config.userContentController.add(proxy, name: "migrate")
        return WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
    }()

    private lazy var proxy = WeakMessageProxy(target: self)
    private var ls: [String: String]?
    private var photosReceived = 0
    private var donePhotos: Int?
    private var problem: String?
    private var secret: String?               // decrypted Dexcom password: memory only, never logged or written
    private var lastActivity = Date()

    /// Not needed when the flag is set or the app container has no WebKit website data (fresh install).
    static func isNeeded(_ store: AppStore) -> Bool {
        if store.isInMemory || UserDefaults.standard.bool(forKey: flagKey) { return false }
        let root = URL.libraryDirectory.appending(path: "WebKit", directoryHint: .isDirectory)
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return false }
        for case let u as URL in files where u.path.contains("LocalStorage") || u.path.contains("IndexedDB") {
            if (try? u.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { return true }
        }
        return false
    }

    func run(into store: AppStore) async -> MigrationResult {
        guard Self.isNeeded(store) else { return .notNeeded }

        reset()
        webView.load(URLRequest(url: URL(string: "capacitor://localhost/migrate.html")!))
        await waitForDone()
        if problem == nil, donePhotos == nil || (ls ?? [:]).isEmpty {
            // Nothing arrived, or localStorage came back empty while website data exists: one fallback load.
            reset()
            webView.loadHTMLString(Self.html, baseURL: URL(string: "capacitor://localhost/"))
            await waitForDone()
        }
        defer { secret = nil; webView.stopLoading() }

        if let problem { return .failed(problem) }
        guard let ls, !ls.isEmpty, let donePhotos else { return .failed("The old app's data didn't come back.") }
        guard photosReceived == donePhotos else { return .failed("Only \(photosReceived) of \(donePhotos) photos came back.") }

        let data = LegacyImport.parse(ls, widgetUnit: WidgetConfigStore.load()?.unit)
        if !data.unparsed.isEmpty {
            let json = "[" + data.unparsed.joined(separator: ",\n") + "]"
            try? Data(json.utf8).write(to: legacyDir.appending(path: "unparsed.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }

        // Expected counts = parsed ids that don't exist yet (insert-only).
        func expected(_ ids: [String], _ have: [String]) -> Int { Set(ids).subtracting(have).count }
        let want = (meals: expected(data.meals.map(\.id), store.meals.map(\.id)),
                    doses: expected(data.doses.map(\.id), store.doses.map(\.id)),
                    readings: expected((data.manualReadings + data.dexcomReadings).map(\.id), store.readings.map(\.id)),
                    favourites: expected(data.favourites.map(\.id), store.favourites.map(\.id)))
        var report: ImportReport
        do { report = try store.importLegacy(data) } catch { return .failed("Your old logs couldn't be imported.") }
        guard report.meals == want.meals, report.doses == want.doses, report.readings == want.readings, report.favourites == want.favourites else {
            return .failed("The imported counts didn't match.")
        }

        // Re-read what was written and check every parsed id is there.
        await store.load()
        let ok = Set(data.meals.map(\.id)).isSubset(of: store.meals.map(\.id))
            && Set(data.doses.map(\.id)).isSubset(of: store.doses.map(\.id))
            && Set((data.manualReadings + data.dexcomReadings).map(\.id)).isSubset(of: store.readings.map(\.id))
            && Set(data.favourites.map(\.id)).isSubset(of: store.favourites.map(\.id))
        guard ok, store.loadError == nil else { return .failed("The imported logs couldn't be read back.") }
        UserDefaults.standard.set(true, forKey: Self.flagKey)

        if store.dexcom == nil, let d = data.dexcom { await store.restoreLegacyDexcom(d, password: secret) }
        report.photos = photosReceived
        return .done(report)
    }

    // MARK: Messages

    fileprivate func receive(_ body: Any) {
        lastActivity = .now
        guard let m = body as? [String: Any], let type = m["type"] as? String else { return }
        switch type {
        case "localStorage":
            let dict = (m["data"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
            ls = dict
            guard !dict.isEmpty else { return }   // an empty read must not replace a good raw copy from an earlier run
            do { try writeRaw(dict) } catch { problem = "Couldn't keep a copy of your old logs. Check free storage." }
        case "photo":
            guard let id = m["id"] as? String, let jpeg = (m["b64"] as? String).flatMap({ Data(base64Encoded: $0) }) else {
                problem = "A photo couldn't be read."; return
            }
            photosReceived += 1
            guard !id.isEmpty, !id.contains("/") else { return }   // remote path: no local file to keep
            do {
                try PhotoStore.save(jpeg: jpeg, id: id)
                let copy = legacyDir.appending(path: "photos/\(id).jpg")
                if !FileManager.default.fileExists(atPath: copy.path) {
                    try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try jpeg.write(to: copy, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                }
            } catch { problem = "Couldn't save your meal photos. Check free storage." }
        case "secret":
            secret = m["password"] as? String
        case "error":
            problem = "The old app's data couldn't be read (\(m["message"] as? String ?? "unknown error"))."
        case "done":
            donePhotos = (m["photos"] as? NSNumber)?.intValue ?? 0
        default: break
        }
    }

    private var legacyDir: URL { AppStore.defaultDirectory.appending(path: "legacy", directoryHint: .isDirectory) }

    /// Raw copy first, so a parser bug can be fixed and re-run later. A plaintext `password` field is stripped.
    private func writeRaw(_ dict: [String: String]) throws {
        var d = dict
        if let raw = d["betatrace_dexcom_connection"], var c = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any], c["password"] != nil {
            c["password"] = nil
            d["betatrace_dexcom_connection"] = (try? JSONSerialization.data(withJSONObject: c)).flatMap { String(data: $0, encoding: .utf8) }
        }
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: d, options: [.sortedKeys])
            .write(to: legacyDir.appending(path: "localStorage.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func reset() {
        ls = nil; photosReceived = 0; donePhotos = nil; problem = nil; lastActivity = .now
    }

    /// Returns on done / error, after 20 s without a message, or after 5 min in total.
    /// ponytail: polls every 200 ms instead of a continuation; simple and can't leak a resume.
    private func waitForDone() async {
        let start = Date()
        while donePhotos == nil, problem == nil, Date().timeIntervalSince(lastActivity) < 20, Date().timeIntervalSince(start) < 300 {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    // MARK: WKURLSchemeHandler: any capacitor://localhost path answers with the migration page.

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let url = task.request.url ?? URL(string: "capacitor://localhost/")!
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/html; charset=utf-8"])!)
        task.didReceive(Data(Self.html.utf8))
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

    /// §3.6.2 step 3, verbatim intent. One message per photo keeps memory bounded.
    static let html = """
    <!doctype html><meta charset="utf-8"><title>migrate</title><script>
    const post = (m) => webkit.messageHandlers.migrate.postMessage(m);
    const req = (r) => new Promise((ok, no) => { r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
    const b64 = (buf) => { let s = ''; const u = new Uint8Array(buf); for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode(...u.subarray(i, i + 0x8000)); return btoa(s); };
    const openExisting = async (name) => {
      if (indexedDB.databases) return (await indexedDB.databases()).some((d) => d.name === name) ? req(indexedDB.open(name)) : null;
      return new Promise((ok) => { const r = indexedDB.open(name); r.onupgradeneeded = () => { r.transaction.abort(); ok(null); }; r.onsuccess = () => ok(r.result); r.onerror = () => ok(null); });
    };
    (async () => {
      try {
        const ls = {};
        for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k.startsWith('betatrace')) ls[k] = localStorage.getItem(k); }
        post({ type: 'localStorage', data: ls });
        let photos = 0;
        const pdb = await openExisting('betatrace-photos');
        if (pdb && pdb.objectStoreNames.contains('photos')) {
          const keys = await req(pdb.transaction('photos').objectStore('photos').getAllKeys());
          for (const id of keys) {
            const blob = await req(pdb.transaction('photos').objectStore('photos').get(id));
            if (blob) { post({ type: 'photo', id: String(id), b64: b64(await blob.arrayBuffer()) }); photos++; }
          }
        }
        const conn = JSON.parse(ls.betatrace_dexcom_connection || 'null');
        if (conn?.sealedPassword) {
          const vdb = await openExisting('betatrace-vault');
          const key = vdb && vdb.objectStoreNames.contains('keys') ? await req(vdb.transaction('keys').objectStore('keys').get('dexcom-login')) : null;
          const un = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
          if (key) {
            try {
              const pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: un(conn.sealedPassword.iv) }, key, un(conn.sealedPassword.data));
              post({ type: 'secret', password: new TextDecoder().decode(pt) });
            } catch {}
          }
        } else if (conn?.password) post({ type: 'secret', password: conn.password });
        post({ type: 'done', keys: Object.keys(ls).length, photos });
      } catch (e) { post({ type: 'error', message: String(e) }); }
    })();
    </script>
    """
}

/// The content controller retains its handler; this proxy keeps that from retaining the migration.
@MainActor private final class WeakMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: CapacitorMigration?
    init(target: CapacitorMigration) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) { target?.receive(message.body) }
}

/// The 1×1 in-window host for the migration web view.
struct MigrationWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
