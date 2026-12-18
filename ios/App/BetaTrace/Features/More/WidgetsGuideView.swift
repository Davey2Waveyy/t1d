import SwiftUI

/// More → Widgets: what the Quick Log and Glucose widgets look like, and how to add them (apps can't add widgets themselves).
// ponytail: lightweight replicas of BetaTraceWidgets' views; the real ones need WidgetKit's family/container environment.
// Keep these in step when the widget layouts change.
struct WidgetsGuideView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                section("Home Screen") {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            preview("Quick Log, small") { quickSmall.widgetTile(width: 158) }
                            preview("Quick Log, medium") { quickMedium.widgetTile(width: 338) }
                            preview("Glucose, small") { glucoseSmall.widgetTile(width: 158) }
                            preview("Glucose, medium") { glucoseMedium.widgetTile(width: 338) }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .contentMargins(.horizontal, 16, for: .scrollContent)
                    .padding(.horizontal, -16)
                    steps([
                        "Touch and hold an empty spot on the Home Screen until the apps jiggle.",
                        "Tap Edit in the top-left corner, then Add Widget.",
                        "Search for BetaTrace.",
                        "Pick Quick Log or Glucose, swipe to a size, then tap Add Widget.",
                        "To change what Quick Log opens, touch and hold it, then tap Edit Widget.",
                    ])
                }
                section("Lock Screen") {
                    lockScreen
                    steps([
                        "Touch and hold the Lock Screen, then tap Customize.",
                        "Tap Lock Screen, then tap the widget area under the time.",
                        "Choose BetaTrace, then tap Glucose or Quick Log.",
                        "Tap Done.",
                    ])
                }
                Text("Glucose widgets need Dexcom connected with Stay signed in on.")
                    .font(.footnote).foregroundStyle(Color.textSecondary)
            }
            .padding(16)
        }
        .background(Color.surfaceBase)
        .navigationTitle("Widgets")
    }

    // MARK: data

    private var latest: GlucoseReading {
        store.readings.first ?? GlucoseReading(mgdl: 112, recordedAt: .now, source: .dexcom, trend: "Flat")
    }
    private var value: String { store.settings.unit.string(latest.mgdl) }
    private var arrow: String { GlucoseLogic.arrow(latest.trend) }
    private var status: (state: GlucoseState, word: String) { store.settings.status(latest.mgdl) }

    // MARK: Home Screen replicas

    private var quickSmall: some View {
        VStack(alignment: .leading) {
            Image(systemName: "camera.fill").font(.system(size: 26, weight: .semibold))
            Spacer()
            Text("Meal photo").font(.system(size: 17, weight: .semibold))
            Text("BetaTrace").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.textSecondary)
        }
        .foregroundStyle(Color.textPrimary)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var quickMedium: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow { tile("camera.fill", "Meal photo"); tile("fork.knife", "Log meal") }
            GridRow { tile("syringe", "Insulin"); tile("chart.xyaxis.line", "Chart") }
        }
    }

    private func tile(_ symbol: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).frame(width: 22, height: 18, alignment: .leading)
            Spacer(minLength: 2)
            Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(Color.textPrimary)
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.widgetTile, in: .rect(cornerRadius: 14, style: .continuous))
    }

    private var glucoseSmall: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("BetaTrace").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.textSecondary)
                Spacer(minLength: 4)
                Text(status.word).font(.system(size: 10, weight: .bold)).foregroundStyle(status.state.color)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 44, weight: .bold)).minimumScaleFactor(0.6)
                Text(arrow).font(.system(size: 24, weight: .bold))
            }
            .foregroundStyle(status.state.color).lineLimit(1)
            Text(store.settings.unit.label).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.textSecondary)
            Spacer(minLength: 0)
            Text("Just now").font(.system(size: 10, weight: .medium)).foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var glucoseMedium: some View {
        HStack(spacing: 14) {
            glucoseSmall
            VStack(alignment: .trailing, spacing: 8) {
                sparkline
                Label("Log meal", systemImage: "fork.knife")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.textPrimary)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(Color.widgetTile, in: .capsule)
            }
        }
    }

    /// Last 3 h over the target band, like the widget's Sparkline.
    private var sparkline: some View {
        let now = Date.now, span = 3 * 3600.0, lo = 40.0, hi = 300.0
        let points = store.readings(since: now.addingTimeInterval(-span))
        let low = store.settings.low, high = store.settings.high
        return GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let y = { (v: Double) in h - (min(hi, max(lo, v)) - lo) / (hi - lo) * h }
            let x = { (t: Date) in w - now.timeIntervalSince(t) / span * w }
            ZStack {
                Path { $0.addRect(CGRect(x: 0, y: y(high), width: w, height: y(low) - y(high))) }.fill(Color.widgetTile)
                Path { p in
                    for (i, r) in points.enumerated() {
                        let pt = CGPoint(x: x(r.recordedAt), y: y(r.mgdl))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .stroke(status.state.color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
    }

    // MARK: Lock Screen replica

    private var lockScreen: some View {
        VStack(spacing: 10) {
            Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(.system(size: 15, weight: .semibold))
            Text("9:41").font(.system(size: 72, weight: .bold, design: .rounded))
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(.white.opacity(0.18))
                    VStack(spacing: -2) {
                        Text(value).font(.system(size: 20, weight: .bold)).minimumScaleFactor(0.6)
                        Text(arrow).font(.system(size: 14, weight: .semibold))
                    }
                }
                .frame(width: 64, height: 64)
                HStack(spacing: 8) {
                    Image(systemName: "fork.knife").font(.system(size: 22, weight: .semibold))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Log meal").font(.headline)
                        Text("BetaTrace").font(.caption).opacity(0.7)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(width: 150, height: 64)
                .background(.white.opacity(0.18), in: .rect(cornerRadius: 14, style: .continuous))
            }
        }
        .foregroundStyle(.white)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.32), Color(red: 0.05, green: 0.06, blue: 0.1)],
                                   startPoint: .top, endPoint: .bottom),
                    in: .rect(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: Lock Screen with the Glucose circle and Quick Log rectangle widgets")
    }

    // MARK: layout

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func preview(_ name: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 8) {
            content()
            Text(name).font(.caption).foregroundStyle(Color.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: \(name) widget")
    }

    private func steps(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(i + 1)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(Color.onInk)
                        .frame(minWidth: 26, minHeight: 26).background(Color.ink, in: .circle)
                    Text(line).font(.body).foregroundStyle(Color.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfaceRaised, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.borderSubtle))
    }
}

private extension Color {
    // Widget palette (BetaTraceWidgetsBundle.Palette).
    static let widgetBackground = Color(dark: 0x0F1011, light: 0xFFFFFF)
    static let widgetTile = Color(dark: 0x17181A, light: 0xF1F1F2)
}

private extension View {
    /// Home Screen widget shape at iPhone size (158 × 158 small, 338 × 158 medium).
    func widgetTile(width: CGFloat) -> some View {
        padding(16)
            .frame(width: width, height: 158)
            .background(Color.widgetBackground, in: .rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.borderDefault))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
    }
}

#if DEBUG
#Preview {
    NavigationStack { WidgetsGuideView() }.environment(AppStore.preview())
}
#endif
