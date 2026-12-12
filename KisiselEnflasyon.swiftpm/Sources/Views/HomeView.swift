import Charts
import SwiftUI

struct HomeView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @State private var flow: ScanFlowView.Mode?
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let warning = store.dataWarning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if store.result.hasResult {
                        InflationCard(result: store.result, cpi: store.comparableCPI)
                    } else {
                        EmptyStateCard(receiptCount: store.receipts.count) { flow = .scan }
                    }
                    actionButtons
                    if store.result.hasResult {
                        IndexChartCard()
                        CategoryCard()
                        TopIncreasesCard()
                        if let hidden = store.hiddenIncreases.first, let p = store.product(hidden.productID) {
                            HiddenIncreaseRow(item: hidden, product: p)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Kişisel Enflasyon")
            .navigationDestination(for: ProductRoute.self) { r in ProductDetailView(productID: r.id) }
            .toolbar {
                if store.result.hasResult {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showShare = true } label: { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel("Paylaş")
                    }
                }
            }
            .sheet(item: $flow) { mode in ScanFlowView(mode: mode) }
            .sheet(isPresented: $showShare) { ShareCardSheet() }
            .refreshable { await store.refreshCPI() }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            Button { flow = .scan } label: {
                Label("Fiş tara", systemImage: "doc.viewfinder")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            Button { flow = .manual } label: {
                Label("Elle ekle", systemImage: "square.and.pencil")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
    }
}

struct InflationCard: View {
    var result: InflationResult
    var cpi: Double?

    var body: some View {
        Card {
            Text("Senin yıllık enflasyonun")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Fmt.percent(result.annualRate))
                .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.personal)
                .minimumScaleFactor(0.5)
            HStack(spacing: 6) {
                Text("TÜFE \(Fmt.percent(cpi))")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cpi)
                if let diffText { Text("· \(diffText)").foregroundStyle(.secondary) }
            }
            Divider()
            HStack {
                if let monthly = result.latestMonthlyRate, let month = result.monthsWithData.last {
                    Label("\(month.longLabel): \(Fmt.signedPercent(monthly))", systemImage: "calendar")
                }
                Spacer()
            }
            .font(.footnote)
            Text(footnote)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var diffText: String? {
        guard let annual = result.annualRate, let cpi else { return nil }
        let diff = annual - cpi
        if abs(diff) < 0.005 { return "TÜFE ile aynı" }
        return diff > 0 ? "\(Fmt.points(diff)) üstünde" : "\(Fmt.points(diff)) altında"
    }

    private var footnote: String {
        if result.isEstimate {
            return "Tahmin: son \(result.monthsUsed) ayın değişimi yıllığa çevrildi. 12 ay veri biriktiğinde gerçek yıllık oran gösterilir."
        }
        return "Son 12 ayda aldığın ürünlerin birim fiyatlarına göre, harcama payınla ağırlıklandırıldı."
    }
}

struct EmptyStateCard: View {
    var receiptCount: Int
    var onScan: () -> Void
    @Environment(DataStore.self) private var store

    var body: some View {
        Card {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.largeTitle)
                .foregroundStyle(Theme.personal)
            Text("Senin enflasyonun TÜİK'ten farklı.")
                .font(.title2.bold())
            Text(receiptCount == 0
                 ? "Market fişlerini tara; aldığın ürünlerin fiyatları takip edilsin. İki farklı aydan fiş olduğunda kişisel enflasyonun hesaplanır."
                 : "Harika başlangıç! Gelecek ay aynı ürünlerden aldığında ilk oran hesaplanacak. Şimdiye kadar \(receiptCount) fiş eklendi.")
                .foregroundStyle(.secondary)
            if receiptCount == 0 {
                Button("Örnek veriyle dene") { store.loadSampleData() }
                    .font(.footnote)
            }
        }
    }
}

/// Kişisel endeks ile TÜFE'nin aynı başlangıçtan birikimli seyri.
struct IndexChartCard: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium

    struct Point: Identifiable {
        var id: String { "\(series)-\(month)" }
        var month: MonthKey
        var value: Double
        var series: String
    }

    var points: [Point] {
        let r = store.result
        var months = r.months
        if !premium.isPremium { months = months.filter { $0 >= store.freeWindowStart.adding(-1) } }
        guard let first = months.first, let base = r.index[first], base > 0 else { return [] }
        var out: [Point] = []
        for m in months {
            if let v = r.index[m] { out.append(Point(month: m, value: v / base * 100, series: "Sen")) }
            if let c = store.cpiSeries.cumulativeChange(from: first, to: m) {
                out.append(Point(month: m, value: (1 + c) * 100, series: "TÜFE"))
            }
        }
        return out
    }

    var body: some View {
        Card {
            HStack {
                Text("Fiyat endeksi").font(.headline)
                Spacer()
                if !premium.isPremium {
                    Text("Son 3 ay").font(.caption).foregroundStyle(.secondary)
                }
            }
            Chart(points) { p in
                LineMark(x: .value("Ay", p.month.midDate), y: .value("Endeks", p.value))
                    .foregroundStyle(by: .value("Seri", p.series))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Ay", p.month.midDate), y: .value("Endeks", p.value))
                    .foregroundStyle(by: .value("Seri", p.series))
                    .symbolSize(20)
            }
            .chartForegroundStyleScale(["Sen": Theme.personal, "TÜFE": Theme.cpi])
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: .stride(by: .month, count: points.count > 16 ? 3 : 1)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let d = value.as(Date.self) { Text(MonthKey(d).shortLabel) }
                    }
                }
            }
            .frame(height: 200)
            Text("Başlangıç ayı = 100. Çizgi yükseldikçe aynı sepet daha pahalı.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct CategoryCard: View {
    @Environment(DataStore.self) private var store

    var rows: [(ProductCategory, Double, Double)] {
        ProductCategory.allCases.compactMap { c in
            guard let rate = store.result.categoryAnnualRates[c] else { return nil }
            return (c, rate, store.result.categorySpendShare[c] ?? 0)
        }
        .sorted { $0.2 > $1.2 }
    }

    var body: some View {
        Card {
            Text("Kategorilere göre").font(.headline)
            ForEach(rows, id: \.0) { row in
                HStack {
                    Label(row.0.title, systemImage: row.0.symbol)
                    Spacer()
                    Text("pay \(Fmt.percent(row.2, digits: 0))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ChangeBadge(change: row.1)
                }
            }
            Text(store.result.isEstimate ? "Yıllığa çevrilmiş tahmin." : "Son 12 ay.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct TopIncreasesCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let top = store.topIncreases(months: 3, limit: 3)
        if !top.isEmpty {
            Card {
                Text("Son 3 ayda en çok zamlananlar").font(.headline)
                ForEach(top, id: \.product.id) { item in
                    NavigationLink(value: ProductRoute(id: item.product.id)) {
                        HStack {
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
}

struct HiddenIncreaseRow: View {
    var item: HiddenIncrease
    var product: TrackedProduct

    var body: some View {
        Card {
            Label("Gizli zam", systemImage: "eye.trianglebadge.exclamationmark")
                .font(.headline)
                .foregroundStyle(Theme.up)
            Text("\(product.name): paket \(Fmt.size(item.oldSize, unit: product.unit)) → \(Fmt.size(item.newSize, unit: product.unit)), paket fiyatı \(Fmt.signedPercent(item.packagePriceChange)). Birim fiyat aslında \(Fmt.signedPercent(item.unitPriceChange)) arttı.")
                .font(.subheadline)
            Text(Fmt.date(item.date)).font(.caption).foregroundStyle(.secondary)
        }
    }
}
