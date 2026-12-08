import SwiftUI

/// More tab (§4.7). Rows push MorePage values; RootView maps them to screens.
struct MoreView: View {
    @Environment(AppStore.self) private var store
    @Environment(CoachEngine.self) private var coach

    init() {}

    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "–"
        let b = info?["CFBundleVersion"] as? String
        return b.map { "\(v) (\($0))" } ?? v
    }

    var body: some View {
        List {
            Section {
                if coach.status != .osTooOld {
                    NavigationLink(value: MorePage.coach) {
                        MoreRow(store.aiProfile.name, subtitle: "Your on-device coach", symbol: "sparkles", tint: .ink)
                    }
                }
                NavigationLink(value: MorePage.insulin) {
                    MoreRow("Insulin", subtitle: "History", symbol: "syringe", tint: .insulin)
                }
                NavigationLink(value: MorePage.widgets) {
                    MoreRow("Widgets", subtitle: "Home Screen and Lock Screen", symbol: "square.grid.2x2", tint: .ink)
                }
                NavigationLink(value: MorePage.settings) {
                    MoreRow("Settings", subtitle: "Dexcom, targets, coach, data", symbol: "gearshape", tint: .textSecondary)
                }
            }
            .listRowBackground(Color.surfaceRaised)

            Section("About") {
                LabeledContent("Version", value: version).monospacedDigit()
                Link(destination: URL(string: "https://www.linkedin.com/in/david-cilliers/")!) {
                    HStack {
                        MoreRow("Created by David Cilliers", subtitle: "View LinkedIn profile", symbol: "person", tint: .ink)
                        Spacer()
                        Image(systemName: "arrow.up.right").imageScale(.small).foregroundStyle(Color.textMuted).accessibilityHidden(true)
                    }
                }
                .accessibilityHint("Opens in Safari")
            }
            .listRowBackground(Color.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceBase)
        .navigationTitle("More")
    }
}

/// Icon tile + title + subtitle, one accessibility element.
private struct MoreRow: View {
    let title: String, subtitle: String, symbol: String, tint: Color
    init(_ title: String, subtitle: String, symbol: String, tint: Color) {
        self.title = title; self.subtitle = subtitle; self.symbol = symbol; self.tint = tint
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.body).foregroundStyle(tint)
                .frame(width: 36, height: 36).background(tint.opacity(0.14), in: .rect(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(Color.textPrimary)
                Text(subtitle).font(.footnote).foregroundStyle(Color.textSecondary)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    NavigationStack { MoreView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
        .environment(CoachEngine())
}
#endif
