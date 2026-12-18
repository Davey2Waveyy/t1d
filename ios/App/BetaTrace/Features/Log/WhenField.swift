import SwiftUI

/// §4.3.6: Now · 15 min · 30 min · 1 h · Custom. Custom reveals the native time picker (capped at now); the day
/// only shows when it isn't today, reached with "Earlier day". Sheets resolve the time with `LogRules.resolveWhen` at save.
struct WhenField: View {
    @Binding var date: Date
    @State private var chip: Int?          // minutes ago of the selected chip; nil = Custom
    @State private var tick = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                HStack(spacing: 6) {
                    ForEach(Self.chips, id: \.minutes) { c in
                        chipButton(c.title, a11y: c.a11y, on: chip == c.minutes) {
                            chip = c.minutes
                            date = .now.addingTimeInterval(-Double(c.minutes) * 60)
                        }
                    }
                    chipButton("Custom", a11y: "Custom time", on: chip == nil) { chip = nil }
                        .accessibilityHint("Shows a time picker")
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()

            if chip == nil {
                HStack(spacing: 8) {
                    DatePicker("Time", selection: $date, in: ...Date.now, displayedComponents: .hourAndMinute)
                    Spacer(minLength: 0)
                    if Calendar.current.isDateInToday(date) {
                        Button("Earlier day") {
                            date = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
                            tick += 1
                        }
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                    } else {
                        DatePicker("Day", selection: $date, in: ...Date.now, displayedComponents: .date)
                    }
                }
                .labelsHidden()
                .datePickerStyle(.compact)
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: chip == nil)
        .sensoryFeedback(.selection, trigger: tick)
        .onChange(of: date) { _, new in
            // A picker edit that no longer matches the chip deselects it.
            if let c = chip, abs(new.timeIntervalSince(.now.addingTimeInterval(-Double(c) * 60))) > 5 { chip = nil }
        }
    }

    private func chipButton(_ title: String, a11y: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            tick += 1
            action()
        } label: {
            Text(title).font(.subheadline.weight(.medium)).monospacedDigit()
                .foregroundStyle(on ? Color.onInk : Color.textPrimary)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(on ? Color.ink : Color.surfaceOverlay, in: .capsule)
                .overlay(Capsule().strokeBorder(on ? Color.clear : Color.borderDefault))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
