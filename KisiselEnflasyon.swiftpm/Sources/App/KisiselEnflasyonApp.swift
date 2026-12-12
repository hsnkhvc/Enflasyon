import SwiftUI

@main
struct KisiselEnflasyonApp: App {
    @State private var store = DataStore()
    @State private var premium = PremiumStore()
    @AppStorage("onboardingDone") private var onboardingDone = false

    var body: some Scene {
        WindowGroup {
            Group {
                if onboardingDone {
                    RootView()
                } else {
                    OnboardingView { onboardingDone = true }
                }
            }
            .environment(store)
            .environment(premium)
            .task {
                await premium.start()
                await store.refreshCPIIfNeeded()
            }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Özet", systemImage: "chart.line.uptrend.xyaxis") }
            ReceiptsView()
                .tabItem { Label("Fişler", systemImage: "doc.text") }
            ProductsView()
                .tabItem { Label("Ürünler", systemImage: "cart") }
            ReportsView()
                .tabItem { Label("Raporlar", systemImage: "chart.bar.doc.horizontal") }
            SettingsView()
                .tabItem { Label("Ayarlar", systemImage: "gearshape") }
        }
    }
}
