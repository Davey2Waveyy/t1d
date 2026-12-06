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
    func keyboardBar(next: (() -> Void)?, done: @escaping () -> Void) -> some View {
        toolbar {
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

    /// Title, Cancel with the dirty guard, Save in the confirmation slot, dirty reporting to the router.
    func logSheetChrome(_ title: String, save saveTitle: String, isDirty: Bool, canSave: Bool,
                        onSave: @escaping () -> Void, onDiscard: @escaping () -> Void = {}) -> some View {
        modifier(LogSheetChrome(title: title, saveTitle: saveTitle, isDirty: isDirty, canSave: canSave, onSave: onSave, onDiscard: onDiscard))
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
