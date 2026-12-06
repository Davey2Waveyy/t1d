import SwiftUI

/// §4.5. Fingerstick in the settings unit (no per-entry toggle, D13) with a plausibility hint. Dexcom readings open read-only.
struct GlucoseLogSheet: View {
    enum Mode: Hashable { case new, edit(GlucoseReading) }   // dexcom → read-only
    let mode: Mode
    init(mode: Mode) { self.mode = mode }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    private enum Field { case value, notes }
    @FocusState private var focus: Field?

    private struct Draft: Equatable { var value = "", notes = "", when = Date.now }
    @State private var draft = Draft()
    @State private var initial: Draft?
    @State private var touched = false
    @State private var formError: String?
    @State private var savedTick = 0
    @State private var errorTick = 0
    @State private var hintTick = 0

    private var editing: GlucoseReading? { if case .edit(let r) = mode { r } else { nil } }
    private var unit: GlucoseUnit { store.settings.unit }

    var body: some View {
        NavigationStack {
            if let r = editing, r.source == .dexcom { ReadOnlyReading(reading: r) } else { form }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Form

    private var form: some View {
        let error = touched ? Validate.glucose(draft.value, unit: unit) : nil
        let hints = LogRules.glucoseSuggestions(draft.value, unit: unit)
        return Form {
            if store.dexcom != nil, editing == nil {
                Section { FieldMessage("Dexcom is logging readings automatically. Add a fingerstick here.", kind: .info) }
                    .listRowBackground(Color.surfaceRaised)
            }
            Section("Reading") {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField(unit == .mmol ? "5.6" : "100", text: $draft.value)
                        .bigNumberField()
                        .focused($focus, equals: .value)
                        .accessibilityLabel("Reading in \(unit.label)")
                    Text(unit.label).font(.body).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                if !hints.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldMessage("That's outside the \(unit.label) range. Did you mean:", kind: .caution)
                        HStack(spacing: 8) {
                            ForEach(hints, id: \.self) { v in
                                Button("\(Fmt.oneDecimal(v)) \(unit.label)") {
                                    draft.value = Fmt.oneDecimal(v)
                                    hintTick += 1
                                }
                                .buttonStyle(.bordered).frame(minHeight: 44)
                                .accessibilityLabel("Use \(Fmt.oneDecimal(v)) \(unit.label)")
                            }
                        }
                    }
                } else if let error {
                    FieldMessage(error)
                } else if Validate.glucose(draft.value, unit: unit) == nil, let mg = LogRules.mgdl(draft.value, unit: unit) {
                    let s = store.settings.status(mg)
                    Label(s.word, systemImage: s.state.symbol).font(.footnote.weight(.medium)).foregroundStyle(s.state.color)
                }
            }
            .listRowBackground(Color.surfaceRaised)

            Section("When") { WhenField(date: $draft.when) }
                .listRowBackground(Color.surfaceRaised)

            Section("Note") {
                TextField("Meal context, symptoms, activity, or sensor check", text: $draft.notes, axis: .vertical)
                    .lineLimit(3...6)
                    .textInputAutocapitalization(.sentences)
                    .focused($focus, equals: .notes)
                    .onChange(of: draft.notes) { _, n in if n.count > 500 { draft.notes = String(n.prefix(500)) } }
            }
            .listRowBackground(Color.surfaceRaised)

            if let formError { Section { FieldMessage(formError) }.listRowBackground(Color.surfaceRaised) }
        }
        .logSheetChrome(editing == nil ? "Log glucose" : "Edit reading", save: editing == nil ? "Save reading" : "Update",
                        isDirty: initial.map { $0 != draft } ?? false,
                        canSave: !draft.value.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save)
        .toolbar {
            if let r = editing {
                ToolbarItem(placement: .primaryAction) {
                    EditEntryMenu(logAgain: nil) { store.delete(.reading(r.id)); dismiss() }
                }
            }
        }
        .keyboardBar(next: focus == .value ? { focus = .notes } : nil) { focus = nil }
        .onChange(of: focus) { old, _ in if old == .value { touched = true } }
        .sensoryFeedback(.success, trigger: savedTick)
        .sensoryFeedback(.warning, trigger: errorTick)
        .sensoryFeedback(.selection, trigger: hintTick)
        .onAppear {
            guard initial == nil else { return }
            if let r = editing { draft = Draft(value: unit.string(r.mgdl), notes: r.notes, when: r.recordedAt) }
            initial = draft
        }
        .task {
            guard editing == nil else { return }   // edit mode opens for review, keyboard down
            try? await Task.sleep(for: .milliseconds(150))
            focus = .value
        }
    }

    private func save() {
        touched = true
        guard Validate.glucose(draft.value, unit: unit) == nil, var mg = LogRules.mgdl(draft.value, unit: unit) else { errorTick += 1; return }
        // Unchanged text keeps the stored value (a 100.8 mg/dL reading shown as "101" mustn't drift on Update).
        if let r = editing, draft.value == initial?.value { mg = r.mgdl }
        let untouchedNow = editing == nil && draft.when == initial?.when
        var r = editing ?? GlucoseReading(mgdl: mg, recordedAt: .now)
        r.mgdl = mg
        r.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        r.recordedAt = LogRules.resolveWhen(untouchedNow ? .now : draft.when)
        do {
            try store.save(r)
            savedTick += 1
            dismiss()
        } catch {
            formError = (error as? ValidationError)?.message ?? "Couldn't save this reading. Try again."
            errorTick += 1
        }
    }
}

/// Dexcom reading: value + arrow + status, time, source. No Save or Delete.
private struct ReadOnlyReading: View {
    let reading: GlucoseReading
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 56

    var body: some View {
        let unit = store.settings.unit
        let s = store.settings.status(reading.mgdl)
        let arrow = GlucoseLogic.arrow(reading.trend)
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(unit.string(reading.mgdl))
                            .font(.system(size: heroSize, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(unit.label).font(.body).foregroundStyle(Color.textSecondary)
                        if !arrow.isEmpty { Text(arrow).font(.title).foregroundStyle(s.state.color) }
                    }
                    Label(s.word, systemImage: s.state.symbol).font(.subheadline.weight(.medium)).foregroundStyle(s.state.color)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Glucose \(unit.string(reading.mgdl)) \(unit.label), \(s.word)")
                LabeledContent("Time") {
                    Text("\(reading.recordedAt.formatted(date: .abbreviated, time: .shortened)) · \(Fmt.age(reading.recordedAt, now: .now))")
                        .monospacedDigit()
                }
                LabeledContent("Source", value: "Dexcom")
            } footer: {
                Text("Dexcom readings can't be edited.")
            }
            .listRowBackground(Color.surfaceRaised)
        }
        .scrollContentBackground(.hidden)
        .background(Color.surfaceBase)
        .navigationTitle("Reading")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}
