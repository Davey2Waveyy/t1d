import SwiftUI
import UIKit

/// On-device coach chat (§4.9). Pushed from More; hides the tab bar so the composer owns the bottom edge.
struct CoachView: View {
    @Environment(AppStore.self) private var store
    @Environment(CoachEngine.self) private var coach
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft = ""
    @State private var streaming: String?            // nil = idle; "" = waiting for the first finished sentence
    @State private var failure: (text: String, newChat: Bool)?
    @State private var atBottom = true
    @State private var position = ScrollPosition(edge: .bottom)
    @FocusState private var composerFocused: Bool

    init() {}

    private var name: String { store.aiProfile.name }
    private var lastCoachId: String? { store.chat.last(where: { $0.role == .coach })?.id }

    var body: some View {
        Group {
            if coach.status == .checking {
                skeleton
            } else if !coach.isReady(store.aiProfile) {
                notReady
            } else {
                chat
            }
        }
        .background(Color.surfaceBase)
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            // navigationSubtitle drops Image interpolation, so the lock needs the subtitle toolbar slot.
            ToolbarItem(placement: .subtitle) {
                Label("On-device · private", systemImage: "lock.fill")
                    .labelStyle(.titleAndIcon).font(.footnote).foregroundStyle(Color.textMuted)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("New chat", systemImage: "square.and.pencil", action: newChat)
                    .disabled(store.chat.isEmpty || streaming != nil)
            }
        }
        .task { if coach.status == .checking { coach.refreshStatus() } }
        .onDisappear { coach.cancel() }
    }

    // MARK: States

    private var notReady: some View {
        ContentUnavailableView {
            Label(store.aiProfile.enabled ? "\(name) isn’t available" : "\(name) is turned off", systemImage: "text.bubble")
        } description: {
            Text(store.aiProfile.enabled
                 ? (CoachPrompts.statusFix[coach.status] ?? "Apple Intelligence isn’t available on this iPhone.")
                 : "Turn on the AI coach in Settings.")
        } actions: {
            Button("Open AI settings") { router.morePath.append(.coachSettings) }
                .buttonStyle(.borderedProminent).tint(.ink).foregroundStyle(Color.onInk)
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            disclaimer
            bubble(ChatMessage(role: .user, text: "What patterns do you see this week?", at: .now))
            bubble(ChatMessage(role: .coach, text: "Around 7pm you went low on 3 of the last 7 days, usually about 2 hours after dinner.", at: .now))
            Spacer()
        }
        .padding(16)
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }

    // MARK: Chat

    private var chat: some View {
        ScrollView {
            // ponytail: plain VStack (chat is capped at 60 messages); LazyVStack's size estimate left
            // contentSize ~300 pt too tall after a reply, so "Jump to latest" stuck on short chats.
            VStack(alignment: .leading, spacing: 12) {
                disclaimer
                ForEach(store.chat) { m in
                    bubble(m).contextMenu { menu(for: m) }
                }
                if let streaming { streamingBubble(streaming) }
                if store.chat.isEmpty && streaming == nil { starters }
                if let failure { errorRow(failure) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: Bool.self) { g in
            // containerSize already excludes the insets, so the bottom inset must not be taken off twice.
            g.contentOffset.y + g.contentInsets.top + g.containerSize.height >= g.contentSize.height - 40
        } action: { _, bottom in atBottom = bottom }
        .onChange(of: streaming) { if atBottom { scrollToBottom() } }
        // safeAreaBar (not an overlay) so neither the composer nor Jump to latest ever covers reply text;
        // the hard edge effect stops text showing through the glass.
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 4) {
                if !atBottom {
                    Button { scrollToBottom() } label: {
                        Label("Jump to latest", systemImage: "arrow.down")
                            .font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
                composer
            }
            .animation(reduceMotion ? nil : .snappy, value: atBottom)
        }
        .scrollEdgeEffectStyle(.hard, for: .bottom)
    }

    private var disclaimer: some View {
        Text("\(name) spots patterns in your logs. It isn’t medical advice and won’t suggest insulin doses.")
            .font(.footnote).foregroundStyle(Color.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bubble(_ m: ChatMessage) -> some View {
        let user = m.role == .user
        let stopped = m.stopped ? Text(m.text.isEmpty ? "Stopped" : " · Stopped").foregroundStyle(Color.textMuted) : Text("")
        let body = user ? AttributedString(m.text) : CoachPrompts.markdown(m.text)
        return HStack {
            if user { Spacer(minLength: 48) }
            Text("\(Text(body))\(stopped)")
                .font(.body).foregroundStyle(Color.textPrimary)
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(user ? Color.surfaceOverlay : Color.surfaceRaised, in: .rect(cornerRadius: 18))
                .overlay { if !user { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.borderSubtle) } }
                .accessibilityLabel("\(user ? "You" : name): \(String(body.characters))\(m.stopped ? ", stopped" : "")")
            if !user { Spacer(minLength: 48) }
        }
    }

    @ViewBuilder private func menu(for m: ChatMessage) -> some View {
        if !m.text.isEmpty {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text }
            ShareLink(item: m.text) { Label("Share", systemImage: "square.and.arrow.up") }
        }
        if m.role == .coach, m.id == lastCoachId, streaming == nil {
            Button("Regenerate", systemImage: "arrow.clockwise") { regenerate() }
        }
    }

    private func streamingBubble(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if text.isEmpty {
                    Text("Looking through your logs for patterns to share.").redacted(reason: .placeholder)
                } else {
                    Text(CoachPrompts.markdown(text)).textSelection(.enabled)
                }
            }
            .font(.body).foregroundStyle(Color.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.surfaceRaised, in: .rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.borderSubtle) }
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Writing…").font(.footnote).foregroundStyle(Color.textMuted)
            }
        }
        .padding(.trailing, 48)
        // The reply is announced once when it finishes; per-sentence updates stay silent.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) is writing a reply")
    }

    private var starters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(CoachPrompts.starters, id: \.self) { s in
                ChipButton(s) { send(s) }
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggested questions")
    }

    private func errorRow(_ f: (text: String, newChat: Bool)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.glucoseLow).accessibilityHidden(true)
            Text(f.text).font(.footnote).foregroundStyle(Color.textSecondary)
            Spacer(minLength: 0)
            if f.newChat {
                Button("New chat", action: newChat).font(.footnote.weight(.semibold)).frame(minHeight: 44)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask \(name)…", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .submitLabel(.send)
                .textInputAutocapitalization(.sentences)
                .focused($composerFocused)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .frame(minHeight: 44)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
                .accessibilityLabel("Message \(name)")
                .onSubmit { send(draft) }
                .onChange(of: draft) { old, new in
                    // A vertical TextField inserts a newline on Return instead of submitting: treat that as Send.
                    if new == old + "\n" { draft = old; send(old) }
                    else if new.count > CoachPrompts.messageChars { draft = String(new.prefix(CoachPrompts.messageChars)) }
                }
            if streaming != nil {
                Button { coach.cancel() } label: {
                    Image(systemName: "stop.circle.fill").font(.system(size: 34)).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Stop")
            } else {
                Button { send(draft) } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 34)).frame(width: 44, height: 44)
                }
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send")
            }
        }
        .tint(.ink)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    // MARK: Actions

    private func scrollToBottom() {
        withAnimation(reduceMotion ? nil : .snappy) { position.scrollTo(edge: .bottom) }
    }

    private func send(_ raw: String) {
        let text = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CoachPrompts.messageChars))
        guard !text.isEmpty, streaming == nil else { return }
        let history = store.chat
        append(ChatMessage(role: .user, text: text, at: .now))
        draft = ""
        run(text, history: history)
    }

    /// Drops the last coach reply and asks the same question again.
    private func regenerate() {
        guard streaming == nil, let c = store.chat.lastIndex(where: { $0.role == .coach }),
              let u = store.chat[..<c].lastIndex(where: { $0.role == .user }) else { return }
        let question = store.chat[u].text
        store.chat = Array(store.chat[...u])
        run(question, history: Array(store.chat[..<u]))
    }

    private func run(_ text: String, history: [ChatMessage]) {
        failure = nil
        streaming = ""
        scrollToBottom()
        Task {
            do {
                let r = try await coach.reply(to: text, history: history, store: store) { streaming = $0 }
                finish(ChatMessage(role: .coach, text: r.text, at: .now, blocked: r.blocked))
            } catch let e as CoachError {
                switch e {
                case .cancelled: finish(ChatMessage(role: .coach, text: streaming ?? "", at: .now, stopped: true))
                case .guardrail, .refused: finish(ChatMessage(role: .coach, text: "I can’t help with that one.", at: .now))
                case .busy: failure = ("\(name) is busy — try again in a moment.", false)
                case .unavailable:
                    coach.refreshStatus()
                    failure = ("Apple Intelligence isn’t available right now. Check AI coach in Settings.", false)
                case .contextFull: failure = ("This chat got too long. Start a new chat.", true)
                case .failed: failure = ("Something went wrong. Try again.", false)
                }
                if failure != nil { AccessibilityNotification.Announcement(failure!.text).post() }
            } catch {
                failure = ("Something went wrong. Try again.", false)
            }
            streaming = nil
        }
    }

    private func append(_ m: ChatMessage) {
        store.chat = Array((store.chat + [m]).suffix(CoachPrompts.maxMessages))
    }

    private func finish(_ m: ChatMessage) {
        append(m)
        // Every final reply (blocked, stopped, refused too) is announced once, never mid-stream.
        AccessibilityNotification.Announcement(m.stopped ? (m.text.isEmpty ? "Stopped" : "\(m.text) Stopped") : m.text).post()
    }

    private func newChat() {
        coach.cancel()
        store.chat = []
        failure = nil
        composerFocused = true
    }
}

#if DEBUG
#Preview {
    NavigationStack { CoachView() }
        .environment(AppStore.preview())
        .environment(Router.shared)
        .environment(CoachEngine())
}
#endif
