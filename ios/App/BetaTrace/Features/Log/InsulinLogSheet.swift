import SwiftUI

/// §4.4. Units first; recent chips repeat a logged dose and select the units so they get checked. Never computes a dose.
struct InsulinLogSheet: View {
    enum Mode: Hashable { case new(prefill: InsulinDose?), edit(InsulinDose) }
    let mode: Mode
    init(mode: Mode) { self.mode = mode }

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    private enum Field { case units, brand, notes }
    @FocusState private var focus: Field?

    private struct Draft: Equatable { var units = "", type = InsulinType.bolus, brand = "", notes = "", when = Date.now }
    @State private var draft = Draft()
    @State private var initial: Draft?
    @State private var unitsSelection: TextSelection?
    @State private var brandTouched = false
    @State private var moreOpen = false
    @State private var touched = false
    @State private var formError: String?
    @State private var savedTick = 0
    @State private var errorTick = 0
    @State private var tick = 0

    private var editing: InsulinDose? { if case .edit(let d) = mode { d } else { nil } }

    var body: some View {
        NavigationStack {
            Form {
                let chips = editing == nil ? LogRules.recentDoseChips(store.doses) : []
                if !chips.isEmpty {
                    Section("Recent") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(chips, id: \.label) { c in
                                    ChipButton(c.label) { useChip(c.dose) }
                                        .accessibilityLabel("Fill \(Fmt.oneDecimal(c.dose.units)) units\(c.dose.brand.isEmpty ? "" : " \(c.dose.brand)"), \(c.dose.type.label)")
                                        .accessibilityHint("Fills the form. Check the units before saving.")
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .scrollClipDisabled()
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                Section("Units") {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        TextField("0", text: $draft.units, selection: $unitsSelection)
                            .bigNumberField()
                            .focused($focus, equals: .units)
                            .accessibilityLabel("Units")
                        Text("u").font(.title3).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
                        Stepper("Units", onIncrement: { step(0.5) }, onDecrement: { step(-0.5) })
                            .labelsHidden()
                            .accessibilityLabel("Adjust units")
                            .accessibilityValue("\(draft.units.isEmpty ? "0" : draft.units) units")
                    }
                    .frame(minHeight: 44)
                    if touched, let e = Validate.units(draft.units) { FieldMessage(e) }
                }
                .listRowBackground(Color.surfaceRaised)

                Section("Type") {
                    Picker("Type", selection: $draft.type) {
                        ForEach(InsulinType.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                }
                .listRowBackground(Color.surfaceRaised)

                Section("Brand") {
                    HStack {
                        TextField("e.g. Humalog", text: brandBinding)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($focus, equals: .brand)
                            .frame(minHeight: 44)
                        let brands = store.brands()
                        if !brands.isEmpty {
                            Menu {
                                ForEach(brands, id: \.self) { b in Button(b) { brandBinding.wrappedValue = b } }
                            } label: {
                                Image(systemName: "chevron.up.chevron.down").frame(minWidth: 44, minHeight: 44)
                            }
                            .accessibilityLabel("Choose a brand you've used")
                        }
                    }
                }
                .listRowBackground(Color.surfaceRaised)

                Section("When") { WhenField(date: $draft.when) }
                    .listRowBackground(Color.surfaceRaised)

                Section {
                    DisclosureGroup("More", isExpanded: $moreOpen) {
                        TextField("Timing, symptoms, activity, or anything worth remembering", text: $draft.notes, axis: .vertical)
                            .lineLimit(3...6)
                            .textInputAutocapitalization(.sentences)
                            .focused($focus, equals: .notes)
                            .onChange(of: draft.notes) { _, n in if n.count > 500 { draft.notes = String(n.prefix(500)) } }
                    }
                }
                .listRowBackground(Color.surfaceRaised)

                if let formError { Section { FieldMessage(formError) }.listRowBackground(Color.surfaceRaised) }
            }
            .logSheetChrome(editing == nil ? "Log insulin" : "Edit dose", save: editing == nil ? "Save dose" : "Update",
                            isDirty: initial.map { $0 != draft } ?? false,
                            canSave: !draft.units.trimmingCharacters(in: .whitespaces).isEmpty, onSave: save)
            .toolbar {
                if let d = editing {
                    ToolbarItem(placement: .primaryAction) {
                        EditEntryMenu(logAgain: { router.logAgain(.dose(d.id), store: store) }) {
                            store.delete(.dose(d.id)); dismiss()
                        }
                    }
                }
            }
            .keyboardBar(next: focus == .units ? { focus = .brand } : nil) { focus = nil }
            .onSubmit { if focus == .brand { focus = nil } }
            .onChange(of: focus) { old, _ in if old == .units { touched = true } }
            .onChange(of: draft.type) { _, t in
                if editing == nil, !brandTouched { draft.brand = LogRules.lastBrand(store.doses, type: t) }
            }
            .sensoryFeedback(.success, trigger: savedTick)
            .sensoryFeedback(.warning, trigger: errorTick)
            .sensoryFeedback(.selection, trigger: tick)
            .onAppear(perform: setUp)
            .task {
                guard editing == nil else { return }   // edit mode opens for review, keyboard down
                try? await Task.sleep(for: .milliseconds(150))
                focus = .units
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var brandBinding: Binding<String> {
        Binding(get: { draft.brand }, set: { draft.brand = String($0.prefix(60)); brandTouched = true })
    }

    private func setUp() {
        guard initial == nil else { return }
        switch mode {
        case .edit(let d):
            draft = Draft(units: Fmt.oneDecimal(d.units), type: d.type, brand: d.brand, notes: d.notes, when: d.loggedAt)
            moreOpen = true
        case .new(let p?):   // prefill: units/type/brand/notes, never the time
            draft = Draft(units: Fmt.oneDecimal(p.units), type: p.type, brand: p.brand, notes: p.notes)
            brandTouched = true
            moreOpen = !p.notes.isEmpty
        case .new(nil):
            draft.brand = LogRules.lastBrand(store.doses, type: .bolus)
        }
        initial = draft
    }

    private func step(_ d: Double) {
        draft.units = LogRules.stepUnits(draft.units, by: d)
        tick += 1
    }

    private func useChip(_ d: InsulinDose) {
        tick += 1
        draft.type = d.type
        draft.brand = d.brand
        brandTouched = true
        draft.units = Fmt.oneDecimal(d.units)
        focus = .units
        // Select the units so the amount gets checked (and is replaced by typing).
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            unitsSelection = TextSelection(range: draft.units.startIndex..<draft.units.endIndex)
        }
    }

    private func save() {
        touched = true
        guard Validate.units(draft.units) == nil, let units = Validate.number(draft.units) else { errorTick += 1; return }
        let untouchedNow = editing == nil && draft.when == initial?.when
        var d = editing ?? InsulinDose(units: units, loggedAt: .now)
        d.units = units
        d.type = draft.type
        d.brand = draft.brand.trimmingCharacters(in: .whitespacesAndNewlines)
        d.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        d.loggedAt = LogRules.resolveWhen(untouchedNow ? .now : draft.when)
        do {
            try store.save(d)
            savedTick += 1
            dismiss()
        } catch {
            formError = (error as? ValidationError)?.message ?? "Couldn't save this dose. Try again."
            errorTick += 1
        }
    }
}
