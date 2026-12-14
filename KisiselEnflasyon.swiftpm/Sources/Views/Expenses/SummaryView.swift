import Charts
import SwiftUI

/// Genel rapor sekmesi: aylık gelir/gider, kategori dağılımı, bütçe, yaklaşan ödemeler, enflasyon özeti.
struct SummaryView: View {
    @Environment(DataStore.self) private var store
    var onAdd: () -> Void

    private enum Route: Hashable { case inflation, reports }
    @State private var month = MonthKey(Date())
    @State private var path = NavigationPath()
    @State private var editing: MoneyTransaction?

    var body: some View {
        let summary = store.analytics.summary(for: month)
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    MonthSwitcher(month: $month)
                    totals(summary)
                    if store.transactions.isEmpty {
                        emptyCard
                    } else {
                        CategoryDonutCard(summary: summary) { id in
                            path.append(CategoryMonthRoute(categoryID: id, month: month))
                        }
                    }
                    BudgetCard(month: month)
                    DuePaymentsCard(month: month)
                    InflationMiniCard { path.append(Route.inflation) }
                    recentCard
                    NavigationLink(value: Route.reports) {
                        Card {
                            HStack {
                                Label("Ayrıntılı raporlar", systemImage: "chart.bar.doc.horizontal")
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding()
            }
            .navigationTitle("Genel rapor")
            .navigationDestination(for: CategoryMonthRoute.self) { CategoryTransactionsView(route: $0) }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .inflation: HomeView(embedded: true)
                case .reports: ReportsView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { CardsView() } label: { Image(systemName: "creditcard") }
                        .accessibilityLabel("Kartlar")
                }
            }
            .sheet(item: $editing) { t in AddTransactionView(editing: t) }
        }
    }

    private func totals(_ s: MonthlySummary) -> some View {
        HStack(spacing: 10) {
            TotalTile(title: "Gelir", value: s.income, color: ExpenseStyle.income)
            TotalTile(title: "Gider", value: s.expense, color: ExpenseStyle.expense)
            TotalTile(title: "Kalan", value: s.net, color: s.net < 0 ? ExpenseStyle.expense : Theme.personal)
        }
    }

    private var emptyCard: some View {
        Card {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.largeTitle)
                .foregroundStyle(Theme.personal)
            Text("Gelir ve giderlerini ekle").font(.title3.bold())
            Text("Her gider, kişisel enflasyon hesabına da veri olur. Market fişlerin otomatik olarak gider kaydedilir.")
                .foregroundStyle(.secondary)
            Button("İlk işlemi ekle", action: onAdd)
                .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private var recentCard: some View {
        let recent = Array(store.transactions.filter { $0.date <= Date() }.prefix(5))
        if !recent.isEmpty {
            Card {
                Text("Son işlemler").font(.headline)
                ForEach(recent) { t in
                    Button { editing = t } label: { TransactionRow(transaction: t, showDate: true) }
                        .buttonStyle(.plain)
                    if t.id != recent.last?.id { Divider() }
                }
            }
        }
    }
}

struct TotalTile: View {
    var title: String
    var value: Decimal
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Fmt.money(value))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Kategori dağılımı: halka grafik. Dilime veya satıra dokununca kategorinin işlemleri açılır.
struct CategoryDonutCard: View {
    @Environment(DataStore.self) private var store
    var summary: MonthlySummary
    var open: (UUID?) -> Void
    @State private var selectedAngle: Double?

    struct Slice: Identifiable {
        var id: String
        var categoryID: UUID?
        var name: String
        var color: Color
        var amount: Double
    }

    var slices: [Slice] {
        summary.byCategory.map { item in
            let c = store.category(item.categoryID)
            return Slice(id: item.categoryID?.uuidString ?? "yok", categoryID: item.categoryID,
                         name: c?.name ?? "Kategorisiz", color: Color(hex: c?.colorHex ?? "#8E8E93"),
                         amount: Money.double(item.amount))
        }
    }

    var body: some View {
        let slices = slices
        Card {
            Text("Giderlerin dağılımı").font(.headline)
            if slices.isEmpty {
                Text("Bu ay gider yok.").foregroundStyle(.secondary)
            } else {
                Chart(slices) { s in
                    SectorMark(angle: .value("Tutar", s.amount), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .foregroundStyle(s.color)
                        .cornerRadius(3)
                }
                .chartAngleSelection(value: $selectedAngle)
                .chartBackground { _ in
                    VStack {
                        Text("Gider").font(.caption).foregroundStyle(.secondary)
                        Text(Fmt.money(summary.expense)).font(.headline.monospacedDigit())
                    }
                }
                .frame(height: 200)
                .onChange(of: selectedAngle) { _, value in
                    guard let value else { return }
                    var running = 0.0
                    for s in slices {
                        running += s.amount
                        if value <= running {
                            open(s.categoryID)
                            break
                        }
                    }
                    selectedAngle = nil
                }
                let total = max(slices.reduce(0) { $0 + $1.amount }, 0.01)
                ForEach(slices) { s in
                    Button { open(s.categoryID) } label: {
                        HStack {
                            Circle().fill(s.color).frame(width: 10, height: 10)
                            Text(s.name)
                            Spacer()
                            Text(Fmt.percent(s.amount / total, digits: 0))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(Fmt.tl(s.amount)).monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Yaklaşan kart son ödemeleri ve taksitler.
struct DuePaymentsCard: View {
    @Environment(DataStore.self) private var store
    var month: MonthKey

    var body: some View {
        let analytics = store.analytics
        let thisMonth = analytics.installmentsDue(in: month)
        let nextMonth = analytics.installmentsDue(in: month.adding(1))
        if !store.cards.isEmpty || thisMonth > 0 || nextMonth > 0 {
            Card {
                Text("Ödenecekler").font(.headline)
                ForEach(store.cards) { card in
                    let service = CardPeriodService(card: card)
                    let st = service.upcomingStatement(transactions: store.transactions)
                    HStack {
                        Image(systemName: "creditcard.fill").foregroundStyle(Color(hex: card.colorHex))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.name)
                            Text("Son ödeme \(Fmt.date(st.due))\(service.isWeekend(st.due) ? " (hafta sonu)" : "")"
                                 + (st.isClosed ? "" : " · dönem sürüyor"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Fmt.money(st.amount)).monospacedDigit()
                    }
                }
                if thisMonth > 0 {
                    LabeledContent("\(month.longLabel) taksitleri", value: Fmt.money(thisMonth))
                }
                if nextMonth > 0 {
                    LabeledContent("Gelecek ay ödenecek taksitler", value: Fmt.money(nextMonth))
                }
            }
        }
    }
}

struct InflationMiniCard: View {
    @Environment(DataStore.self) private var store
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Card {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Enflasyonum").font(.headline)
                        if let annual = store.result.annualRate {
                            Text("Yıllık \(Fmt.percent(annual)) · \(store.cpiBasis.shortTitle) \(Fmt.percent(store.comparableCPI))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Fiş ekledikçe kişisel enflasyonun hesaplanır.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let monthly = store.result.latestMonthlyRate, let m = store.result.monthsWithData.last {
                        VStack(alignment: .trailing, spacing: 2) {
                            ChangeBadge(change: monthly)
                            Text(m.longLabel).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
