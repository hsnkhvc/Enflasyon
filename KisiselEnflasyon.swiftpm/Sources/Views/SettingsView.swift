import SwiftUI

struct SettingsView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @AppStorage("weeklyReminder") private var weeklyReminder = false
    @State private var showPaywall = false
    @State private var confirmDeleteAll = false
    @State private var reminderError = false

    var body: some View {
        @Bindable var premium = premium
        NavigationStack {
            Form {
                Section("Abonelik") {
                    if premium.isPremium {
                        Label("Premium etkin", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else {
                        Button { showPaywall = true } label: {
                            Label("Premium'a geç", systemImage: "star.fill")
                        }
                    }
                    Button("Satın almaları geri yükle") { Task { await premium.restore() } }
                    #if DEBUG
                    Toggle("Geliştirici: Premium'u aç", isOn: $premium.developerUnlock)
                    #endif
                }

                Section {
                    Toggle("Haftalık fiş hatırlatması", isOn: $weeklyReminder)
                        .onChange(of: weeklyReminder) { _, on in
                            Task {
                                if on {
                                    let ok = await ReminderService.scheduleWeekly()
                                    if !ok {
                                        weeklyReminder = false
                                        reminderError = true
                                    }
                                } else {
                                    ReminderService.cancel()
                                }
                            }
                        }
                } header: {
                    Text("Hatırlatma")
                } footer: {
                    Text(reminderError ? "Bildirim izni verilmedi. Ayarlar uygulamasından açabilirsin." : "Her pazar 18:00'de fişlerini eklemeni hatırlatır.")
                }

                Section {
                    LabeledContent("Son TÜFE verisi", value: store.cpiSeries.latest.map { "\($0.month.longLabel): \(Fmt.percent($0.annualGeneral / 100, digits: 2))" } ?? "—")
                    if let updated = store.cpiUpdatedAt {
                        LabeledContent("Güncellendi", value: Fmt.date(updated))
                    }
                    Button {
                        Task { await store.refreshCPI() }
                    } label: {
                        HStack {
                            Text("TÜFE verisini güncelle")
                            if store.isRefreshingCPI { Spacer(); ProgressView() }
                        }
                    }
                    if let error = store.cpiError {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("TÜFE")
                } footer: {
                    Text("Kaynak: TÜİK / TCMB. Veri ayda bir güncellenir.")
                }

                Section("Veriler") {
                    LabeledContent("Fiş", value: "\(store.receipts.count)")
                    LabeledContent("Ürün", value: "\(store.products.count)")
                    Button("Örnek veri yükle") { store.loadSampleData() }
                    Button("Tüm verileri sil", role: .destructive) { confirmDeleteAll = true }
                }

                Section("Hakkında") {
                    NavigationLink("Hesaplama yöntemi") { MethodologyView() }
                    NavigationLink("Gizlilik") { PrivacyView() }
                    LabeledContent("Sürüm", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
            }
            .navigationTitle("Ayarlar")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .confirmationDialog("Tüm fişler ve ürünler silinsin mi? Bu işlem geri alınamaz.",
                                isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Hepsini sil", role: .destructive) { store.deleteAllData() }
            }
        }
    }
}

struct MethodologyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Kişisel enflasyon nasıl hesaplanır?").font(.title2.bold())
                Text("Her ürünün birim fiyatındaki değişim, o ürünün senin harcamandaki payıyla ağırlıklandırılır (Laspeyres tipi endeks). TÜİK de aynı mantığı kullanır; fark, sepetin sana ait olmasıdır.")
                Text("π = Σ wᵢ · (pᵢ,ₜ / pᵢ,₀ − 1),   wᵢ = hᵢ / Σ hⱼ")
                    .font(.body.monospaced())
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                bullet("Birim fiyat", "Fiyat TL/kg, TL/L veya TL/adet olarak hesaplanır. 1 kg'lık paket 900 g'a düşüp fiyat aynı kalırsa bu da zam olarak görünür (gizli zam).")
                bullet("Zincirleme endeks", "Sepet her ay güncellenir; aylık oranlar çarpılarak yıllık orana çevrilir. Böylece yeni aldığın ürünler de hesaba girer.")
                bullet("Ağırlıklar", "Her ürünün ağırlığı son 12 aydaki harcamandaki payıdır.")
                bullet("Eksik veri", "Bir ay almadığın ürünün fiyatı aynı kategorideki ürünlerin ortalama değişimiyle tahmin edilir. 6 aydır alınmayan ürün sepetten çıkar.")
                bullet("Az veri", "12 aydan kısa geçmişte son 3 ayın değişimi yıllığa çevrilir ve bunun bir tahmin olduğu yazılır.")
                bullet("Karşılaştırma", "Aynı dönemin TÜFE oranı TÜİK/TCMB verisinden alınır.")
            }
            .padding()
        }
        .navigationTitle("Yöntem")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bullet(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(text).foregroundStyle(.secondary)
        }
    }
}

struct PrivacyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Verilerin telefonunda kalır").font(.title2.bold())
                Text("Fiş fotoğrafları ve okunan metinler yalnızca bu cihazda işlenir ve saklanır. Uygulamanın bir sunucusu yoktur; hesap oluşturman gerekmez.")
                Text("İnternete yalnızca ayda bir yayımlanan TÜFE oranlarını indirmek ve App Store abonelik işlemleri için bağlanılır. Bu isteklerde senin verilerin gönderilmez.")
                Text("Uygulamayı sildiğinde tüm veriler silinir. Ayarlar > Tüm verileri sil ile istediğin an temizleyebilirsin.")
            }
            .padding()
        }
        .navigationTitle("Gizlilik")
        .navigationBarTitleDisplayMode(.inline)
    }
}
