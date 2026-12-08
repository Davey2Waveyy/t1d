import SwiftUI
import UIKit

// Owner C. Pieces the three log sheets share (§1.3 keyboard, §1.5 sheet behaviour).

/// Inline message: icon + text, never colour alone. `.error` for validation, `.caution` for "check this".
struct FieldMessage: View {
    enum Kind { case error, caution, info }
    private let text: String, kind: Kind, symbol: String?
    init(_ text: String, kind: Kind = .error, symbol: String? = nil) { self.text = text; self.kind = kind; self.symbol = symbol }

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: symbol ?? (kind == .info ? "info.circle" : "exclamationmark.circle"))
        }
        .font(.footnote)
        .foregroundStyle(kind == .error ? Color.glucoseLow : kind == .caution ? Color.glucoseHigh : Color.textSecondary)
        .accessibilityElement(children: .combine)
    }
}

/// One centred value block (number + unit, tap anywhere on it to type) with step buttons balanced either side:
/// `steps: [1, 5]` → −5 −1 [ 12 g ] +1 +5; one step → − [ 2.5 u ] +. Selects all on focus so typing replaces.
struct AmountField<F: Hashable>: View {
    @Binding var text: String
    let placeholder: String, unit: String, label: String
    var steps: [Double] = []
    var spokenUnit = ""                       // singular, e.g. "gram" → "Add 5 grams"
    var onStep: (Double) -> Void = { _ in }
    let focus: FocusState<F?>.Binding
    let field: F

    @State private var selection: TextSelection?
    @State private var tick = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    private var focused: Bool { focus.wrappedValue == field }

    var body: some View {
        Group {
            if steps.isEmpty {
                value.frame(maxWidth: .infinity)
            } else if typeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    value
                    HStack { buttons(-1); Spacer(); buttons(1) }
                }
            } else {
                HStack(spacing: 6) { buttons(-1); Spacer(minLength: 4); value; Spacer(minLength: 4); buttons(1) }
            }
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: tick)
        .onChange(of: focused) { _, on in
            guard on else { return }
            // After the field becomes first responder, or the selection is dropped.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                selection = TextSelection(range: text.startIndex..<text.endIndex)
            }
        }
    }

    private var value: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            TextField(placeholder, text: $text, selection: $selection)
                .bigNumberField()
                .multilineTextAlignment(.center)
                .fixedSize()
                .focused(focus, equals: field)
                .accessibilityLabel(label)
            Text(unit).font(.title3).foregroundStyle(Color.textSecondary).accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .frame(minWidth: 104, minHeight: 52)
        .background(Color.surfaceOverlay, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(focused ? Color.ink : Color.borderDefault, lineWidth: focused ? 2 : 1))
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = field }
    }

    /// sign −1: the larger step first (−5 −1); +1: smaller first (+1 +5).
    private func buttons(_ sign: Double) -> some View {
        HStack(spacing: 6) {
            ForEach(sign < 0 ? steps.reversed() : steps, id: \.self) { d in stepButton(sign * d) }
        }
    }

    private func stepButton(_ d: Double) -> some View {
        let n = Fmt.oneDecimal(abs(d))
        let words = "\(n) \(spokenUnit)\(abs(d) == 1 ? "" : "s")"
        return Button {
            onStep(d)
            tick += 1
        } label: {
            Group {
                if steps.count == 1 { Image(systemName: d > 0 ? "plus" : "minus") }
                else { Text(d > 0 ? "+\(n)" : "\u{2212}\(n)") }
            }
            .font(.subheadline.weight(.semibold)).monospacedDigit()
            .foregroundStyle(Color.textPrimary)
            .frame(minWidth: 44, minHeight: 44)
            .background(Color.surfaceOverlay, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)   // hold to keep stepping
        .accessibilityLabel(d > 0 ? "Add \(words)" : "Subtract \(words)")
    }
}

