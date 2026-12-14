import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0
    @AppStorage("weeklyReminder") private var weeklyReminder = false

    var body: some View {
        VStack {
            TabView(selection: $page) {
                pageView(symbol: "chart.line.uptrend.xyaxis",
                         title: "Senin enflasyonun TÜİK'ten farklı",
                         text: "Herkesin sepeti farklı. Aldığın ürünlerin gerçek fiyatlarıyla kendi enflasyonunu gör.")
                    .tag(0)
                pageView(symbol: "doc.viewfinder",
                         title: "Fişi çek, ürünleri onayla",
                         text: "Fiş telefonunda okunur, internet gerekmez. Ürünleri bir kez eşleştir, uygulama sonra hatırlar.")
                    .tag(1)
                pageView(symbol: "lock.shield",
                         title: "Verilerin sende",
                         text: "Sunucu yok, hesap yok. Tüm fişlerin yalnızca bu cihazda saklanır.")
                    .tag(2)
                pageView(symbol: "square.grid.2x2.fill",
                         title: "Harcamalarını da yönet",
                         text: "Bütçe limiti koy, Kısayollar'dan \"Harcama ekle\" ile saniyede kayıt gir, Araçlar'da yıl özeti, maaşının alım gücü ve kira artışını hesapla.")
                    .tag(3)
                VStack(spacing: 20) {
                    Spacer()
                    Image(systemName: "bell.badge")
                        .font(.system(size: 64))
                        .foregroundStyle(Theme.personal)
                    Text("Alışkanlık önemli").font(.title.bold())
                    Text("Enflasyonun düzenli eklediğin fişlerle doğru hesaplanır. Haftada bir hatırlatalım mı?")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                    Button("Hatırlatmayı aç") {
                        Task {
                            weeklyReminder = await ReminderService.scheduleWeekly()
                            onFinish()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Spacer()
                }
                .padding(32)
                .tag(4)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button(page < 4 ? "Devam" : "Şimdilik geç") {
                if page < 4 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .padding(.bottom, 24)
        }
    }

    private func pageView(symbol: String, title: String, text: String) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 72))
                .foregroundStyle(Theme.personal)
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(32)
    }
}
