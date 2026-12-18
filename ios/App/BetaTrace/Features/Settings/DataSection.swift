import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Settings › Data (§4.8): export to the share sheet, import a backup or the legacy Safari dump (insert-only).
struct DataSection: View {
    @Environment(AppStore.self) private var store
    @AppStorage("lastExportAt") private var lastExportAt: Double = 0
    @State private var exporting = false
    @State private var exportFile: ExportFile?
    @State private var importing = false
    @State private var error: String?

    init() {}

    private struct ExportFile: Identifiable { let url: URL; var id: URL { url } }

    var body: some View {
        Section {
            Button {
                export()
            } label: {
                HStack {
                    Label(exporting ? "Preparing export…" : "Export logs", systemImage: "square.and.arrow.up")
                    if exporting { Spacer(); ProgressView() }
                }
            }
            .disabled(exporting)

            Button("Import from file", systemImage: "square.and.arrow.down") { importing = true }

            if lastExportAt > 0 {
                LabeledContent("Last export", value: Date(timeIntervalSince1970: lastExportAt).formatted(date: .abbreviated, time: .shortened))
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.textSecondary)
            }
        } header: {
            Text("Data")
        } footer: {
            Text("Your logs stay on this iPhone. Export keeps a copy you can import later. Includes photos, not your Dexcom login. Import only adds entries; it never changes or removes existing ones.")
        }
        .listRowBackground(Color.surfaceRaised)
        .sheet(item: $exportFile) { file in
            ActivityView(url: file.url) { completed in
                if completed { lastExportAt = Date.now.timeIntervalSince1970 }
            }
            .presentationDetents([.medium, .large])
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): importFile(url)
            case .failure(let e): error = "Couldn't open that file. \(e.localizedDescription)"
            }
        }
    }

    private func export() {
        exporting = true
        error = nil
        Task {
            await Task.yield()   // let "Preparing export…" render before the synchronous build
            // ponytail: exportBackup runs on the main actor; move it off-main if photo-heavy exports stall the UI.
            do { exportFile = ExportFile(url: try store.exportBackup()) } catch { self.error = message(error) }
            exporting = false
        }
    }

    private func importFile(_ url: URL) {
        error = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let r = try store.importBackup(url)
            let n = { (c: Int, w: String) in "\(c) \(w)\(c == 1 ? "" : "s")" }
            store.toast = Toast(message: "Imported \(n(r.meals, "meal")), \(n(r.doses, "dose")), \(n(r.readings, "reading"))")
            if !r.warnings.isEmpty { error = "\(r.warnings.count) entries needed fixing or couldn't be read; the rest were imported." }
        } catch {
            self.error = message(error)
        }
    }

    private func message(_ e: Error) -> String {
        (e as? ValidationError)?.message ?? "Something went wrong. \(e.localizedDescription)"
    }
}

/// UIActivityViewController: the system share sheet, with a completion callback (ShareLink has none).
private struct ActivityView: UIViewControllerRepresentable {
    let url: URL
    let onComplete: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completed, _, _ in onComplete(completed) }
        return vc
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
