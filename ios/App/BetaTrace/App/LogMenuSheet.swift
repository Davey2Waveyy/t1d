import SwiftUI

/// The "+" menu: a short bottom sheet with four large tiles. Picking one hands back the route; RootView presents it after this sheet is gone.
struct LogMenuSheet: View {
    let pick: (SheetRoute) -> Void

    private struct Item: Identifiable {
        let id: String; let icon: String; let tint: Color; let caption: String; let route: SheetRoute
    }

    private let items: [Item] = [
        Item(id: "Meal", icon: "fork.knife", tint: .carbs, caption: "Carbs and timing", route: .newMeal()),
        Item(id: "Meal photo", icon: "camera.fill", tint: .carbs, caption: "Snap it, estimate carbs", route: .newMeal(photoFirst: true)),
        Item(id: "Insulin", icon: "syringe.fill", tint: .insulin, caption: "Bolus, basal, correction", route: .newInsulin()),
        Item(id: "Glucose", icon: "drop.fill", tint: .glucoseNormal, caption: "Fingerstick or meter", route: .newGlucose),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Log").font(.title2.bold()).foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow { tile(items[0]); tile(items[1]) }
                GridRow { tile(items[2]); tile(items[3]) }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 32)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(336)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.surfaceBase)
    }

    private func tile(_ item: Item) -> some View {
        Button { pick(item.route) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(item.tint)
                    .frame(width: 40, height: 40)
                    .background(item.tint.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.id).font(.headline).foregroundStyle(Color.textPrimary)
                    Text(item.caption).font(.footnote).foregroundStyle(Color.textSecondary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(14)
            .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.borderSubtle))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityHint(item.caption)
    }
}

private struct PressScaleStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
