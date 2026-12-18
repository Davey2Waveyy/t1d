import SwiftUI
import Charts

/// Swift Charts glucose line shared by Home (compact) and the Glucose tab (§4.2).
/// The outer view prepares data from the store; `Plot` holds the scrub selection so dragging never re-filters 26k readings.
struct GlucoseChart: View {
    @Environment(AppStore.self) private var store
    let range: TimeInterval, compact: Bool
    init(range: TimeInterval, compact: Bool = false) { self.range = range; self.compact = compact }

    var body: some View {
        let now = Date()
        let start = now.addingTimeInterval(-range)
        let all = store.readings(since: start)
        let unit = store.settings.unit
        let raw = all.filter { $0.source == .dexcom }
        let dexcom = GlucoseStats.downsample(raw, maxPoints: 400)   // real readings incl. every bucket's min and max
        let manual = all.filter { $0.source == .manual }
        let line = Self.points(dexcom.isEmpty ? manual : dexcom, unit: unit, gap: max(30 * 60, 2.5 * range / 200))
        let dots = dexcom.isEmpty ? [] : Self.points(manual, unit: unit, gap: .infinity)
        // Reduced ranges (7D+) draw a min-max envelope with a mean line; the downsampled readings stay as scrub targets.
        let reduced = raw.count > dexcom.count
        let showMarkers = range <= 8 * 86400   // 30D/90D: too dense
        Plot(data: .init(
            line: reduced ? [] : line, dots: dots,
            bands: reduced ? Self.bands(raw, unit: unit, bucket: range <= 8 * 86400 ? 3 * 3600 : 86400) : [],
            targets: line + dots,
            markers: showMarkers ? markers(from: start) : [],
            start: start, end: now, unit: unit, settings: store.settings,
            summary: summary(all, unit: unit)), compact: compact)
        .frame(height: compact ? 170 : 260)
    }

    /// Display-unit points; a new line segment starts after a gap so the line never bridges missing sensor data.
    private static func points(_ rs: [GlucoseReading], unit: GlucoseUnit, gap: TimeInterval) -> [Point] {
        var seg = 0
        return rs.enumerated().map { i, r in
            if i > 0, r.recordedAt.timeIntervalSince(rs[i - 1].recordedAt) > gap { seg += 1 }
            return Point(id: r.id, date: r.recordedAt, mgdl: r.mgdl, value: unit.fromMgdl(r.mgdl), segment: seg)
        }
    }

    /// 7D: 3 h buckets keep meal shapes; 30D/90D: a daily envelope (smaller buckets alias the daily rhythm into noise).
    private static func bands(_ rs: [GlucoseReading], unit: GlucoseUnit, bucket: TimeInterval) -> [BandPoint] {
        let span = (rs.last?.recordedAt ?? .now).timeIntervalSince(rs.first?.recordedAt ?? .now)   // rs is oldest first
        let bs = GlucoseStats.bands(rs, buckets: max(1, Int((span / bucket).rounded(.up))))
        var seg = 0
        return bs.enumerated().map { i, b in
            if i > 0, b.date.timeIntervalSince(bs[i - 1].date) > 2.5 * bucket { seg += 1 }
            return BandPoint(id: i, date: b.date, lo: unit.fromMgdl(b.min), hi: unit.fromMgdl(b.max), mean: unit.fromMgdl(b.mean),
                             meanMgdl: b.mean, minMgdl: b.min, maxMgdl: b.max, segment: seg)
        }
    }

    private func markers(from start: Date) -> [Marker] {
        store.meals.prefix { $0.loggedAt >= start }.map {
            Marker(id: "meal-\($0.id)", date: $0.loggedAt, kind: .meal, title: "\($0.foodName), \(Fmt.grams($0.carbs))")
        } + store.doses.prefix { $0.loggedAt >= start }.map {
            Marker(id: "dose-\($0.id)", date: $0.loggedAt, kind: .dose,
                   title: "\($0.type.label)\($0.brand.isEmpty ? "" : " \($0.brand)"), \(Fmt.units($0.units))")
        }
    }

    private func summary(_ rs: [GlucoseReading], unit: GlucoseUnit) -> String {
        let span = range > 48 * 3600 ? "\(Int(range / 86400)) days" : "\(Int(range / 3600)) hours"
        guard let avg = GlucoseStats.average(rs) else { return "Glucose chart, last \(span). No readings." }
        let tir = GlucoseStats.timeInRange(rs, low: store.settings.low, high: store.settings.high)
        return "Glucose chart, last \(span). Average \(unit.string(avg)) \(unit.label), \(tir.inRange) percent in range."
    }

