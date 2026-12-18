import SwiftUI

/// Edit Home: reorder or remove the cards on Home, add hidden ones back. Edits apply live to the stored list.
struct HomeEditor: View {
    @Binding var raw: String
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store

    var body: some View {
        let shown = HomeCard.decode(raw)
        let hidden = HomeCard.allCases.filter { !shown.contains($0) }
        NavigationStack {
            List {
                Section {
                    ForEach(shown) { row($0) }
                        .onMove { from, to in var c = shown; c.move(fromOffsets: from, toOffset: to); raw = HomeCard.encode(c) }
                        .onDelete { at in var c = shown; c.remove(atOffsets: at); raw = HomeCard.encode(c) }
                } header: {
                    Text("On Home")
                } footer: {
                    Text("Dexcom problems always show at the top.")
                }
                if !hidden.isEmpty {
                    Section("Add cards") {
                        ForEach(hidden) { c in
                            Button { raw = HomeCard.encode(shown + [c]) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "plus.circle.fill").font(.title3)
                                        .symbolRenderingMode(.palette).foregroundStyle(.white, .green)
                                        .accessibilityHidden(true)
                                    row(c)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                            }
                            .buttonStyle(.borderless)   // plain row buttons don't fire while the List is in edit mode
                            .accessibilityLabel("Add \(title(c))")
                        }
                    }
                }
            }
            .listRowBackground(Color.surfaceRaised)
            .scrollContentBackground(.hidden)
            .background(Color.surfaceBase)
            .environment(\.editMode, .constant(.active))
            .animation(.default, value: raw)
            .navigationTitle("Edit Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { raw = HomeCard.defaultsRaw }
                        .disabled(raw == HomeCard.defaultsRaw)
                        .accessibilityHint("Restores the default Home cards")
                }
            }
        }
    }

    private func row(_ c: HomeCard) -> some View {
        Label(title(c), systemImage: symbol(c)).foregroundStyle(Color.textPrimary)
    }

    private func title(_ c: HomeCard) -> String {
        switch c {
        case .glucose: "Glucose chart"
        case .insights: "\(store.aiProfile.name)'s take"
        case .logAgain: "Log again"
        case .today: "Today"
        case .timeInRange: "Time in range (24 h)"
        case .lastMeal: "Last meal"
        case .recentInsulin: "Recent insulin"
        case .recent: "Recent activity"
        }
    }

    private func symbol(_ c: HomeCard) -> String {
        switch c {
        case .glucose: "chart.xyaxis.line"
        case .insights: "text.bubble"
        case .logAgain: "arrow.counterclockwise"
        case .today: "calendar"
        case .timeInRange: "target"
        case .lastMeal: "fork.knife"
        case .recentInsulin: "syringe"
        case .recent: "clock"
        }
    }
}

#if DEBUG
#Preview {
    @Previewable @State var raw = HomeCard.defaultsRaw
    HomeEditor(raw: $raw).environment(AppStore.preview())
}
#endif
