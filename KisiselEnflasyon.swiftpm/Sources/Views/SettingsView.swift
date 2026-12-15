import SwiftUI

struct SettingsView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @Environment(AppLock.self) private var lock
    @AppStorage("weeklyReminder") private var weeklyReminder = false
    @AppStorage("monthlyReminder") private var monthlyReminder = false
    @State private var showIntro = false
    @AppStorage(CardReminderService.enabledKey) private var cardReminders = false
    @State private var showPaywall = false
    @State private var confirmDeleteAll = false
    @State private var showDeleted = false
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

                Section("Gider takibi") {
                    NavigationLink { BudgetsView() } label: { Label("Bütçe limitleri", systemImage: "target") }
                    NavigationLink { CategoriesView() } label: { Label("Kategoriler", systemImage: "tag") }
                    NavigationLink { CardsView() } label: { Label("Kartlar", systemImage: "creditcard") }
                    NavigationLink { RecurringRulesView() } label: { Label("Tekrarlayan işlemler", systemImage: "repeat") }
                }

                Section {
                    Toggle("\(AppLock.methodName) kilidi", isOn: Binding(get: { lock.isEnabled }, set: { on in
                        Task { await lock.setEnabled(on) }
                    }))
                    .disabled(!AppLock.isAvailable)
                    if let error = lock.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("Güvenlik")
                } footer: {
                    Text(AppLock.isAvailable ? "Uygulama arka plana geçince kilitlenir." : "Bu cihazda Face ID veya şifre ayarlı değil.")
                }

                Section {
                    LabeledContent("iCloud senkronizasyonu", value: "Yakında")
                } footer: {
                    Text("Şimdilik veriler yalnızca bu cihazda saklanır ve iPhone yedeğinle birlikte yedeklenir. Başka cihaza taşımak için “Dışa aktar ve yedekle” bölümünü kullanabilirsin. Cihazlar arası senkronizasyon yakında geliyor.")
                }

                Section {
                    Toggle("Kart son ödeme hatırlatmaları", isOn: $cardReminders)
                        .onChange(of: cardReminders) { _, on in
                            Task {
                                if on, !(await CardReminderService.requestAuthorization()) {
                                    cardReminders = false
                                    reminderError = true
                                }
                                store.scheduleCardReminders()
                            }
                        }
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
                    Toggle("Aylık özet hatırlatması", isOn: $monthlyReminder)
                        .onChange(of: monthlyReminder) { _, on in
                            Task {
                                if on {
                                    let ok = await ReminderService.scheduleMonthly()
                                    if !ok {
                                        monthlyReminder = false
                                        reminderError = true
                                    }
                                } else {
                                    ReminderService.cancelMonthly()
                                }
                            }
                        }
                } header: {
                    Text("Bildirimler")
                } footer: {
                    Text(reminderError ? "Bildirim izni verilmedi. Ayarlar uygulamasından açabilirsin." : "Kart hatırlatması, son ödeme gününden kartta seçtiğin gün kadar önce 10:00'da gelir. Fiş hatırlatması her pazar 18:00'de, aylık özet her ayın 1'inde 10:00'da.")
                }

                Section {
                    LabeledContent("Genel TÜFE", value: store.cpiSeries.latest.map { "\($0.month.longLabel): \(Fmt.percent($0.annualGeneral / 100, digits: 2))" } ?? "—")
                    LabeledContent("Gıda TÜFE'si", value: store.cpiSeries.references.last(where: { $0.annualFood != nil })
                        .map { "\($0.month.longLabel): \(Fmt.percent(($0.annualFood ?? 0) / 100, digits: 2))" } ?? "Henüz yok")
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
                    LabeledContent("İşlem", value: "\(store.transactions.count)")
                    NavigationLink { DataExportView() } label: { Label("Dışa aktar ve yedekle", systemImage: "square.and.arrow.up") }
                    Button("Örnek veri yükle") { store.loadSampleData() }
                    Button("Tüm verileri sil", role: .destructive) { confirmDeleteAll = true }
                }

                Section("Hakkında") {
                    NavigationLink("Hesaplama yöntemi") { MethodologyView() }
                    NavigationLink("Gizlilik") { PrivacyView() }
                    Button("Tanıtımı yeniden göster") { showIntro = true }
                    LabeledContent("Sürüm", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
            }
            .navigationTitle("Ayarlar")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showIntro) { OnboardingView { showIntro = false } }
            .alert("Emin misin?", isPresented: $confirmDeleteAll) {
                Button("Vazgeç", role: .cancel) {}
                Button("Hepsini sil", role: .destructive) {
                    store.deleteAllData()
                    showDeleted = true
                }
            } message: {
                Text("Tüm fişler, ürünler, gelir/gider kayıtları, kartlar ve tekrarlayan işlemler silinecek. Bu işlem geri alınamaz.")
            }
            .alert("Tüm veriler silindi", isPresented: $showDeleted) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text("Uygulama ilk kurulduğu hâline döndü; kategoriler varsayılana sıfırlandı.")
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
                bullet("Karşılaştırma", "Aynı dönemin TÜFE oranı TÜİK/TCMB verisinden alınır. Market sepeti kira ve ulaşım gibi kalemleri içermediği için, veri varsa gıda ve alkolsüz içecekler TÜFE'siyle karşılaştırılır; yoksa genel TÜFE kullanılır ve bu ekranda belirtilir.")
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
                Text("Gelir ve gider kayıtların da yalnızca bu cihazdadır. Kart numarası, IBAN veya hesap numarası hiçbir yerde istenmez ve saklanmaz; kartlar yalnızca verdiğin adla tutulur.")
                Text("İnternete yalnızca TÜFE oranlarını indirmek, Birikimler ekranında güncel kurları (TCMB) ve altın fiyatını (gold-api.com) almak ve App Store abonelik işlemleri için bağlanılır. Market Fiyatı düğmesi yalnızca sen dokunduğunda siteyi Safari'de açar. Okuttuğun barkod tanınmazsa ürün adını bulmak için yalnızca barkod numarası Open Food Facts'e sorulur. Bu isteklerde senin verilerin gönderilmez.")
                Text("Uygulamayı sildiğinde tüm veriler silinir. Ayarlar > Tüm verileri sil ile istediğin an temizleyebilirsin.")
            }
            .padding()
        }
        .navigationTitle("Gizlilik")
        .navigationBarTitleDisplayMode(.inline)
    }
}