    struct Point: Identifiable, Equatable { let id: String; let date: Date; let mgdl: Double; let value: Double; let segment: Int }
    struct Marker: Identifiable { enum Kind { case meal, dose }; let id: String; let date: Date; let kind: Kind; let title: String }
    struct BandPoint: Identifiable { let id: Int; let date: Date; let lo, hi, mean, meanMgdl, minMgdl, maxMgdl: Double; let segment: Int }
    struct ChartData { var line: [Point], dots: [Point], bands: [BandPoint], targets: [Point], markers: [Marker], start: Date, end: Date, unit: GlucoseUnit, settings: Settings, summary: String }
}

private struct Plot: View {
    typealias Point = GlucoseChart.Point
    let data: GlucoseChart.ChartData
    let compact: Bool
    @State private var selectedDate: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var unit: GlucoseUnit { data.unit }
    private var low: Double { unit.fromMgdl(data.settings.low) }
    private var high: Double { unit.fromMgdl(data.settings.high) }
    private var span: TimeInterval { data.end.timeIntervalSince(data.start) }

    /// 40–250 mg/dL or 2.2–14 mmol/L, widened to fit the data and the thresholds.
    private var yDomain: ClosedRange<Double> {
        let values = data.targets.map(\.value)
        let lo = min(unit == .mmol ? 2.2 : 40, values.min() ?? .infinity, low)
        let hi = max(unit == .mmol ? 14 : 250, values.max() ?? -.infinity, high)
        return lo...hi
    }

    /// low and high plus round grid values that don't crowd them.
    private var yTicks: [Double] {
        let step = unit == .mmol ? 5.0 : 100.0, d = yDomain, gap = (d.upperBound - d.lowerBound) * 0.12
        let round = stride(from: step, through: d.upperBound, by: step).filter { v in v > d.lowerBound && abs(v - low) > gap && abs(v - high) > gap }
        return [low, high] + round
    }

    /// Hours, weekdays (>48 h) or dates (>8 d). Ticks too close to "now" are dropped so the last label never clips
    /// under the trailing y-axis.
    private var xTicks: [Date] {
        let cal = Calendar.current
        let (unit, count): (Calendar.Component, Int) = span > 40 * 86400 ? (.day, 14) : span > 8 * 86400 ? (.day, 7)
            : span > 48 * 3600 ? (.day, 1) : (.hour, max(1, Int(span / 3600 / 4)))
        var t = cal.dateInterval(of: unit, for: data.start)!.end
        var out: [Date] = []
        while t < data.end.addingTimeInterval(-span * 0.12) {
            if unit == .day || cal.component(.hour, from: t) % count == 0 { out.append(t) }
            t = cal.date(byAdding: unit, value: unit == .day ? count : 1, to: t)!
        }
        return out
    }

    private var selected: Point? {
        guard let t = selectedDate else { return nil }
        // ≤ ~420 points: linear scan is fine
        return data.targets.min { abs($0.date.timeIntervalSince(t)) < abs($1.date.timeIntervalSince(t)) }
    }

