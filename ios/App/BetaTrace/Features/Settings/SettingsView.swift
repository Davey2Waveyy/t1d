import SwiftUI

/// Settings (§4.8). A Form where every change saves immediately; no Save buttons.
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(CoachEngine.self) private var coach

    init() {}

    var body: some View {
        @Bindable var store = store
        Form {
            if store.loadError != nil {
                LoadErrorLine("Some settings could not load. Defaults are shown.").listRowBackground(Color.clear)
            }

            Section("Glucose") {
                Picker("Unit", selection: $store.settings.unit) {
                    Text("mg/dL").tag(GlucoseUnit.mgdl)
                    Text("mmol/L").tag(GlucoseUnit.mmol)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Glucose unit")
                ThresholdStepper(title: "Low", mgdl: $store.settings.low, unit: store.settings.unit,
                                 mg: 54...100, mmol: 3.0...5.6)
                ThresholdStepper(title: "High", mgdl: $store.settings.high, unit: store.settings.unit,
                                 mg: 120...300, mmol: 6.7...16.7)
            }
            .listRowBackground(Color.surfaceRaised)

            DexcomSection()

            if coach.status != .osTooOld {
                Section {
                    NavigationLink(value: MorePage.coachSettings) {
                        LabeledContent("AI coach", value: store.aiProfile.enabled ? store.aiProfile.name : "Off")
                    }
                }
                .listRowBackground(Color.surfaceRaised)
            }

            Section("Appearance") {
                Picker("Appearance", selection: $store.settings.appearance) {
                    Text("System").tag(Appearance.system)
                    Text("Dark").tag(Appearance.dark)
                    Text("Light").tag(Appearance.light)
                }
                .pickerStyle(.segmented)
            }
            .listRowBackground(Color.surfaceRaised)

            DataSection()

            Section {} footer: {
                Text("Not medical advice. Don't use BetaTrace for dosing decisions.")
            }
        }
        .redacted(reason: store.isLoaded ? [] : .placeholder)
        .disabled(!store.isLoaded)
        .scrollContentBackground(.hidden)
        .background(Color.surfaceBase)
        .navigationTitle("Settings")
    }
}

/// Low/high threshold in the display unit; stored in mg/dL. The bounds never overlap, so low < high always holds.
private struct ThresholdStepper: View {
    let title: String
    @Binding var mgdl: Double
    let unit: GlucoseUnit
    let mg: ClosedRange<Double>, mmol: ClosedRange<Double>

    private var step: Double { unit == .mmol ? 0.1 : 1 }
    private var range: ClosedRange<Double> { unit == .mmol ? mmol : mg }
    /// Display value snapped to the step, so a stored 70 mg/dL reads 3.9 and steps to 4.0, not 3.988.
    private var value: Binding<Double> {
        Binding(
            get: { (unit.fromMgdl(mgdl) / step).rounded() * step },
            set: { mgdl = unit.toMgdl(min(max(($0 / step).rounded() * step, range.lowerBound), range.upperBound)) }
        )
    }

    var body: some View {
        Stepper(value: value, in: range, step: step) {
            LabeledContent(title) {
                Text("\(unit.string(unit.toMgdl(value.wrappedValue))) \(unit.label)").monospacedDigit()
            }
        }
        .sensoryFeedback(.selection, trigger: mgdl)
        .accessibilityValue("\(unit.string(unit.toMgdl(value.wrappedValue))) \(unit.label)")
    }
}

#if DEBUG
#Preview {
    NavigationStack { SettingsView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
        .environment(CoachEngine())
}
#endif
