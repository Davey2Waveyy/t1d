import SwiftUI

/// Launch sequence (§4.0): load → migration → reconcileWidgetLogin → safety notice → tabs, then drain pendingURL.
struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(CoachEngine.self) private var coach
    @Environment(\.scenePhase) private var scenePhase
    @State private var launch = Launch.loading
    @State private var migration = CapacitorMigration()

    private enum Launch: Equatable { case loading, migrating, failed(String), ready }
    private var launched: Bool { launch == .ready }

    var body: some View {
        @Bindable var router = router
        Group {
            switch launch {
            case .ready: tabs
            case .loading: Color.surfaceBase.ignoresSafeArea()
            case .migrating: migratingView
            case .failed(let why): failedView(why)
            }
        }
        .tint(.ink)
        .preferredColorScheme(store.settings.appearance == .system ? nil : store.settings.appearance == .dark ? .dark : .light)
        .undoToast(store, active: router.sheet == nil)
        .fullScreenCover(isPresented: .constant(launched && !store.hasSeenSafetyNotice)) {
            SafetyNoticeView { store.hasSeenSafetyNotice = true }
        }
        .task {
            await store.load()
            await migrate()
        }
        .onOpenURL { url in
            guard let link = DeepLink.parse(url) else { return }
            if ready { router.open(link, store: store) } else { router.pendingURL = url }
        }
        .onChange(of: router.pendingURL) { drainPending() }
        .onChange(of: ready) { drainPending() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.startForegroundSync(); coach.refreshStatus() }
            if phase == .background { store.stopForegroundSync() }
        }
    }

    private var ready: Bool { launched && store.hasSeenSafetyNotice }

    /// §3.6.2. Runs unless notNeeded; on failure the user can retry or continue (the flag stays unset, so the next launch retries).
    private func migrate() async {
        guard CapacitorMigration.isNeeded(store) else { return finishLaunch() }
        launch = .migrating
        switch await migration.run(into: store) {
        case .failed(let why): launch = .failed(why)
        case .done, .notNeeded: finishLaunch()
        }
    }

    private func finishLaunch() {
        // Only once migration has finished (§3.5). After "Continue without them" the store has no connection yet,
        // so the rule would wipe the widget's Keychain login that the next launch's retry reuses.
        if !CapacitorMigration.isNeeded(store) { store.reconcileWidgetLogin() }
        launch = .ready
        if scenePhase == .active { store.startForegroundSync() }   // first sync now that the connection is loaded
    }

    private var migratingView: some View {
        ZStack {
            Color.surfaceBase.ignoresSafeArea()
            MigrationWebView(webView: migration.webView)
                .frame(width: 1, height: 1).opacity(0.01).allowsHitTesting(false).accessibilityHidden(true)
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text("Moving your logs…").font(.headline).foregroundStyle(Color.textPrimary)
                Text("This only happens once.").font(.subheadline).foregroundStyle(Color.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func failedView(_ why: String) -> some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(Color.glucoseHigh).accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Couldn't move your old logs").font(.title2.bold()).foregroundStyle(Color.textPrimary).accessibilityAddTraits(.isHeader)
                Text("They're still safe on this iPhone.").font(.body).foregroundStyle(Color.textSecondary)
                Text(why).font(.footnote).foregroundStyle(Color.textMuted)
            }
            .multilineTextAlignment(.center)
            Spacer()
            VStack(spacing: 12) {
                Button { Task { await migrate() } } label: {
                    Text("Try again").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent).tint(.ink).foregroundStyle(Color.onInk)
                Button { finishLaunch() } label: {
                    Text("Continue without them").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.bordered).tint(.ink)
                Text("BetaTrace will try again next time it opens. Nothing you log in the meantime is overwritten.")
                    .font(.footnote).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surfaceBase)
    }

    private func drainPending() {
        guard ready, let url = router.pendingURL else { return }
        router.pendingURL = nil
        if let link = DeepLink.parse(url) { router.open(link, store: store) }
    }

    private var tabs: some View {
        @Bindable var router = router
        return TabView(selection: $router.tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) { NavigationStack { HomeView() } }
            Tab("Glucose", systemImage: "waveform.path.ecg", value: AppTab.glucose) { NavigationStack { GlucoseView() } }
            Tab("Meals", systemImage: "fork.knife", value: AppTab.meals) { NavigationStack { MealsView() } }
            Tab("More", systemImage: "ellipsis", value: AppTab.more) {
                NavigationStack(path: $router.morePath) {
                    MoreView().navigationDestination(for: MorePage.self) { page in
                        switch page {
                        case .insulin: InsulinHistoryView()
                        case .settings: SettingsView()
                        case .coach: CoachView()
                        case .coachSettings: CoachSettingsView()
                        }
                    }
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .logAccessory(hidden: router.tab == .more && router.morePath.last == .coach)
        .sheet(item: $router.sheet) { route in sheet(route).undoToast(store) }
        .background(Color.surfaceBase)
    }

    @ViewBuilder private func sheet(_ route: SheetRoute) -> some View {
        switch route {
        case .newMeal(let prefill, let photoFirst): MealLogSheet(mode: .new(prefill: prefill, photoFirst: photoFirst))
        case .editMeal(let id): if let m = store.meal(id) { MealLogSheet(mode: .edit(m)) } else { MissingEntry() }
        case .newInsulin(let prefill): InsulinLogSheet(mode: .new(prefill: prefill))
        case .editInsulin(let id): if let d = store.dose(id) { InsulinLogSheet(mode: .edit(d)) } else { MissingEntry() }
        case .newGlucose: GlucoseLogSheet(mode: .new)
        case .editGlucose(let id): if let r = store.reading(id) { GlucoseLogSheet(mode: .edit(r)) } else { MissingEntry() }
        case .dexcomConnect(let reconnect): DexcomConnectSheet(reconnect: reconnect)
        }
    }
}

/// Edit route whose entry vanished: dismiss and say so.
private struct MissingEntry: View {
    @Environment(AppStore.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        Color.surfaceBase.task {
            router.sheet = nil
            store.toast = Toast(message: "That entry no longer exists")
        }
    }
}

private extension View {
    /// The coach hides the tab bar so its composer owns the bottom edge; the Log accessory must go too.
    // ponytail: on 26.0 the accessory stays visible in the coach (isEnabled: is 26.1+); drop the branch when the target moves.
    @ViewBuilder func logAccessory(hidden: Bool) -> some View {
        if #available(iOS 26.1, *) {
            tabViewBottomAccessory(isEnabled: !hidden) { LogAccessory() }
        } else {
            tabViewBottomAccessory { LogAccessory() }
        }
    }
}

/// §1.2: three buttons when expanded; one "Log" menu when the tab bar is minimised.
private struct LogAccessory: View {
    @Environment(Router.self) private var router
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @State private var tick = 0

    var body: some View {
        Group {
            if placement == .inline {
                Menu {
                    item("Meal", "fork.knife", .newMeal())
                    item("Meal photo", "camera", .newMeal(photoFirst: true))
                    item("Insulin", "syringe", .newInsulin())
                    item("Glucose", "drop", .newGlucose)
                } label: {
                    Label("Log", systemImage: "plus.circle.fill").frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                HStack(spacing: 0) {
                    item("Meal", "fork.knife", .newMeal(), a11y: "Log meal")
                        .contextMenu { item("Meal photo", "camera", .newMeal(photoFirst: true)) }
                    item("Insulin", "syringe", .newInsulin(), a11y: "Log insulin")
                    item("Glucose", "drop", .newGlucose, a11y: "Log glucose")
                }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: tick)
    }

    private func item(_ title: String, _ symbol: String, _ route: SheetRoute, a11y: String? = nil) -> some View {
        Button {
            tick += 1
            router.sheet = route
        } label: {
            Label(title, systemImage: symbol).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityLabel(a11y ?? "Log \(title.lowercased())")
    }
}
