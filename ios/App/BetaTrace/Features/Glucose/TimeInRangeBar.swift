import SwiftUI

/// Stacked time-in-range bar plus a legend (§4.2). Every segment is labelled with a word and %, never colour alone.
struct TimeInRangeBar: View {
    private let readings: [GlucoseReading]
    private let settings: Settings
    init(readings: [GlucoseReading], settings: Settings) { self.readings = readings; self.settings = settings }

    private struct Row: Identifiable { let id: String; let symbol: String; let color: Color; let range: String; let percent: Int }

    private var rows: [Row] {
        let t = GlucoseStats.timeInRange(readings, low: settings.low, high: settings.high)
        let u = settings.unit, urgent = GlucoseLogic.urgentLow
        return [
            Row(id: "Very low", symbol: "exclamationmark.triangle.fill", color: .glucoseLow, range: "Below \(u.string(urgent))", percent: t.veryLow),
            Row(id: "Low", symbol: GlucoseState.low.symbol, color: .glucoseLow.opacity(0.6), range: "\(u.string(urgent))–\(u.string(settings.low))", percent: t.low),
            Row(id: "In range", symbol: GlucoseState.normal.symbol, color: .glucoseNormal, range: "\(u.string(settings.low))–\(u.string(settings.high))", percent: t.inRange),
            Row(id: "High", symbol: GlucoseState.high.symbol, color: .glucoseHigh, range: "Above \(u.string(settings.high))", percent: t.high),
        ]
    }

    var body: some View {
        let rows = rows
        VStack(alignment: .leading, spacing: 12) {
            Text("Time in range").font(.headline).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
            GeometryReader { g in
                let visible = rows.filter { $0.percent > 0 }
                let spacing = 2.0 * Double(max(0, visible.count - 1))
                HStack(spacing: 2) {
                    ForEach(visible) { r in
                        Rectangle().fill(r.color).frame(width: max(2, (g.size.width - spacing) * Double(r.percent) / 100))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.surfaceInput)
                .clipShape(.capsule)
            }
            .frame(height: 12)
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                ForEach(rows) { r in
                    HStack(spacing: 10) {
                        Image(systemName: r.symbol).foregroundStyle(r.color).frame(width: 22).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(r.id).font(.subheadline).foregroundStyle(Color.textPrimary)
                            Text("\(r.range) \(settings.unit.label)").font(.caption).monospacedDigit().foregroundStyle(Color.textSecondary)
                        }
                        Spacer()
                        Text("\(r.percent)%").font(.body.weight(.semibold)).monospacedDigit().foregroundStyle(Color.textPrimary)
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(r.id), \(r.range) \(settings.unit.label), \(r.percent) percent")
                }
            }
        }
    }
}

#if DEBUG
#Preview {
    let store = AppStore.preview()
    TimeInRangeBar(readings: store.readings, settings: store.settings).card().padding().background(Color.surfaceBase)
}
#endif
