import SwiftUI

/// Ana sayfa: üstte kayan içgörü şeridi, altında farklı boyutlarda modül kartları.
struct ModulesView: View {
    @Environment(DataStore.self) private var store
    @State private var flow: ScanFlowView.Mode?
    @State private var path = NavigationPath()

    private enum Route: Hashable { case inflation }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 12) {
                    monthBanner
                    InsightStrip(insights: insights)
                    bigRow
                    pairRow(
                        ModuleCard(title: "Bütçe limitleri", subtitle: budgetSubtitle, symbol: "target",
                                   colors: [.red, .orange], height: 110) { BudgetsView() },
                        ModuleCard(title: "Kartlar", subtitle: "Son ödeme, taksit", symbol: "creditcard.fill",
                                   colors: [.purple, .indigo], height: 110) { CardsView() })
                    pairRow(
                        ModuleCard(title: "Birikimler", subtitle: savingsSubtitle, symbol: "circle.hexagongrid.fill",
                                   colors: [.yellow, .orange], height: 110) { SavingsView() },
                        ModuleCard(title: "Alışveriş listesi", subtitle: shoppingSubtitle, symbol: "checklist",
                                   colors: [.green, .mint], height: 110) { ShoppingListView() })
                    tripleRow(
                        ModuleCard(title: "Kira artışı", subtitle: "Yasal sınır", symbol: "house.fill",
                                   colors: [.purple, .pink], height: 92, compact: true) { RentCalculatorView() },
                        ModuleCard(title: "Maaş alım gücü", subtitle: "Enflasyona karşı", symbol: "banknote.fill",
                                   colors: [.teal, .green], height: 92, compact: true) { PurchasingPowerView() },
                        ModuleCard(title: "Yıl özeti", subtitle: "Paylaşılabilir", symbol: "sparkles",
                                   colors: [.pink, .orange], height: 92, compact: true) { YearReviewView() })
                    tripleRow(
                        ModuleCard(title: "Abonelikler", subtitle: subscriptionsSubtitle, symbol: "repeat",
                                   colors: [.blue, .cyan], height: 92, compact: true) { SubscriptionsView() },
                        ModuleCard(title: "Birim fiyat", subtitle: "Hangisi ucuz?", symbol: "scalemass.fill",
                                   colors: [.orange, .red], height: 92, compact: true) { UnitPriceCalculatorView() },
                        ModuleCard(title: "Tekrarlayan", subtitle: "Maaş, fatura", symbol: "arrow.triangle.2.circlepath",
                                   colors: [.indigo, .blue], height: 92, compact: true) { RecurringRulesView() })
                    tripleRow(
                        ModuleCard(title: "Fişler", subtitle: "\(store.receipts.count) fiş", symbol: "doc.text.fill",
                                   colors: [.blue, .indigo], height: 92, compact: true) { ReceiptsView() },
                        ModuleCard(title: "Ürünler", subtitle: "\(store.products.count) ürün", symbol: "cart.fill",
                                   colors: [.green, .teal], height: 92, compact: true) { ProductsView() },
                        ModuleCard(title: "Raporlar", subtitle: "Aylık oranlar", symbol: "chart.bar.doc.horizontal.fill",
                                   colors: [.orange, .pink], height: 92, compact: true) { ReportsView() })
                    pairRow(
                        ModuleCard(title: "Kategoriler", subtitle: "Düzenle", symbol: "tag.fill",
                                   colors: [.pink, .purple], height: 80, compact: true) { CategoriesView() },
                        ModuleCard(title: "Dışa aktar ve yedekle", subtitle: "CSV, yedek", symbol: "square.and.arrow.up.fill",
                                   colors: [.gray, .blue], height: 80, compact: true) { DataExportView() })
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .navigationTitle("Ana sayfa")
            .navigationDestination(for: Route.self) { _ in HomeView(embedded: true) }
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

    private func tripleRow<A: View, B: View, C: View>(_ a: A, _ b: B, _ c: C) -> some View {
        HStack(spacing: 12) { a; b; c }
    }

    private var monthBanner: some View {
        let s = store.analytics.summary(for: MonthKey(Date()))
        return HStack {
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
                colors: status.level == .over ? [.red, .orange] : [.orange, .yellow]))
        }
        if let monthly = store.result.latestMonthlyRate, let m = store.result.monthsWithData.last {
            list.append(Insight(
                symbol: "chart.line.uptrend.xyaxis",
                title: "\(m.longLabel) enflasyonun \(Fmt.signedPercent(monthly, digits: 1))",
                message: store.result.annualRate.map { "Yıllık oranın \(Fmt.percent($0))." } ?? "Aylık kişisel oranın.",
                colors: [Color(red: 0.39, green: 0.40, blue: 0.95), Color(red: 0.22, green: 0.19, blue: 0.64)]))
        }
        let calendar = Calendar.turkey
        let monthNumber = calendar.component(.month, from: Date())
        if monthNumber == 12 || monthNumber == 1, !store.reviewYears.isEmpty {
            list.append(Insight(symbol: "sparkles", title: "Yıl özetin hazır",
                                message: "Araçlar'dan paylaşılabilir kartı gör.", colors: [.pink, .orange]))
        }
        if store.receipts.count < 3 {
            list.append(Insight(symbol: "doc.viewfinder", title: "Fiş ekle, enflasyonunu gör",
                                message: "Birkaç fişle kişisel enflasyon hesaplanmaya başlar.", colors: [.orange, .red]))
        }
        if store.budgets.isEmpty {
            list.append(Insight(symbol: "target", title: "Bütçe limiti koy",
                                message: "Kategori başına aylık limit belirle, aşılınca haber verelim.", colors: [.teal, .green]))
        }
        if list.isEmpty {
            list.append(Insight(symbol: "checkmark.seal.fill", title: "Her şey yolunda",
                                message: "Bütçelerin limitin altında.", colors: [.green, .mint]))
        }
        return list
    }
}

// MARK: - İçgörü şeridi

struct Insight: Identifiable {
    var id = UUID()
    var symbol: String
    var title: String
    var message: String
    var colors: [Color]
}

struct InsightStrip: View {
    var insights: [Insight]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(insights) { insight in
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
