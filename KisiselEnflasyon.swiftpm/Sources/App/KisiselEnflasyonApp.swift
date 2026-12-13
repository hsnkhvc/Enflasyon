import SwiftUI

@main
struct KisiselEnflasyonApp: App {
    @State private var store = DataStore.shared
    @State private var premium = PremiumStore()
    @State private var lock = AppLock()
    @AppStorage("onboardingDone") private var onboardingDone = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if onboardingDone {
                    RootView()
                } else {
                    OnboardingView { onboardingDone = true }
                }
            }
            .overlay {
                if lock.isLocked { LockView() }
            }
            .environment(store)
            .environment(premium)
            .environment(lock)
            .task {
                #if DEBUG
                // Simülatör testleri için: -sampleData YES ile örnek veri yüklenir.
                if UserDefaults.standard.bool(forKey: "sampleData"), store.receipts.isEmpty {
                    let months = UserDefaults.standard.integer(forKey: "sampleMonths")
                    store.loadSampleData(months: months > 0 ? months : 14)
                }
                #endif
                await premium.start()
                await store.refreshCPIIfNeeded()
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .background:
                    lock.lockIfNeeded()
                case .active:
                    store.generateRecurring()
                    store.scheduleCardReminders()
                    if lock.isLocked { Task { await lock.unlock() } }
                default:
                    break
                }
            }
        }
    }
}

enum AppTab: Hashable {
    case summary, transactions, add, inflation, settings
}

/// Özet | İşlemler | ➕ | Enflasyonum | Ayarlar
struct RootView: View {
    @Environment(DataStore.self) private var store
    @State private var tab: AppTab = RootView.initialTab
    @State private var showAdd = false

    /// Simülatör testleri için: -tab inflation|transactions|settings
    private static var initialTab: AppTab {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "tab") {
        case "inflation": return .inflation
        case "transactions": return .transactions
        case "settings": return .settings
        default: return .summary
        }
        #else
        return .summary
        #endif
    }

    var body: some View {
        TabView(selection: Binding(get: { tab }, set: { newValue in
            // Ortadaki + bir sekme değil: işlem ekleme sayfasını açar.
            if newValue == .add { showAdd = true } else { tab = newValue }
        })) {
            SummaryView(openInflation: { tab = .inflation }, onAdd: { showAdd = true })
                .tag(AppTab.summary)
                .tabItem { Label("Özet", systemImage: "chart.pie") }
            TransactionListView()
                .tag(AppTab.transactions)
                .tabItem { Label("İşlemler", systemImage: "list.bullet") }
            Color.clear
                .tag(AppTab.add)
                .tabItem { Label("Ekle", systemImage: "plus.circle.fill") }
            HomeView()
                .tag(AppTab.inflation)
                .tabItem { Label("Enflasyonum", systemImage: "chart.line.uptrend.xyaxis") }
            SettingsView()
                .tag(AppTab.settings)
                .tabItem { Label("Ayarlar", systemImage: "gearshape") }
        }
        .sheet(isPresented: $showAdd) { AddTransactionView() }
        .alert(store.notice?.title ?? "", isPresented: Binding(get: { store.notice != nil },
                                                              set: { if !$0 { store.dismissNotice() } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(store.notice?.message ?? "")
        }
    }
}

struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThickMaterial).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Theme.personal)
                Text("Kişisel Enflasyon kilitli").font(.title3.bold())
                Button {
                    Task { await lock.unlock() }
                } label: {
                    Label("\(AppLock.methodName) ile aç", systemImage: "faceid")
                }
                .buttonStyle(.borderedProminent)
                .disabled(lock.isAuthenticating)
                if let error = lock.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
            .padding()
        }
    }
}
