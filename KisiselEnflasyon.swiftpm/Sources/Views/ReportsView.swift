import Charts
import SwiftUI

struct ReportsView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium

    var body: some View {
        Group {
            Group {
                if !store.result.hasResult {
                    ContentUnavailableView("Rapor için veri az", systemImage: "chart.bar.doc.horizontal",
                                           description: Text("En az iki farklı aydan fiş gerekli."))
                } else if premium.isPremium {
                    ScrollView {
                        VStack(spacing: 16) {
                            MonthlyRatesCard()
                            CategoryReportCard()
                            SalaryCard()
                            TopTenCard()
                            HiddenIncreasesCard()
                            ExportCard()
                        }
                        .padding()
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            Card {
                                Text("Premium raporlar").font(.title2.bold())
                                Text("Aylık enflasyon grafiği, kategori raporları, gizli zam tespiti, maaş karşılaştırması ve Excel'e aktarma.")
                                    .foregroundStyle(.secondary)
                            }
                            PremiumLock(title: "Raporlar Premium'da",
                                        message: "Fiş taraması ve ana enflasyon kartı her zaman ücretsiz.")
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Raporlar")
        }
    }
}

struct MonthlyRatesCard: View {
    @Environment(DataStore.self) private var store

    /// Gösterilen ayların hepsinde gıda verisi varsa gıda TÜFE'si.
    var chartBasis: CPIBasis {
        store.cpiSeries.basis(covering: Array(store.result.monthsWithData.suffix(12)))
    }

    struct Bar: Identifiable {
        var id: String { "\(series)-\(month)" }
        var month: MonthKey
        var rate: Double
        var series: String
    }

    var bars: [Bar] {
        let months = store.result.monthsWithData.suffix(12)
        let basis = chartBasis
        var out: [Bar] = []
        for m in months {
            if let l = store.result.links[m] { out.append(Bar(month: m, rate: l - 1, series: "Sen")) }
            if let c = store.cpiSeries.monthlyRate(for: m, basis: basis) {
                out.append(Bar(month: m, rate: c, series: basis.shortTitle))
            }
        }
        return out
    }

    var body: some View {
        Card {
            Text("Aylık değişim").font(.headline)
            Chart(bars) { b in
                BarMark(x: .value("Ay", b.month.shortLabel), y: .value("Oran", b.rate * 100))
                    .foregroundStyle(by: .value("Seri", b.series))
                    .position(by: .value("Seri", b.series))
            }
            .chartForegroundStyleScale(["Sen": Theme.personal, chartBasis.shortTitle: Theme.cpi])
            .chartYAxisLabel("%")
            .frame(height: 220)
            Text("\(chartBasis.title) ile karşılaştırılır. Aylık veri yoksa yıllık orandan türetilir.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct CategoryReportCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let rows = ProductCategory.allCases.compactMap { c -> (String, Double, Double)? in
            guard let r = store.result.categoryAnnualRates[c] else { return nil }
            return (c.title, r * 100, (store.result.categorySpendShare[c] ?? 0) * 100)
        }
        Card {
            Text("Kategori raporu").font(.headline)
            Chart(rows, id: \.0) { row in
                BarMark(x: .value("Yıllık %", row.1), y: .value("Kategori", row.0))
                    .foregroundStyle(row.1 >= 0 ? Theme.up.gradient : Theme.down.gradient)
                    .annotation(position: .trailing) {
                        Text(Fmt.percent(row.1 / 100)).font(.caption2)
                    }
            }
            .frame(height: CGFloat(max(rows.count, 1)) * 44)
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0)
                    Spacer()
                    Text("harcama payı \(Fmt.percent(row.2 / 100, digits: 0))")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
        }
    }
}

struct SalaryCard: View {
    @Environment(DataStore.self) private var store
    @AppStorage("salaryRaise") private var raise: Double = 25

    var body: some View {
        let personal = store.result.annualRate ?? 0
        let real = (1 + raise / 100) / (1 + personal) - 1
        Card {
            Text("Maaş karşılaştırması").font(.headline)
            DecimalField(title: "Son 12 ayda maaş artışın", value: $raise, suffix: "%")
            Text(real >= 0
                 ? "Maaşın sepetine göre \(Fmt.percent(real)) değer kazandı."
                 : "Maaşın sepetine göre \(Fmt.percent(-real)) eridi.")
                .font(.title3.weight(.semibold))
                .foregroundStyle(real >= 0 ? Theme.down : Theme.up)
            if let cpi = store.comparableCPI {
                let realCPI = (1 + raise / 100) / (1 + cpi) - 1
                Text("\(store.cpiBasis.dativeTitle) göre: \(Fmt.signedPercent(realCPI)). Maaş görüşmesinde kendi sepetinin verisini kullanabilirsin.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct TopTenCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let top = store.topIncreases(months: 3, limit: 10)
        Card {
            Text("Son 3 ayın en çok zamlanan 10 ürünü").font(.headline)
            if top.isEmpty {
                Text("Henüz yeterli tekrar alım yok.").foregroundStyle(.secondary)
            }
            ForEach(Array(top.enumerated()), id: \.element.product.id) { i, item in
                NavigationLink { ProductDetailView(productID: item.product.id) } label: {
                    HStack {
                        Text("\(i + 1).").foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
                        Text(item.product.name).lineLimit(1)
                        Spacer()
                        ChangeBadge(change: item.change)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct HiddenIncreasesCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        Card {
            Text("Gizli zamlar").font(.headline)
            if store.hiddenIncreases.isEmpty {
                Text("Paketi küçülen ürün bulunmadı.").foregroundStyle(.secondary)
            }
            ForEach(store.hiddenIncreases) { h in
                if let p = store.product(h.productID) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.body.weight(.medium))
                        Text("\(Fmt.size(h.oldSize, unit: p.unit)) → \(Fmt.size(h.newSize, unit: p.unit)) · birim fiyat \(Fmt.signedPercent(h.unitPriceChange))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct ExportCard: View {
    @Environment(DataStore.self) private var store
    @State private var url: URL?

    var body: some View {
        Card {
            Text("Dışa aktar").font(.headline)
            Text("Tüm fiş satırlarını Excel'de açılabilen CSV dosyası olarak paylaş.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let url {
                ShareLink(item: url) { Label("CSV dosyasını paylaş", systemImage: "tablecells") }
            } else {
                Button("Dosyayı hazırla") { url = store.exportCSV() }
            }
        }
    }
}
