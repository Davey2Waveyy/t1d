import SwiftUI

// Shared components (§3.7, owner A).

/// Thumbnail (photo or type symbol), title, subtitle, amount, time. Reads the store from the environment.
struct EntryRow: View {
    @Environment(AppStore.self) private var store
    private let ref: EntryRef
    init(_ ref: EntryRef) { self.ref = ref }

    private struct Content {
        var title: String, subtitle: String, amount: String, amountColor: Color, amountSymbol: String?
        var symbol: String, tint: Color, photoId: String?, at: Date, a11y: String
    }

    private var content: Content? {
        switch ref {
        case .meal(let id):
            guard let m = store.meal(id) else { return nil }
            let amount = Fmt.grams(m.carbs)
            return Content(title: m.foodName, subtitle: m.mealType.label, amount: amount, amountColor: .carbs, amountSymbol: nil,
                           symbol: m.mealType.symbol, tint: .carbs, photoId: m.photoId, at: m.loggedAt,
                           a11y: "\(m.mealType.label), \(m.foodName), \(Int(m.carbs.rounded())) grams carbs, \(Fmt.time(m.loggedAt))")
        case .dose(let id):
            guard let d = store.dose(id) else { return nil }
            let title = d.brand.isEmpty ? "Dose" : d.brand
            return Content(title: title, subtitle: d.type.label, amount: Fmt.units(d.units), amountColor: .insulin, amountSymbol: nil,
                           symbol: "syringe", tint: .insulin, photoId: nil, at: d.loggedAt,
                           a11y: "\(d.type.label), \(title), \(Fmt.oneDecimal(d.units)) units, \(Fmt.time(d.loggedAt))")
        case .reading(let id):
            guard let r = store.reading(id) else { return nil }
            let s = store.settings.status(r.mgdl)
            let arrow = r.source == .dexcom ? GlucoseLogic.arrow(r.trend) : ""
            let value = store.settings.unit.string(r.mgdl)
            return Content(title: r.source == .dexcom ? "Dexcom" : "Fingerstick", subtitle: s.word,
                           amount: [value, arrow].filter { !$0.isEmpty }.joined(separator: " "), amountColor: s.state.color, amountSymbol: s.state.symbol,
                           symbol: "drop", tint: s.state.color, photoId: nil, at: r.recordedAt,
                           a11y: "Glucose \(value) \(store.settings.unit.label), \(s.word), \(Fmt.time(r.recordedAt))")
        }
    }

    var body: some View {
        if let c = content {
            HStack(spacing: 12) {
                thumbnail(c)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.title).font(.body).foregroundStyle(Color.textPrimary).lineLimit(1)
                    Text(c.subtitle).font(.footnote).foregroundStyle(Color.textSecondary)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        if let s = c.amountSymbol { Image(systemName: s).imageScale(.small) }
                        Text(c.amount).monospacedDigit()
                    }
                    .font(.body.weight(.semibold)).foregroundStyle(c.amountColor)
                    Text(Fmt.time(c.at)).font(.footnote).monospacedDigit().foregroundStyle(Color.textMuted)
                }
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(c.a11y)
        }
    }

    @ViewBuilder private func thumbnail(_ c: Content) -> some View {
        if let id = c.photoId, let img = store.image(id) {
            Image(uiImage: img).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 10))
        } else {
            Image(systemName: c.symbol).font(.body).foregroundStyle(Color.textSecondary)
                .frame(width: 44, height: 44).background(Color.surfaceOverlay, in: .rect(cornerRadius: 10))
        }
    }
}

/// `.undoToast(store)` on RootView: capsule with message + Undo, 5 s (10 s with VoiceOver).
struct UndoToastOverlay: ViewModifier {
    @Bindable var store: AppStore
    var active = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if active, let t = store.toast {
                HStack(spacing: 12) {
                    Text(t.message).font(.subheadline.weight(.medium)).foregroundStyle(Color.textPrimary)
                    if let undo = t.undo {
                        Button("Undo") { undo(); store.toast = nil }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                            .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 4)
                .frame(minHeight: 48)
                .background(Color.surfaceOverlay, in: .capsule)
                .overlay(Capsule().strokeBorder(Color.borderDefault))
                .padding(.bottom, 120)   // above the tab bar + bottom accessory
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .id(t.id)
                .task(id: t.id) {
                    AccessibilityNotification.Announcement(t.message).post()
                    // A cancelled sleep (the sheet's copy vanishing on dismiss) must not clear the toast RootView now shows.
                    try? await Task.sleep(for: .seconds(voiceOver ? 10 : 5))
                    guard !Task.isCancelled else { return }
                    if store.toast?.id == t.id { store.toast = nil }
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: store.toast?.id)
    }
}
/// Sheets cover RootView's overlay, so sheet content carries its own copy and RootView's goes quiet (`active: false`)
/// while a sheet is up: one visible toast, one VoiceOver announcement.
extension View { func undoToast(_ store: AppStore, active: Bool = true) -> some View { modifier(UndoToastOverlay(store: store, active: active)) } }

struct SafetyNoticeView: View {
    private let onAccept: () -> Void
    init(onAccept: @escaping () -> Void) { self.onAccept = onAccept }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "cross.case").font(.largeTitle).foregroundStyle(Color.ink).accessibilityHidden(true)
                Text("Safety first").font(.largeTitle.bold()).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
                Group {
                    Text("BetaTrace is for personal logging and spotting patterns. It is not medical advice, diagnosis, treatment, or an emergency tool.")
                    Text("Do not use BetaTrace to make insulin dosing, correction, or treatment decisions. Use your prescribed care plan and talk with a qualified clinician before changing therapy.")
                    Text("Your logs stay on this iPhone. Use Settings › Data › Export to keep a copy.")
                }
                .font(.body).foregroundStyle(Color.textSecondary)
            }
            .padding(24).padding(.top, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onAccept) {
                Text("I understand").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent).tint(.ink).foregroundStyle(Color.onInk)
            .padding(24)
        }
        .background(Color.surfaceBase)
    }
}

struct SectionHeader: View {
    private let title: String
    private let action: (title: String, run: () -> Void)?
    init(_ title: String, action: (title: String, run: () -> Void)? = nil) { self.title = title; self.action = action }

    var body: some View {
        HStack {
            Text(title).font(.headline).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            if let action {
                Button(action: action.run) {
                    HStack(spacing: 2) { Text(action.title); Image(systemName: "chevron.right").imageScale(.small) }
                        .font(.subheadline).frame(minHeight: 44)
                }
                .foregroundStyle(Color.textSecondary)
            }
        }
    }
}

/// Shared chip look, 44 pt min.
struct ChipButton: View {
    private let title: String, subtitle: String?, starred: Bool, action: () -> Void
    init(_ title: String, subtitle: String? = nil, starred: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.subtitle = subtitle; self.starred = starred; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if starred { Image(systemName: "star.fill").imageScale(.small).foregroundStyle(Color.glucoseHigh) }
                Text(title).lineLimit(1).foregroundStyle(Color.textPrimary)
                if let subtitle { Text(subtitle).monospacedDigit().foregroundStyle(Color.textSecondary) }
            }
            .font(.subheadline)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(Color.surfaceRaised, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.borderDefault))
        }
        .buttonStyle(.plain)
        .accessibilityLabel([title, subtitle, starred ? "favourite" : nil].compactMap { $0 }.joined(separator: ", "))
    }
}
