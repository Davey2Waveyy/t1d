import SwiftUI

/// The "+" menu: a short sheet with a plain inset list, like iOS's own add menus. Picking a row hands back the route;
/// RootView presents it once this sheet is gone.
struct LogMenuSheet: View {
    let pick: (SheetRoute) -> Void
    @Environment(\.dismiss) private var dismiss

    private let rows: [(title: String, icon: String, route: SheetRoute)] = [
        ("Meal", "fork.knife", .newMeal()),
        ("Meal photo", "camera", .newMeal(photoFirst: true)),
        ("Insulin", "syringe", .newInsulin()),
        ("Glucose", "drop", .newGlucose),
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(rows, id: \.title) { row in
                    Button { pick(row.route) } label: {
                        Label(row.title, systemImage: row.icon)
                            .foregroundStyle(Color.textPrimary)
                            .frame(minHeight: 36)
                    }
                    .labelStyle(GreyIconLabel())
                }
            }
            .scrollDisabled(true)
            .scrollContentBackground(.hidden)
            .background(Color.surfaceBase)
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(372)])
        .presentationBackground(Color.surfaceBase)
        .presentationDragIndicator(.hidden)
    }
}

/// Icon in secondary grey in a fixed column, title in primary text.
private struct GreyIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 14) {
            configuration.icon.foregroundStyle(Color.textSecondary).frame(width: 24)
            configuration.title
        }
    }
}
