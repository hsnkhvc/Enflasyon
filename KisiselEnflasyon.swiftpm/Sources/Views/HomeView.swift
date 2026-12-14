import Charts
import SwiftUI

struct HomeView: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium
    @State private var flow: ScanFlowView.Mode?
    @State private var showShare = false
    /// Başka bir NavigationStack'in içinde açılıyorsa kendi yığınını oluşturmaz.
    var embedded = false

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack { content }
        }
    }

    private var content: some View {
        Group {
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
                        InflationCard(result: store.result, cpi: store.comparableCPI, basis: store.cpiBasis)
                    } else {
                        EmptyStateCard(receiptCount: store.receipts.count) { flow = .scan }
                        if !store.receipts.isEmpty {
                            CollectingDataCard()
                            PendingCategoryCard()
                        }
                    }
                    actionButtons
                    if store.result.hasResult {
                        BlendedInflationCard()
                        IndexChartCard()
                        CategoryCard()
                    }
                    SpendingChangeCard()
                    if store.result.hasResult {
                        TopIncreasesCard()
                    }
                    // Gizli zam, oran hesaplanmasa da (ör. aynı ay içinde paket küçüldüyse) gösterilir.
                    ForEach(store.hiddenIncreases.prefix(3)) { hidden in
                        if let p = store.product(hidden.productID) {
                            NavigationLink { ProductDetailView(productID: p.id) } label: {
                                HiddenIncreaseRow(item: hidden, product: p)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    InflationLinksCard()
                }
                .padding()
            }
            .navigationTitle("Enflasyonum")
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
    var basis: CPIBasis = .general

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
                Text("\(basis.shortTitle) \(Fmt.percent(cpi))")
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
        if abs(diff) < 0.005 { return "\(basis.shortTitle) ile aynı" }
        return diff > 0 ? "\(Fmt.points(diff)) üstünde" : "\(Fmt.points(diff)) altında"
    }

    private var footnote: String {
        if result.isEstimate {
            return "Tahmin: son \(result.monthsUsed) ayın değişimi yıllığa çevrildi. 12 ay veri biriktiğinde gerçek yıllık oran gösterilir."
        }
        return "Son 12 ayda aldığın ürünlerin birim fiyatlarına göre, harcama payınla ağırlıklandırıldı." + comparisonNote
    }

    private var comparisonNote: String {
        basis.isFood
            ? " Market sepetine en yakın grup olan gıda ve alkolsüz içecekler TÜFE'siyle karşılaştırılır."
            : " Gıda TÜFE'si verisi henüz yok; genel TÜFE kira ve ulaşım gibi market dışı kalemleri de içerir."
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

    /// Grafikteki ayların hepsinde gıda verisi varsa gıda TÜFE'si çizilir.
    var chartBasis: CPIBasis {
        let r = store.result
        var months = r.months
        if !premium.isPremium { months = months.filter { $0 >= store.freeWindowStart.adding(-1) } }
        return store.cpiSeries.basis(covering: Array(months.dropFirst()))
    }

    var points: [Point] {
        let r = store.result
        var months = r.months
        if !premium.isPremium { months = months.filter { $0 >= store.freeWindowStart.adding(-1) } }
        guard let first = months.first, let base = r.index[first], base > 0 else { return [] }
        let basis = chartBasis
        var out: [Point] = []
        for m in months {
            if let v = r.index[m] { out.append(Point(month: m, value: v / base * 100, series: "Sen")) }
            if let c = store.cpiSeries.cumulativeChange(from: first, to: m, basis: basis) {
                out.append(Point(month: m, value: (1 + c) * 100, series: basis.shortTitle))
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
            .chartForegroundStyleScale(["Sen": Theme.personal, chartBasis.shortTitle: Theme.cpi])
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
                    NavigationLink { ProductDetailView(productID: item.product.id) } label: {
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

/// Fişler, ürünler ve raporlar (eski sekmeler) bu sekmenin altında.
struct InflationLinksCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        Card {
            NavigationLink { ReceiptsView() } label: {
                row("Fişler", "doc.text", "\(store.receipts.count)")
            }
            Divider()
            NavigationLink { ProductsView() } label: {
                row("Ürünler ve fiyatlar", "cart", "\(store.products.count)")
            }
            Divider()
            NavigationLink { ReportsView() } label: {
                row("Raporlar", "chart.bar.doc.horizontal", nil)
            }
        }
        .buttonStyle(.plain)
    }

    private func row(_ title: String, _ symbol: String, _ value: String?) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            if let value { Text(value).foregroundStyle(.secondary) }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

/// Gider ağırlıklı kişisel enflasyon (fiyat verisi olan gruplar, harcama payınla).
struct BlendedInflationCard: View {
    @Environment(DataStore.self) private var store
    @Environment(PremiumStore.self) private var premium

    var body: some View {
        if let blended = store.blendedInflation {
            Card {
                HStack {
                    Text("Bütçene göre enflasyon").font(.headline)
                    Spacer()
                    Text(Fmt.percent(blended.rate))
                        .font(.title2.bold().monospacedDigit())
                        .foregroundStyle(Theme.personal)
                }
                if premium.isPremium {
                    ForEach(blended.parts) { part in
                        HStack {
                            Text(InflationGroup.title(part.group))
                            Spacer()
                            Text("ağırlık \(Fmt.percent(part.weight, digits: 0))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ChangeBadge(change: part.priceChange)
                        }
                    }
                } else {
                    Text("Grup ayrıntıları Premium'da.").font(.caption).foregroundStyle(.secondary)
                }
                Text(footnote(blended))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func footnote(_ b: BlendedInflation) -> String {
        var text = "Fiyat değişimi fişlerinden; ağırlıklar son 12 aydaki giderlerinden."
        if !b.excludedGroups.isEmpty {
            text += " Fiyat verisi olmadığı için hesaba katılmayanlar: " + b.excludedGroups.map { InflationGroup.title($0) }.joined(separator: ", ") + "."
        }
        return text
    }
}

/// Kategori harcama değişimi (fiyat + miktar etkisi birlikte).
struct SpendingChangeCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let month = MonthKey(Date())
        let changes = store.analytics.spendingChanges(for: month)
        if !changes.isEmpty {
            Card {
                Text("Harcama değişimi").font(.headline)
                Text(month.longLabel).font(.caption).foregroundStyle(.secondary)
                ForEach(changes) { c in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(InflationGroup.title(c.group))
                            Text(sentence(c)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ChangeBadge(change: c.change)
                    }
                }
                if changes.contains(where: { !$0.isYearly }) {
                    Text("Yıllık karşılaştırma için 12 ay veri gerekiyor; şimdilik son 3 ayın ortalamasıyla karşılaştırıldı.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("Bu, fiyat ve miktar etkisini birlikte gösteren harcama değişimidir.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sentence(_ c: GroupSpendingChange) -> String {
        let verb = c.change >= 0 ? "arttı" : "azaldı"
        let reference = c.isYearly ? "geçen yıla göre" : "son 3 ayın ortalamasına göre"
        return "Harcaman \(reference) \(Fmt.percent(abs(c.change), digits: 0)) \(verb) (\(Fmt.money(c.current)))"
    }
}

/// Henüz oran hesaplanamadığında (tek ay veya ortak ürün yok) toplanan veriyi gösterir.
struct CollectingDataCard: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        let months = Set(store.receipts.map { MonthKey($0.date) }).sorted()
        let tracked = store.products
            .compactMap { p -> (TrackedProduct, ReceiptLine, Date)? in
                guard let last = store.purchases(of: p.id).first else { return nil }
                return (p, last.line, last.receipt.date)
            }
            .sorted { $0.2 > $1.2 }
        Card {
            Text("Veri toplanıyor").font(.headline)
            HStack(spacing: 12) {
                stat("\(store.receipts.count)", "fiş")
                stat("\(tracked.count)", "ürün")
                stat("\(months.count)", months.count == 1 ? "ay" : "farklı ay")
            }
            Text(message(months: months))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !tracked.isEmpty {
                Divider()
                Text("Takip edilen fiyatlar").font(.subheadline.weight(.semibold))
                ForEach(tracked.prefix(8), id: \.0.id) { item in
                    NavigationLink { ProductDetailView(productID: item.0.id) } label: {
                        HStack {
                            Text(item.0.name).lineLimit(1)
                            Spacer()
                            Text(Fmt.unitPrice(item.1.unitPrice, unit: item.0.unit))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if tracked.count > 8 {
                    NavigationLink { ProductsView() } label: {
                        HStack {
                            Text("Tüm ürünleri göster (\(tracked.count - 8) ürün daha)")
                                .font(.subheadline)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .foregroundStyle(Theme.personal)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if let latest = store.cpiSeries.latest {
                Divider()
                Text("Resmî yıllık TÜFE (\(latest.month.longLabel)): \(Fmt.percent(latest.annualGeneral / 100))")
                    .font(.footnote)
                    .foregroundStyle(Theme.cpi)
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func message(months: [MonthKey]) -> String {
        guard let first = months.first else { return "" }
        if months.count == 1 {
            return "Fişlerin \(first.longLabel) ayından. Kişisel enflasyon, aynı ürünün iki farklı aydaki birim fiyatını karşılaştırır: \(first.adding(1).longLabel) veya sonrasında bu ürünlerden aldığında ilk oran burada görünür."
        }
        return "Farklı aylardan fişlerin var ama aynı ürün iki ayda da alınmamış. Bir ürünü tekrar aldığında oran hesaplanır. Fiş onayında ürünü eskisiyle eşleştirmek (\"Tanındı/Öneri\") hesaba girmesini sağlar."
    }
}

/// Oran henüz yokken kategorileri ve harcama paylarını gösterir; zam oranı ilk karşılaştırmada dolar.
struct PendingCategoryCard: View {
    @Environment(DataStore.self) private var store

    var rows: [(ProductCategory, Double)] {
        var spend: [ProductCategory: Double] = [:]
        for r in store.receipts {
            for l in r.lines {
                guard let p = store.product(l.productID) else { continue }
                spend[p.category, default: 0] += l.totalPrice
            }
        }
        let total = spend.values.reduce(0, +)
        guard total > 0 else { return [] }
        return spend.map { ($0.key, $0.value / total) }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        let rows = rows
        if !rows.isEmpty {
            Card {
                Text("Kategorilere göre").font(.headline)
                ForEach(rows, id: \.0) { row in
                    HStack {
                        Label(row.0.title, systemImage: row.0.symbol)
                        Spacer()
                        Text("pay \(Fmt.percent(row.1, digits: 0))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("hesaplanıyor")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .foregroundStyle(.secondary)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                    }
                }
                Text("Her kategorinin zam oranı, ürünlerini farklı bir ayda tekrar aldığında burada görünür.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