    var body: some View {
        let d = yDomain
        Chart {
            RectangleMark(xStart: .value("Start", data.start), xEnd: .value("End", data.end),
                          yStart: .value("Low", low), yEnd: .value("High", high))
                .foregroundStyle(Color.glucoseNormal.opacity(0.12))
                .accessibilityHidden(true)
            ForEach([low, high], id: \.self) { v in
                RuleMark(y: .value("Threshold", v))
                    .foregroundStyle(Color.glucoseNormal.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .accessibilityHidden(true)
            }
            ForEach(data.line) { p in
                AreaMark(x: .value("Time", p.date), yStart: .value("Floor", d.lowerBound), yEnd: .value("Glucose", p.value),
                         series: .value("Segment", "a\(p.segment)"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(LinearGradient(colors: [Color.ink.opacity(0.16), Color.ink.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .accessibilityHidden(true)
                LineMark(x: .value("Time", p.date), y: .value("Glucose", p.value), series: .value("Segment", "l\(p.segment)"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.ink)
                    .lineStyle(StrokeStyle(lineWidth: compact ? 1.75 : 2, lineCap: .round, lineJoin: .round))
                    .accessibilityLabel(Fmt.time(p.date))
                    .accessibilityValue("\(unit.string(p.mgdl)) \(unit.label)")
            }
            ForEach(data.bands) { b in
                AreaMark(x: .value("Time", b.date), yStart: .value("Min", b.lo), yEnd: .value("Max", b.hi), series: .value("Segment", "b\(b.segment)"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.ink.opacity(0.14))
                    .accessibilityHidden(true)
                LineMark(x: .value("Time", b.date), y: .value("Glucose", b.mean), series: .value("Segment", "m\(b.segment)"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.ink)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .accessibilityLabel(b.date.formatted(.dateTime.month(.abbreviated).day().hour()))
                    .accessibilityValue("Average \(unit.string(b.meanMgdl)), range \(unit.string(b.minMgdl)) to \(unit.string(b.maxMgdl)) \(unit.label)")
            }
            ForEach(data.dots) { p in
                PointMark(x: .value("Time", p.date), y: .value("Glucose", p.value))
                    .symbol(.circle).symbolSize(compact ? 30 : 44)
                    .foregroundStyle(Color.ink)
                    .accessibilityLabel("Fingerstick, \(Fmt.time(p.date))")
                    .accessibilityValue("\(unit.string(p.mgdl)) \(unit.label)")
            }
            ForEach(data.markers) { m in
                PointMark(x: .value("Time", m.date),   // doses sit just below meals so a pre-meal bolus doesn't hide the meal
                          y: .value("Marker", d.lowerBound + (m.kind == .meal ? 0.05 : 0) * (d.upperBound - d.lowerBound)))
                    .symbol(m.kind == .meal ? .diamond : .triangle).symbolSize(compact ? 36 : 48)
                    .foregroundStyle(m.kind == .meal ? Color.carbs : Color.insulin)
                    .accessibilityLabel("\(m.kind == .meal ? "Meal" : "Insulin"): \(m.title), \(Fmt.time(m.date))")
            }
            if let s = selected {
                RuleMark(x: .value("Selected", s.date))
                    .foregroundStyle(Color.borderStrong)
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) { callout(s) }
                    .accessibilityHidden(true)
                PointMark(x: .value("Selected", s.date), y: .value("Glucose", s.value))
                    .symbolSize(70).foregroundStyle(data.settings.status(s.mgdl).state.color)
                    .accessibilityHidden(true)
            }
        }
        .chartXScale(domain: data.start...data.end)
        .chartYScale(domain: d)
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            AxisMarks(position: .trailing, values: yTicks) { v in
                AxisGridLine().foregroundStyle(Color.borderSubtle)
                AxisValueLabel {
                    if let x = v.as(Double.self) { Text(unit == .mmol ? String(format: "%.1f", x) : String(Int(x.rounded()))).monospacedDigit() }
                }
                .foregroundStyle(Color.textMuted)
            }
        }
        .chartXAxis {
            AxisMarks(values: xTicks) { _ in
                AxisGridLine().foregroundStyle(Color.borderSubtle)
                AxisValueLabel(format: span > 8 * 86400 ? .dateTime.month(.abbreviated).day()
                               : span > 48 * 3600 ? .dateTime.weekday(.abbreviated) : .dateTime.hour())
                    .foregroundStyle(Color.textMuted)
            }
        }
        .overlay {
            if data.targets.isEmpty {
                Label("No readings in this range", systemImage: "waveform.path.ecg")
                    .font(.footnote).foregroundStyle(Color.textSecondary)
            }
        }
        .sensoryFeedback(.selection, trigger: selected?.id)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: data.start)
        .accessibilityLabel(data.summary)
    }

    private func callout(_ p: Point) -> some View {
        let s = data.settings.status(p.mgdl)
        let near = data.markers.filter { abs($0.date.timeIntervalSince(p.date)) <= 600 }
        return VStack(alignment: .leading, spacing: 2) {
            Text(span > 48 * 3600 ? p.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()) : Fmt.time(p.date))
                .font(.caption2).foregroundStyle(Color.textSecondary)
            HStack(spacing: 4) {
                Image(systemName: s.state.symbol).foregroundStyle(s.state.color).imageScale(.small)
                Text("\(unit.string(p.mgdl)) \(unit.label)").font(.footnote.weight(.semibold)).foregroundStyle(Color.textPrimary)
            }
            ForEach(near) { m in
                Label(m.title, systemImage: m.kind == .meal ? "fork.knife" : "syringe")
                    .font(.caption2).foregroundStyle(m.kind == .meal ? Color.carbs : Color.insulin).lineLimit(1)
            }
        }
        .monospacedDigit()
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.surfaceOverlay, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.borderDefault))
    }
}

#if DEBUG
#Preview {
    VStack(spacing: 24) {
        GlucoseChart(range: 24 * 3600, compact: true)
        GlucoseChart(range: 90 * 86400)
    }
    .padding().background(Color.surfaceBase)
    .environment(AppStore.preview())
}
#endif
