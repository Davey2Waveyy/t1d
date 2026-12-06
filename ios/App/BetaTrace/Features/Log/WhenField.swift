import SwiftUI

/// §4.3.6: one scrolling row of Now · 15 min · 30 min · 1 h chips, plus a compact date-and-time picker capped at now.
/// Sheets resolve the time with `LogRules.resolveWhen` at save.
struct WhenField: View {
    @Binding var date: Date
    @State private var chip: Int?          // minutes ago of the selected chip; nil once the picker sets a custom time
    @State private var tick = 0

    private static let chips: [(minutes: Int, title: String, a11y: String)] = [
        (0, "Now", "Now"), (15, "15 min", "15 minutes ago"), (30, "30 min", "30 minutes ago"), (60, "1 h", "1 hour ago"),
    ]

    init(date: Binding<Date>) {
        _date = date
        _chip = State(initialValue: abs(date.wrappedValue.timeIntervalSinceNow) < 60 ? 0 : nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Self.chips, id: \.minutes) { c in
                        let on = chip == c.minutes
                        Button {
                            tick += 1
                            chip = c.minutes
                            date = .now.addingTimeInterval(-Double(c.minutes) * 60)
                        } label: {
                            Text(c.title).font(.subheadline.weight(.medium)).monospacedDigit()
                                .foregroundStyle(on ? Color.onInk : Color.textPrimary)
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .background(on ? Color.ink : Color.surfaceOverlay, in: .capsule)
                                .overlay(Capsule().strokeBorder(on ? Color.clear : Color.borderDefault))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(c.a11y)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()

            DatePicker("Time", selection: $date, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.compact)
                .foregroundStyle(Color.textSecondary)
        }
        .sensoryFeedback(.selection, trigger: tick)
        .onChange(of: date) { _, new in
            // A picker edit that no longer matches the chip deselects it.
            if let c = chip, abs(new.timeIntervalSince(.now.addingTimeInterval(-Double(c) * 60))) > 5 { chip = nil }
        }
    }
}
