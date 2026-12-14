import StoreKit
import SwiftUI

struct PaywallView: View {
    @Environment(PremiumStore.self) private var premium
    @Environment(\.dismiss) private var dismiss

    private let features: [(String, String)] = [
        ("clock.arrow.circlepath", "Tüm fiyat geçmişi (ücretsizde son 3 ay)"),
        ("chart.bar.xaxis", "Aylık ve kategori raporları"),
        ("eye.trianglebadge.exclamationmark", "Gizli zam tespiti"),
        ("banknote", "Maaş karşılaştırması"),
        ("tablecells", "Excel'e (CSV) aktarma"),
        ("creditcard", "Sınırsız kredi kartı (ücretsizde 1 kart)"),
        ("tag", "Kendi kategorilerini oluşturma"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Kişisel Enflasyon Premium")
                        .font(.largeTitle.bold())
                    Text("Biriken verinden en çok bilgiyi çıkar. Fiş taraması her zaman ücretsiz.")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(features, id: \.1) { f in
                            Label(f.1, systemImage: f.0)
                        }
                    }
                    if premium.isPremium {
                        Label("Premium etkin. Teşekkürler!", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .font(.headline)
                    } else if premium.products.isEmpty {
                        if premium.isLoading {
                            ProgressView()
                        } else {
                            Text("Abonelik seçenekleri şu an yüklenemedi. Abonelikler App Store Connect'te tanımlandığında burada görünür.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(premium.products, id: \.id) { product in
                            Button {
                                Task { await premium.purchase(product) }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(product.displayName).font(.headline)
                                    Text(priceText(product)).font(.subheadline)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    if let error = premium.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                    Button("Satın almaları geri yükle") { Task { await premium.restore() } }
                        .font(.footnote)
                    HStack(spacing: 16) {
                        Link("Gizlilik Politikası", destination: URL(string: "https://github.com/hsnkhvc/Enflasyon/blob/main/docs/gizlilik.md")!)
                        Link("Kullanım Koşulları", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    }
                    .font(.footnote)
                    Text("Abonelik, dönem bitiminden en az 24 saat önce iptal edilmezse otomatik yenilenir. Ayarlar > Apple Kimliği > Abonelikler bölümünden yönetebilirsin.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } }
            }
            .task { if premium.products.isEmpty { await premium.loadProducts() } }
        }
    }

    private func priceText(_ product: StoreKit.Product) -> String {
        guard let sub = product.subscription else { return product.displayPrice }
        let period: String
        switch sub.subscriptionPeriod.unit {
        case .month: period = "ay"
        case .year: period = "yıl"
        case .week: period = "hafta"
        case .day: period = "gün"
        @unknown default: period = "dönem"
        }
        var text = "\(product.displayPrice) / \(period)"
        if let intro = sub.introductoryOffer, intro.paymentMode == .freeTrial {
            let unit: String
            switch intro.period.unit {
            case .day: unit = "gün"
            case .week: unit = "hafta"
            case .month: unit = "ay"
            case .year: unit = "yıl"
            @unknown default: unit = "dönem"
            }
            text += " · \(intro.period.value) \(unit) ücretsiz dene"
        }
        return text
    }
}
