import SwiftUI

/// Insulin history (§4.7): every dose grouped by day; tap edits, swipes and context menu as on Meals.
struct InsulinHistoryView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router

    init() {}

    var body: some View {
        List {
            if !store.isLoaded {
                SkeletonRows().listRowBackground(Color.surfaceRaised)
            } else {
                if store.loadError != nil { LoadErrorLine("Some insulin data could not load.").listRowBackground(Color.clear) }
                ForEach(MealFormat.byDay(store.doses) { $0.loggedAt }, id: \.day) { group in
                    Section {
                        ForEach(group.items) { d in
                            Button { router.edit(.dose(d.id)) } label: { EntryRow(.dose(d.id)) }
                                .buttonStyle(.plain)
                                .entryActions(.dose(d.id))
                        }
                    } header: {
                        Text(MealFormat.day(group.day)).accessibilityAddTraits(.isHeader)
                    }
                    .listRowBackground(Color.surfaceRaised)
                }
            }
        }
        .overlay {
            if store.isLoaded, store.doses.isEmpty {
                ContentUnavailableView {
                    Label("No insulin logged", systemImage: "syringe")
                } description: {
                    Text("Doses you log show up here, newest first.")
                } actions: {
                    Button("Log insulin") { router.sheet = .newInsulin() }.buttonStyle(.borderedProminent).foregroundStyle(Color.onInk)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceBase)
        .navigationTitle("Insulin")
    }
}

#if DEBUG
#Preview {
    NavigationStack { InsulinHistoryView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
}
#endif
