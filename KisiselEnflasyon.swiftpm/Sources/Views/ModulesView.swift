import SwiftUI

/// Ana sayfa: üstte kayan içgörü şeridi, altında farklı boyutlarda modül kartları.
struct ModulesView: View {
    @Environment(DataStore.self) private var store
    @State private var flow: ScanFlowView.Mode?
    @State private var path = NavigationPath()
    /// Genel rapor sekmesine geçer.
    var openReport: () -> Void = {}

    private enum Route: Hashable { case inflation, budgets, yearReview }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 12) {
                    monthBanner
                    InsightStrip(insights: insights) { target in
                        switch target {
                        case .inflation: path.append(Route.inflation)
                        case .budgets: path.append(Route.budgets)
                        case .yearReview: path.append(Route.yearReview)
                        case .scan: flow = .scan
                        }
                    }
                    bigRow
                    pairRow(
                        QuietCard(title: "Bütçe limitleri", subtitle: budgetSubtitle, symbol: "target", color: .red) { BudgetsView() },
                        QuietCard(title: "Kartlar", subtitle: "Son ödeme, taksit", symbol: "creditcard.fill", color: .purple) { CardsView() })
                    pairRow(
                        QuietCard(title: "Birikimler", subtitle: savingsSubtitle, symbol: "circle.hexagongrid.fill", color: .yellow) { SavingsView() },
                        QuietCard(title: "Alışveriş listesi", subtitle: shoppingSubtitle, symbol: "checklist", color: .green) { ShoppingListView() })
                    QuietRow(title: "Araçlar", subtitle: "Kira artışı, maaş alım gücü, yıl özeti, abonelikler, birim fiyat",
                             symbol: "wrench.and.screwdriver.fill", color: .teal) { ToolsListView() }
                    QuietRow(title: "Kayıtlar ve veri", subtitle: "Fişler, ürünler, raporlar, kategoriler, tekrarlayan işlemler, yedek",
                             symbol: "tray.full.fill", color: .blue) { RecordsListView() }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .navigationTitle("Ana sayfa")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .inflation: HomeView(embedded: true)
                case .budgets: BudgetsView()
                case .yearReview: YearReviewView()
                }
            }
            .sheet(item: $flow) { mode in ScanFlowView(mode: mode) }
        }
    }

    // MARK: - Düzen

    private var bigRow: some View {
        HStack(spacing: 12) {
            Button { path.append(Route.inflation) } label: {
                ModuleCardFace(title: "Enflasyonum", subtitle: inflationSubtitle, symbol: "chart.line.uptrend.xyaxis",
                               colors: [Color(red: 0.39, green: 0.40, blue: 0.95), Color(red: 0.22, green: 0.19, blue: 0.64)],
                               height: 170, compact: false)
            }
            .buttonStyle(.plain)
            Button { flow = .scan } label: {
                ModuleCardFace(title: "Fiş tara", subtitle: "Kamerayla ekle", symbol: "doc.viewfinder",
                               colors: [.orange, Color(red: 0.86, green: 0.25, blue: 0.20)],
                               height: 170, compact: false)
            }
            .buttonStyle(.plain)
        }
    }

    private func pairRow<A: View, B: View>(_ a: A, _ b: B) -> some View {
        HStack(spacing: 12) { a; b }
    }

    private var monthBanner: some View {
        let s = store.analytics.summary(for: MonthKey(Date()))
        return Button(action: openReport) { bannerContent(s) }
            .buttonStyle(.plain)
    }

    private func bannerContent(_ s: MonthlySummary) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(MonthKey(Date()).longLabel).font(.caption).foregroundStyle(.secondary)
                Text("Harcanan \(Fmt.money(s.expense))")
                    .font(.headline.monospacedDigit())
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("Kalan").font(.caption).foregroundStyle(.secondary)
                Text(Fmt.money(s.net))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(s.net < 0 ? ExpenseStyle.expense : Theme.personal)
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Alt başlıklar

    private var inflationSubtitle: String {
        if let annual = store.result.annualRate { return "Yıllık \(Fmt.percent(annual))" }
        return "Fiş ekledikçe hesaplanır"
    }

    private var budgetSubtitle: String {
        store.budgets.isEmpty ? "Limit koy" : "\(store.budgets.count) limit"
    }

    private var savingsSubtitle: String {
        store.holdings.isEmpty ? "Altın, döviz" : Fmt.money(store.savingsSummary.totalValue)
    }

    private var shoppingSubtitle: String {
        let open = store.shoppingItems.filter { !$0.isDone }.count
        return open == 0 ? "Liste boş" : "\(open) ürün"
    }

    private var subscriptionsSubtitle: String {
        let items = Subscriptions.items(rules: store.recurringRules, transactions: store.transactions)
        return items.isEmpty ? "Düzenli" : "\(Fmt.money(items.reduce(Decimal(0)) { $0 + $1.monthly }))/ay"
    }

    // MARK: - İçgörüler

    private var insights: [Insight] {
        var list: [Insight] = []
        let month = MonthKey(Date())
        for status in store.budgetStatuses(for: month) where status.level != .ok {
            let name = store.budgetName(status.limit)
            let percent = Int(status.ratio * 100)
            list.append(Insight(
                symbol: status.level == .over ? "exclamationmark.triangle.fill" : "target",
                title: status.level == .over ? "\(name) bütçesi aşıldı" : "\(name) bütçesi doluyor",
                message: "Limitin %\(percent)'ini kullandın.",
                colors: status.level == .over ? [.red, .orange] : [.orange, .yellow], target: .budgets))
        }
        if let monthly = store.result.latestMonthlyRate, let m = store.result.monthsWithData.last {
            list.append(Insight(
                symbol: "chart.line.uptrend.xyaxis",
                title: "\(m.longLabel) enflasyonun \(Fmt.signedPercent(monthly, digits: 1))",
                message: store.result.annualRate.map { "Yıllık oranın \(Fmt.percent($0))." } ?? "Aylık kişisel oranın.",
                colors: [Color(red: 0.39, green: 0.40, blue: 0.95), Color(red: 0.22, green: 0.19, blue: 0.64)],
                target: .inflation))
        }
        let calendar = Calendar.turkey
        let monthNumber = calendar.component(.month, from: Date())
        if monthNumber == 12 || monthNumber == 1, !store.reviewYears.isEmpty {
            list.append(Insight(symbol: "sparkles", title: "Yıl özetin hazır",
                                message: "Paylaşılabilir kartı görmek için dokun.", colors: [.pink, .orange],
                                target: .yearReview))
        }
        if store.receipts.count < 3 {
            list.append(Insight(symbol: "doc.viewfinder", title: "Fiş ekle, enflasyonunu gör",
                                message: "Birkaç fişle kişisel enflasyon hesaplanmaya başlar.", colors: [.orange, .red],
                                target: .scan))
        }
        if store.budgets.isEmpty {
            list.append(Insight(symbol: "target", title: "Bütçe limiti koy",
                                message: "Kategori başına aylık limit belirle, aşılınca haber verelim.", colors: [.teal, .green],
                                target: .budgets))
        }
        if list.isEmpty {
            list.append(Insight(symbol: "checkmark.seal.fill", title: "Her şey yolunda",
                                message: "Bütçelerin limitin altında.", colors: [.green, .mint], target: .budgets))
        }
        return list
    }
}

