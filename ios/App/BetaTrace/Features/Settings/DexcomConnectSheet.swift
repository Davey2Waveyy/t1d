import SwiftUI

/// Connect / reconnect Dexcom Share (§4.8). Reconnect mode is fixed when the sheet opens and asks for the password only.
struct DexcomConnectSheet: View {
    let reconnect: Bool
    init(reconnect: Bool) { self.reconnect = reconnect }

    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var account = ""
    @State private var password = ""
    @State private var region = "ous"
    @State private var remember = true
    @State private var showPassword = false
    @State private var signedInAs: String?          // set once on open in reconnect mode
    @State private var busy = false
    @State private var error: String?
    @State private var failures = 0
    @State private var succeeded = false
    @FocusState private var focus: Field?

    private enum Field { case account, password }

    private var canConnect: Bool {
        !busy && !password.isEmpty && !account.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    promise("drop", "Reads glucose only")
                    promise("lock", "Your login goes straight to Dexcom")
                    promise("xmark.circle", "Disconnect any time")
                }
                .listRowBackground(Color.surfaceRaised)

                Section {
                    if let signedInAs {
                        LabeledContent("Signed in as", value: signedInAs)
                    } else {
                        TextField("Username", text: $account)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .focused($focus, equals: .account)
                            .onSubmit { focus = .password }
                    }
                    HStack {
                        Group {
                            if showPassword { TextField("Password", text: $password) } else { SecureField("Password", text: $password) }
                        }
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($focus, equals: .password)
                        .onSubmit { if canConnect { connect() } }
                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye").foregroundStyle(Color.textSecondary)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showPassword ? "Hide password" : "Show password")
                    }
                    if signedInAs == nil {
                        Picker("Region", selection: $region) {
                            Text("Outside the US (incl. Canada)").tag("ous")
                            Text("United States").tag("us")
                            Text("Japan").tag("jp")
                        }
                    }
                } footer: {
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.glucoseLow)
                    }
                }
                .listRowBackground(Color.surfaceRaised)

                Section {
                    Toggle("Stay signed in", isOn: $remember)
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Kept in the iPhone Keychain on this device only. Home Screen widgets use this login.")
                        Text("Needs Dexcom Share turned on. Unofficial. Keep relying on Dexcom alerts.")
                    }
                }
                .listRowBackground(Color.surfaceRaised)
            }
            .scrollContentBackground(.hidden)
            .background(Color.surfaceBase)
            .scrollDismissesKeyboard(.interactively)
            .disabled(busy)
            .navigationTitle(signedInAs == nil ? "Connect Dexcom" : "Sign in again")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView().accessibilityLabel("Connecting") } else { Button("Connect") { connect() }.disabled(!canConnect) }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    if focus == .account { Button("Next") { focus = .password } }
                    Button("Done") { focus = nil }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(busy)
        .sensoryFeedback(.success, trigger: succeeded)
        .sensoryFeedback(.warning, trigger: failures)
        .onAppear {
            guard signedInAs == nil, account.isEmpty, let c = store.dexcom else { return }
            account = c.accountName
            region = c.region
            if reconnect { signedInAs = c.accountName; remember = c.remember }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            focus = signedInAs == nil && account.isEmpty ? .account : .password
        }
        .onChange(of: password.isEmpty) { _, empty in router.sheetIsDirty = !empty }
    }

    private func promise(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).foregroundStyle(Color.textPrimary) } icon: { Image(systemName: symbol).foregroundStyle(Color.glucoseNormal) }
    }

    private func connect() {
        guard canConnect else { return }
        focus = nil
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await store.connectDexcom(account: account.trimmingCharacters(in: .whitespaces), password: password, region: region, remember: remember)
                succeeded = true
                password = ""
                dismiss()
                store.toast = Toast(message: "Dexcom connected")
            } catch let e as DexcomError {
                error = DexcomText.explain(e.code)
                failures += 1
            } catch {
                self.error = DexcomText.explain("Network")
                failures += 1
            }
        }
    }
}
