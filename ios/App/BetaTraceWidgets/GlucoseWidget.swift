import WidgetKit
import SwiftUI

private let dashboardURL = URL(string: "betatrace://dashboard")!
private let settingsURL = URL(string: "betatrace://dashboard/more/settings")!
private let mealURL = URL(string: "betatrace://dashboard/meals/log")!

struct GlucoseEntry: TimelineEntry {
    let date: Date
    let load: GlucoseLoad
    var unit: GlucoseUnit = .mmol
    var low: Double = 70
    var high: Double = 180
}

struct GlucoseProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlucoseEntry { Self.sample }

    func getSnapshot(in context: Context, completion: @escaping (GlucoseEntry) -> Void) {
        if context.isPreview { return completion(Self.sample) }
        Task { completion(await Self.current()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlucoseEntry>) -> Void) {
        Task {
            let entry = await Self.current()
            var entries = [entry]
            // second entry flips the view to "stale" on time, without a network refresh
            if case .readings(let rs, _) = entry.load, let first = rs.first {
                let staleAt = first.at.addingTimeInterval(GlucoseLogic.staleMinutes * 60 + 1)
                if staleAt > entry.date { entries.append(GlucoseEntry(date: staleAt, load: entry.load, unit: entry.unit, low: entry.low, high: entry.high)) }
            }
            let next: Date = switch entry.load {
            case .noConfig, .signInAgain: entry.date.addingTimeInterval(60 * 60) // nothing to fetch; the app reloads us on config change
            default: entry.date.addingTimeInterval(10 * 60)
            }
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }

    static func current() async -> GlucoseEntry {
        guard let config = WidgetConfigStore.load() else { return GlucoseEntry(date: .now, load: .noConfig) }
        return GlucoseEntry(date: .now, load: await GlucoseCoalescer.shared.load(config),
                            unit: GlucoseUnit(rawValue: config.unit) ?? .mmol, low: config.low, high: config.high)
    }

    static var sample: GlucoseEntry {
        let now = Date.now
        let values: [Double] = [142, 138, 131, 126, 122, 119, 117, 114, 112, 112, 111, 112]
        let rs = values.enumerated().map { i, v in
            Reading(mgdl: v, at: now.addingTimeInterval(-Double(values.count - 1 - i) * 15 * 60 - 120), trend: "Flat")
        }.reversed()
        return GlucoseEntry(date: now, load: .readings(Array(rs), offline: false))
    }
}

struct GlucoseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Glucose", provider: GlucoseProvider()) { entry in
            GlucoseView(entry: entry)
        }
        .configurationDisplayName("Glucose")
        .description("Your latest Dexcom reading and trend. For awareness only; confirm with a meter before treating.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct GlucoseView: View {
    let entry: GlucoseEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.betaTraceBackground(family)
    }

    @ViewBuilder private var content: some View {
        switch entry.load {
        case .readings(let rs, let offline):
            if let s = GlucoseLogic.summarize(rs, now: entry.date, low: entry.low, high: entry.high) {
                reading(s, offline: offline).widgetURL(dashboardURL)
            }
        case .noConfig:
            message("Connect Dexcom in BetaTrace with Stay signed in on", short: "Connect").widgetURL(settingsURL)
        case .signInAgain:
            message("Open BetaTrace to sign in again", short: "Sign in").widgetURL(settingsURL)
        case .failed(let why):
            message(why, short: "No data").widgetURL(dashboardURL)
        }
    }

    // MARK: reading

    private func tone(_ s: GlucoseLogic.Summary) -> Color { s.stale ? Palette.muted : Palette.glucose(s.state) }
    private func value(_ s: GlucoseLogic.Summary) -> String { GlucoseLogic.format(s.current.mgdl, entry.unit) }
    private var unitLabel: String { entry.unit == .mgdl ? "mg/dL" : "mmol/L" }

    @ViewBuilder private func reading(_ s: GlucoseLogic.Summary, offline: Bool) -> some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2) {
                    Text(value(s)).font(.system(size: 20, weight: .bold)).minimumScaleFactor(0.6)
                    Text(s.stale ? GlucoseLogic.ago(s.current.at, now: entry.date) : s.arrow)
                        .font(.system(size: s.stale ? 10 : 14, weight: .semibold))
                }
                .opacity(s.stale ? 0.6 : 1)
            }
            .accessibilityElement(children: .combine)
        case .accessoryRectangular:
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(value(s)) \(s.arrow)").font(.system(size: 24, weight: .bold)).opacity(s.stale ? 0.6 : 1)
                    Text(s.stale ? "\(GlucoseLogic.ago(s.current.at, now: entry.date)) ago" : [GlucoseLogic.formatDelta(s.delta, entry.unit), unitLabel].filter { !$0.isEmpty }.joined(separator: " "))
                        .font(.system(size: 12, weight: s.stale ? .semibold : .medium))
                        .foregroundStyle(s.stale ? .primary : .secondary)
                }
                Sparkline(points: s.last3h, now: entry.date, low: entry.low, high: entry.high, line: .primary, band: .primary.opacity(0.15))
                    .widgetAccentable()
            }
        case .accessoryInline:
            Text([value(s), s.arrow].filter { !$0.isEmpty }.joined(separator: " ") + " · " + GlucoseLogic.ago(s.current.at, now: entry.date))
        case .systemMedium:
            HStack(spacing: 14) {
                summaryColumn(s, offline: offline)
                VStack(alignment: .trailing, spacing: 8) {
                    Sparkline(points: s.last3h, now: entry.date, low: entry.low, high: entry.high,
                              line: tone(s), band: Palette.tile, dot: Palette.text)
                    Link(destination: mealURL) {
                        Label("Log meal", systemImage: "fork.knife")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.text)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(Palette.tile, in: Capsule())
                    }
                }
            }
        default:
            summaryColumn(s, offline: offline)
        }
    }

    private func summaryColumn(_ s: GlucoseLogic.Summary, offline: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("BetaTrace").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
                Spacer(minLength: 4)
                if !s.stale { Text(s.word).font(.system(size: 10, weight: .bold)).foregroundStyle(tone(s)) }
            }
            if s.stale {
                // stale: the age is the headline, the value is dimmed
                (Text("No data ") + Text(s.current.at, style: .relative))
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value(s)).font(.system(size: 44, weight: .bold)).minimumScaleFactor(0.6)
                Text(s.arrow).font(.system(size: 24, weight: .bold))
            }
            .foregroundStyle(tone(s))
            .opacity(s.stale ? 0.5 : 1)
            .lineLimit(1)
            Text([GlucoseLogic.formatDelta(s.delta, entry.unit), unitLabel].filter { !$0.isEmpty }.joined(separator: "  "))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.muted)
            Spacer(minLength: 0)
            Group {
                if offline { Text("Offline · last known") }
                else if !s.stale { Text(s.current.at, style: .relative) + Text(" ago") }
            }
            .font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: no data

    @ViewBuilder private func message(_ text: String, short: String) -> some View {
        switch family {
        case .accessoryInline:
            Text("BetaTrace · \(short)")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "drop").font(.system(size: 20, weight: .semibold))
            }
            .accessibilityLabel(text)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text("BetaTrace").font(.headline)
                Text(text).font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Text("BetaTrace").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// 3 h line over the target band, drawn with Path.
struct Sparkline<Line: ShapeStyle, Band: ShapeStyle>: View {
    let points: [Reading] // oldest first
    let now: Date
    let low: Double
    let high: Double
    let line: Line
    let band: Band
    var dot: Color? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let lo = 40.0, hi = 300.0, span = 3 * 3600.0
            let y = { (v: Double) in h - (min(hi, max(lo, v)) - lo) / (hi - lo) * h }
            let x = { (t: Date) in w - now.timeIntervalSince(t) / span * w }
            ZStack {
                Path { $0.addRect(CGRect(x: 0, y: y(high), width: w, height: y(low) - y(high))) }.fill(band)
                Path { p in
                    for (i, r) in points.enumerated() {
                        let pt = CGPoint(x: x(r.at), y: y(r.mgdl))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .stroke(line, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                if let dot, let last = points.last {
                    Circle().fill(dot).frame(width: 7, height: 7).position(x: x(last.at), y: y(last.mgdl))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