// MARK: - İçgörü şeridi

struct Insight: Identifiable {
    enum Target { case inflation, budgets, yearReview, scan }

    var id = UUID()
    var symbol: String
    var title: String
    var message: String
    var colors: [Color]
    var target: Target
}

struct InsightStrip: View {
    var insights: [Insight]
    var open: (Insight.Target) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(insights) { insight in
                    Button { open(insight.target) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: insight.symbol)
                            .font(.title)
                            .foregroundStyle(.white.opacity(0.9))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(insight.title).font(.headline).foregroundStyle(.white).lineLimit(2)
                            Text(insight.message).font(.caption).foregroundStyle(.white.opacity(0.9)).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(16)
                    .frame(width: 300, height: 96, alignment: .leading)
                    .background(LinearGradient(colors: insight.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Modül kartları

/// Renk geçişli zemin, büyük soluk simge, başlık ve alt başlık.
struct ModuleCardFace: View {
    var title: String
    var subtitle: String
    var symbol: String
    var colors: [Color]
    var height: CGFloat
    var compact: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: symbol)
                .font(.system(size: compact ? 44 : 84))
                .foregroundStyle(.white.opacity(0.22))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(compact ? 6 : 12)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(compact ? .footnote.weight(.bold) : .title3.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(compact ? .caption2 : .caption)
                    .lineLimit(2)
                    .opacity(0.92)
            }
            .foregroundStyle(.white)
            .padding(compact ? 10 : 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct ModuleCard<D: View>: View {
    var title: String
    var subtitle: String
    var symbol: String
    var colors: [Color]
    var height: CGFloat
    var compact = false
    @ViewBuilder var destination: D

    var body: some View {
        NavigationLink {
            destination
        } label: {
            ModuleCardFace(title: title, subtitle: subtitle, symbol: symbol, colors: colors,
                           height: height, compact: compact)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sakin kartlar

/// Düz zemin, renkli simge rozeti: renk cümbüşü yerine sade görünüm.
struct QuietCard<D: View>: View {
    var title: String
    var subtitle: String
    var symbol: String
    var color: Color
    @ViewBuilder var destination: D

    var body: some View {
        NavigationLink {
            destination
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(color.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct QuietRow<D: View>: View {
    var title: String
    var subtitle: String
    var symbol: String
    var color: Color
    @ViewBuilder var destination: D

    var body: some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(color.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Alt listeler

struct ToolsListView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        List {
            NavigationLink { MarketFiyatiView() } label: { row("Market Fiyatı", "Raf fiyatlarını ara", "magnifyingglass", .green) }
            NavigationLink { RentCalculatorView() } label: { row("Kira artışı", "Yasal üst sınır", "house.fill", .purple) }
            NavigationLink { PurchasingPowerView() } label: { row("Maaşın alım gücü", "Enflasyona karşı", "banknote.fill", .teal) }
            NavigationLink { YearReviewView() } label: { row("Yıl özeti", "Paylaşılabilir kart", "sparkles", .pink) }
            NavigationLink { SubscriptionsView() } label: { row("Abonelikler", "Düzenli ödemeler", "repeat", .blue) }
            NavigationLink { UnitPriceCalculatorView() } label: { row("Birim fiyat", "Hangisi ucuz?", "scalemass.fill", .orange) }
        }
        .navigationTitle("Araçlar")
    }
}

struct RecordsListView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        List {
            Section("Alışveriş") {
                NavigationLink { ReceiptsView() } label: { row("Fişler", "\(store.receipts.count) fiş", "doc.text.fill", .blue) }
                NavigationLink { ProductsView() } label: { row("Ürünler ve fiyatlar", "\(store.products.count) ürün", "cart.fill", .green) }
                NavigationLink { ReportsView() } label: { row("Raporlar", "Aylık oranlar", "chart.bar.doc.horizontal.fill", .orange) }
            }
            Section("Düzen") {
                NavigationLink { CategoriesView() } label: { row("Kategoriler", "Düzenle", "tag.fill", .pink) }
                NavigationLink { RecurringRulesView() } label: { row("Tekrarlayan işlemler", "Maaş, fatura", "arrow.triangle.2.circlepath", .indigo) }
            }
            Section("Veri") {
                NavigationLink { DataExportView() } label: { row("Dışa aktar ve yedekle", "CSV, yedek", "square.and.arrow.up.fill", .gray) }
            }
        }
        .navigationTitle("Kayıtlar ve veri")
    }
}

private func row(_ title: String, _ subtitle: String, _ symbol: String, _ color: Color) -> some View {
    HStack(spacing: 12) {
        Image(systemName: symbol)
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }
}