extension View {
    /// Big decimal number field look (carbs, units, reading): String binding, decimal pad, no AutoFill bar.
    func bigNumberField() -> some View {
        font(.title2.weight(.semibold)).monospacedDigit()
            .keyboardType(.decimalPad)
            .textContentType(nil)
            .autocorrectionDisabled()
            .foregroundStyle(Color.textPrimary)
    }

    /// Keyboard toolbar: Spacer, Next (when there is a next field), Done. Number pads have no Return key.
    func keyboardBar(active: Bool, next: (() -> Void)?, done: @escaping () -> Void) -> some View {
        modifier(KeyboardBar(active: active, next: next, done: done))
    }

    /// Title, Cancel with the dirty guard, Save in the confirmation slot, dirty reporting to the router.
    func logSheetChrome(_ title: String, save saveTitle: String, isDirty: Bool, canSave: Bool,
                        onSave: @escaping () -> Void, onDiscard: @escaping () -> Void = {}) -> some View {
        modifier(LogSheetChrome(title: title, saveTitle: saveTitle, isDirty: isDirty, canSave: canSave, onSave: onSave, onDiscard: onDiscard))
    }
}

/// Built only while a field is focused AND the software keyboard is up: otherwise (focus kept after the keyboard
/// went away, or a hardware keyboard) the keyboard item floated as a capsule over the form.
private struct KeyboardBar: ViewModifier {
    let active: Bool, next: (() -> Void)?, done: () -> Void

    func body(content: Content) -> some View {
        content
            .toolbar {
                if active, SoftwareKeyboard.shared.isUp {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        if let next { Button("Next", action: next) }
                        Button("Done") {
                            done()
                            // Also closes fields owned by embedded views (the breakdown editor's add-food field).
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
    }
}

/// App-wide software keyboard visibility, observed from launch (BetaTraceApp.init): a sheet that focuses a field
/// as it appears gets the keyboard notification before its own views could subscribe, and lost the bar.
@MainActor @Observable final class SoftwareKeyboard {
    static let shared = SoftwareKeyboard()
    private(set) var isUp = false

    private init() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { n in
            let f = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
            // Hidden software keyboards park full height below the screen: measure the on-screen part. With a hardware
            // keyboard only the accessory bar (~60 pt) shows: treat that as no keyboard.
            // ponytail: 120 pt threshold; the smallest software keyboard is well above it.
            let screenH = (n.object as? UIScreen)?.bounds.height ?? f.maxY
            let up = screenH - f.minY > 120
            MainActor.assumeIsolated { SoftwareKeyboard.shared.isUp = up }
        }
        nc.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SoftwareKeyboard.shared.isUp = false }
        }
    }
}

private struct LogSheetChrome: ViewModifier {
    let title: String, saveTitle: String, isDirty: Bool, canSave: Bool
    let onSave: () -> Void, onDiscard: () -> Void
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(Color.surfaceBase)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if isDirty { confirmDiscard = true } else { close() } }
                        .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                            Button("Discard", role: .destructive) { close() }
                            Button("Keep editing", role: .cancel) {}
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveTitle, action: onSave).fontWeight(.semibold).disabled(!canSave)
                }
            }
            .interactiveDismissDisabled(isDirty)
            .onChange(of: isDirty, initial: true) { _, dirty in router.sheetIsDirty = dirty }
            .presentationDragIndicator(.visible)
    }

    private func close() { onDiscard(); dismiss() }
}

/// Edit-mode overflow menu: Log again (meals and doses) and Delete.
struct EditEntryMenu: View {
    let logAgain: (() -> Void)?
    let delete: () -> Void
    var body: some View {
        Menu {
            if let logAgain { Button("Log again", systemImage: "arrow.counterclockwise", action: logAgain) }
            Button("Delete", systemImage: "trash", role: .destructive, action: delete)
        } label: {
            Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("More actions")
    }
}
