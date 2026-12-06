import WidgetKit
import SwiftUI
import AppIntents

enum QuickTarget: String, AppEnum, CaseIterable {
    case photo, meal, insulin, chart, repeatLast, history

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Opens"
    static let caseDisplayRepresentations: [QuickTarget: DisplayRepresentation] = [
        .photo: "Meal photo", .meal: "Log meal", .insulin: "Insulin",
        .chart: "Chart", .repeatLast: "Repeat last meal", .history: "Meal history",
    ]

    var title: String {
        switch self {
        case .photo: "Meal photo"
        case .meal: "Log meal"
        case .insulin: "Insulin"
        case .chart: "Chart"
        case .repeatLast: "Repeat last meal"
        case .history: "Meal history"
        }
    }

    var symbol: String {
        switch self {
        case .photo: "camera.fill"
        case .meal: "fork.knife"
        case .insulin: "syringe"
        case .chart: "chart.xyaxis.line"
        case .repeatLast: "arrow.counterclockwise"
        case .history: "list.bullet"
        }
    }

    var url: URL {
        let link = switch self {
        case .photo: "betatrace://dashboard/meals/log?photo=1"
        case .meal: "betatrace://dashboard/meals/log"
        case .insulin: "betatrace://dashboard/insulin/log"
        case .chart: "betatrace://dashboard"
        case .repeatLast: "betatrace://dashboard/meals/log?repeat=last"
        case .history: "betatrace://dashboard/meals"
        }
        return URL(string: link)!
    }
}

struct QuickLogIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Quick Log"
    static let description = IntentDescription("Open a BetaTrace log screen in one tap.")

    // nil = the size's default (Meal photo for small/circular, Log meal for rectangular/inline)
    @Parameter(title: "Opens")
    var target: QuickTarget?
}

struct QuickLogEntry: TimelineEntry {
    let date: Date
    let target: QuickTarget?
}

struct QuickLogProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuickLogEntry { QuickLogEntry(date: .now, target: nil) }
    func snapshot(for configuration: QuickLogIntent, in context: Context) async -> QuickLogEntry {
        QuickLogEntry(date: .now, target: configuration.target)
    }
    func timeline(for configuration: QuickLogIntent, in context: Context) async -> Timeline<QuickLogEntry> {
        Timeline(entries: [QuickLogEntry(date: .now, target: configuration.target)], policy: .never)
    }
}

struct QuickLogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "QuickLog", intent: QuickLogIntent.self, provider: QuickLogProvider()) { entry in
            QuickLogView(entry: entry)
        }
        .configurationDisplayName("Quick Log")
        .description("Meal photo, meal, insulin and chart shortcuts.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct QuickLogView: View {
    let entry: QuickLogEntry
    @Environment(\.widgetFamily) private var family

    private var target: QuickTarget {
        entry.target ?? (family == .systemSmall || family == .accessoryCircular ? .photo : .meal)
    }

    var body: some View {
        content.betaTraceBackground(family)
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .systemMedium:
            grid
        case .systemLarge:
            VStack(spacing: 8) {
                grid
                row(.repeatLast)
                row(.history)
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: target.symbol).font(.system(size: 22, weight: .semibold))
            }
            .widgetURL(target.url)
            .widgetAccentable()
            .accessibilityLabel(target.title)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: target.symbol).font(.system(size: 22, weight: .semibold)).widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(target.title).font(.headline)
                    Text("BetaTrace").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .widgetURL(target.url)
        case .accessoryInline:
            Label(target.title, systemImage: target.symbol).widgetURL(target.url)
        default: // systemSmall
            VStack(alignment: .leading) {
                Image(systemName: target.symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(target.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.text)
                Text("BetaTrace").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(target.url)
        }
    }

    private var grid: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow { tile(.photo); tile(.meal) }
            GridRow { tile(.insulin); tile(.chart) }
        }
    }

    private func tile(_ t: QuickTarget) -> some View {
        Link(destination: t.url) {
            VStack(alignment: .leading, spacing: 0) {
                // fixed icon box: fork.knife / syringe are taller glyphs and would otherwise squeeze their label smaller
                Image(systemName: t.symbol).font(.system(size: 16, weight: .semibold))
                    .frame(width: 22, height: 18, alignment: .leading)
                Spacer(minLength: 2)
                Text(t.title).font(.system(size: 14, weight: .semibold)).lineLimit(1).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Palette.text)
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Palette.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func row(_ t: QuickTarget) -> some View {
        Link(destination: t.url) {
            HStack(spacing: 10) {
                Image(systemName: t.symbol).font(.system(size: 15, weight: .semibold)).frame(width: 22)
                Text(t.title).font(.system(size: 15, weight: .semibold))
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Palette.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
