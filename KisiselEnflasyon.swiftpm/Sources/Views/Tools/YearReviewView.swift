import SwiftUI

/// Paylaşılabilir yıl sonu kartı.
struct YearReviewCard: View {
    var review: YearReview
    var categoryName: (UUID?) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(String(review.year)) ÖZETİM")
                .font(.system(size: 18, weight: .heavy))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.8))

            if let personal = review.personalInflation {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.percent(personal))
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                    HStack(spacing: 6) {
                        Text("kişisel enflasyonum")
                            .foregroundStyle(.white.opacity(0.8))
                        if let official = review.officialInflation {
                            Text("· TÜFE \(Fmt.percent(official))").foregroundStyle(.orange)
                        }
                    }
                    .font(.system(size: 17, weight: .semibold))
                }
            } else {
                Text(Fmt.money(review.expense))
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                Text("toplam harcama").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }

            if !review.risers.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("En çok zamlananlar")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    ForEach(review.risers.prefix(3)) { item in
                        HStack {
                            Text(item.name).lineLimit(1)
                            Spacer()
                            Text(Fmt.signedPercent(item.change, digits: 0)).monospacedDigit()
                        }
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                    }
                }
                .padding(14)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            }

            if let top = review.topCategories.first {
                Text("En çok harcadığım: \(categoryName(top.categoryID)) · \(Fmt.money(top.amount))")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
            Spacer(minLength: 0)
            Text("Kendi market fişlerimle hesaplandı")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.7))
            Text("Kişisel Enflasyon")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(28)
        .frame(width: 400, height: 500, alignment: .topLeading)
        .background(
            LinearGradient(colors: [Color(red: 0.10, green: 0.30, blue: 0.45), Color(red: 0.35, green: 0.18, blue: 0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}

struct YearReviewView: View {
    @Environment(DataStore.self) private var store
    @State private var year = Calendar.turkey.component(.year, from: Date())
    @State private var image: UIImage?

    var body: some View {
        let review = store.yearReview(year)
        List {
            Section {
                Picker("Yıl", selection: $year) {
                    ForEach(store.reviewYears, id: \.self) { Text(String($0)).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            if !review.hasData {
                Section {
                    ContentUnavailableView("\(String(year)) için kayıt yok", systemImage: "calendar",
                                           description: Text("Bu yıl fiş ya da gelir/gider eklediğinde özet burada oluşur."))
                }
            } else {
                Section("Genel") {
                    LabeledContent("Toplam gider", value: Fmt.money(review.expense))
                    LabeledContent("Toplam gelir", value: Fmt.money(review.income))
                    LabeledContent("Fiş sayısı", value: "\(review.receiptCount)")
                    if let busiest = review.busiestMonth {
                        LabeledContent("En çok harcadığın ay", value: "\(busiest.month.longLabel): \(Fmt.money(busiest.amount))")
                    }
                }
                if review.personalInflation != nil || review.officialInflation != nil {
                    Section {
                        if let personal = review.personalInflation {
                            LabeledContent("Kişisel enflasyonun", value: Fmt.percent(personal))
                        }
                        if let official = review.officialInflation {
                            LabeledContent("Resmî yıllık TÜFE (Aralık)", value: Fmt.percent(official))
                        }
                    } header: {
                        Text("Enflasyon")
                    } footer: {
                        Text("Kişisel enflasyon, yıl içindeki fişlerinden hesaplanır; 12 aydan kısa veriyle tahmindir.")
                    }
                }
                if !review.topCategories.isEmpty {
                    Section("En çok harcadığın kategoriler") {
                        ForEach(review.topCategories) { item in
                            HStack {
                                CategoryBadge(category: store.category(item.categoryID), size: 28)
                                Text(name(item.categoryID))
                                Spacer()
                                Text(Fmt.money(item.amount)).monospacedDigit()
                            }
                        }
                    }
                }
                if !review.risers.isEmpty {
                    Section("En çok zamlanan ürünler") {
                        ForEach(review.risers) { item in
                            HStack {
                                Text(item.name).lineLimit(1)
                                Spacer()
                                Text(Fmt.signedPercent(item.change, digits: 0)).monospacedDigit().foregroundStyle(.red)
                            }
                        }
                    }
                }
                Section {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .listRowInsets(EdgeInsets())
                        ShareLink(item: Image(uiImage: image),
                                  preview: SharePreview("\(String(year)) özetim", image: Image(uiImage: image))) {
                            Label("Paylaş", systemImage: "square.and.arrow.up")
                        }
                    }
                } header: {
                    Text("Paylaşım kartı")
                }
            }
        }
        .navigationTitle("Yıl özeti")
        .onAppear(perform: render)
        .onChange(of: year) { _, _ in render() }
    }

    private func name(_ id: UUID?) -> String { store.category(id)?.name ?? "Kategorisiz" }

    @MainActor
    private func render() {
        let review = store.yearReview(year)
        guard review.hasData else { image = nil; return }
        let card = YearReviewCard(review: review, categoryName: { store.category($0)?.name ?? "Kategorisiz" })
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        image = renderer.uiImage
    }
}

/// Maaşın alım gücü: maaş artışı enflasyonun önünde mi, gerisinde mi?
struct PurchasingPowerView: View {
    enum Basis: String, CaseIterable, Identifiable {
        case personal = "Kişisel enflasyonum", official = "Resmî TÜFE"
        var id: String { rawValue }
    }

    @Environment(DataStore.self) private var store
    @State private var oldText = ""
    @State private var newText = ""
    @State private var basis: Basis = .personal
    @State private var loaded = false

    private var personalRate: Double? { store.result.hasResult ? store.result.annualRate : nil }
    private var officialRate: Double? { store.cpiSeries.latest.map { $0.annualGeneral / 100 } }

    private var rate: Double? {
        switch basis {
        case .personal: return personalRate
        case .official: return officialRate
        }
    }

    private var outcome: PurchasingPower? {
        guard let old = Money.parse(oldText), let new = Money.parse(newText), let rate else { return nil }
        return PurchasingPower.compute(oldSalary: old, newSalary: new, inflation: rate)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Bir yıl önceki maaş")
                    Spacer()
                    TextField("0", text: $oldText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    Text("₺").foregroundStyle(.secondary)
                }
                HStack {
                    Text("Şimdiki maaş")
                    Spacer()
                    TextField("0", text: $newText).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    Text("₺").foregroundStyle(.secondary)
                }
            } footer: {
                Text("Gelir olarak \"Maaş\" kategorisinde kayıtlı tutarlar varsa otomatik doldurulur.")
            }

            if personalRate != nil {
                Section {
                    Picker("Enflasyon", selection: $basis) {
                        ForEach(Basis.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }

            if let rate {
                Section("Kullanılan yıllık enflasyon") {
                    LabeledContent(basis.rawValue, value: Fmt.percent(rate))
                }
            }

            if let outcome {
                Section("Sonuç") {
                    LabeledContent("Maaş artışın", value: Fmt.signedPercent(outcome.nominalChange))
                    LabeledContent("Alım gücü değişimi", value: Fmt.signedPercent(outcome.realChange))
                        .foregroundStyle(outcome.realChange < 0 ? Color.red : Color.green)
                    Text(summary(outcome)).font(.subheadline)
                    if outcome.gap > 0 {
                        LabeledContent("Aynı alım gücü için gereken maaş", value: Fmt.money(outcome.neededSalary))
                        LabeledContent("Eksik", value: Fmt.money(outcome.gap))
                    }
                }
            } else if rate == nil {
                Section {
                    Text("Enflasyon verisi henüz yok. Birkaç ay fiş ekleyince kişisel enflasyonun, ya da Ayarlar'dan TÜFE güncellenince resmî oran kullanılır.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Maaşın alım gücü")
        .keyboardDoneButton()
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let s = store.suggestedSalaries
            if let old = s.old { oldText = Fmt.editable(old) }
            if let new = s.new { newText = Fmt.editable(new) }
            if personalRate == nil { basis = .official }
        }
    }

    private func summary(_ p: PurchasingPower) -> String {
        if p.realChange < -0.005 {
            return "Geçen yıl maaşınla aldığın sepetin yaklaşık %\(Int((p.basketRatio * 100).rounded())) kadarını alabiliyorsun."
        } else if p.realChange > 0.005 {
            return "Maaşın enflasyonu geçmiş: geçen yılki sepetin yaklaşık %\(Int((p.basketRatio * 100).rounded())) kadarını alabiliyorsun."
        }
        return "Maaşın enflasyonla aşağı yukarı aynı hızda artmış."
    }
}
