import SwiftUI

/// AI coach settings (§4.8). Every field writes store.aiProfile (clamped by the store) as you type; no Save button.
struct CoachSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(CoachEngine.self) private var coach
    @State private var confirmClear = false
    @FocusState private var focus: Field?

    private enum Field { case name, callMe, about }

    init() {}

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                HStack {
                    Text("Status").foregroundStyle(Color.textPrimary)
                    Spacer()
                    pill
                }
                if let fix = CoachPrompts.statusFix[coach.status] {
                    Text(fix).font(.footnote).foregroundStyle(Color.textSecondary)
                }
                if coach.status == .modelNotReady {
                    Button("Check again", systemImage: "arrow.clockwise") { coach.refreshStatus() }
                }
                Toggle("Use AI coach", isOn: $store.aiProfile.enabled)
            }
            .listRowBackground(Color.surfaceRaised)

            Section("Coach") {
                LabeledContent("Coach name") {
                    TextField("Coach name", text: $store.aiProfile.coachName, prompt: Text("Trace"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .focused($focus, equals: .name)
                        .onSubmit { focus = .callMe }
                }
                LabeledContent("What should it call you?") {
                    TextField("What should it call you?", text: $store.aiProfile.callMe, prompt: Text("Your name"))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .focused($focus, equals: .callMe)
                        .onSubmit { focus = .about }
                }
            }
            .listRowBackground(Color.surfaceRaised)

            Section {
                Picker("Tone", selection: $store.aiProfile.tone) {
                    ForEach(CoachTone.allCases) { Text(CoachPrompts.tones[$0]?.label ?? $0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .sensoryFeedback(.selection, trigger: store.aiProfile.tone)
            } header: {
                Text("Tone")
            } footer: {
                Text(CoachPrompts.tones[store.aiProfile.tone]?.text ?? "")
            }
            .listRowBackground(Color.surfaceRaised)

            Section {
                TextField("About me", text: $store.aiProfile.aboutMe,
                          prompt: Text("Anything that helps, like your routine, sports or what you're working on"), axis: .vertical)
                    .lineLimit(3...8)
                    .textInputAutocapitalization(.sentences)
                    .focused($focus, equals: .about)
            } header: {
                Text("About me")
            } footer: {
                Text("\(store.aiProfile.aboutMe.count)/400").monospacedDigit()
                    .accessibilityLabel("\(store.aiProfile.aboutMe.count) of 400 characters")
            }
            .listRowBackground(Color.surfaceRaised)

            Section {
                Button("Clear chat history", systemImage: "trash", role: .destructive) { confirmClear = true }
                    .disabled(store.chat.isEmpty)
            } footer: {
                Text("Runs entirely on your iPhone. Nothing you type or log is sent anywhere. Awareness only, not medical advice.")
            }
            .listRowBackground(Color.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceBase)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("AI coach")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                if focus == .name { Button("Next") { focus = .callMe } }
                if focus == .callMe { Button("Next") { focus = .about } }
                Button("Done") { focus = nil }
            }
        }
        .confirmationDialog("Clear chat history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear chat history", role: .destructive) {
                store.chat = []
                store.toast = Toast(message: "Chat history cleared")
            }
        }
    }

    @ViewBuilder private var pill: some View {
        switch coach.status {
        case .checking: StatusPill("Checking…", symbol: "ellipsis.circle", color: .textSecondary)
        case .available: StatusPill("On device · Ready", symbol: "checkmark.circle", color: .glucoseNormal)
        case .modelNotReady: StatusPill("Downloading", symbol: "arrow.down.circle", color: .glucoseHigh)
        case .appleIntelligenceNotEnabled: StatusPill("Needs setup", symbol: "exclamationmark.triangle", color: .glucoseHigh)
        default: StatusPill("Unavailable", symbol: "xmark.circle", color: .textSecondary)
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { CoachSettingsView() }
        .environment(AppStore.preview())
        .environment(CoachEngine())
}
#endif
