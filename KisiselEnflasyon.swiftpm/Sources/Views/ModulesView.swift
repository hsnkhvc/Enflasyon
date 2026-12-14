import SwiftUI

/// Ana sayfa: uygulamanın modüllerine tek yerden giriş. Her modül kendi ekranını açar.
struct ModulesView: View {
    @Environment(DataStore.self) private var store
    @State private var flow: ScanFlowView.Mode?
    @State private var path = NavigationPath()

    private enum Route: Hashable { case inflation }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    monthStrip
                    InflationMiniCard { path.append(Route.inflation) }
                    shoppingModules
                    moneyModules
                    ToolsCard()
                    dataModules
                }
                .padding()
            }
            .navigationTitle("Ana sayfa")
            .navigationDestination(for: Route.self) { _ in HomeView(embedded: true) }
            .sheet(item: $flow) { mode in ScanFlowView(mode: mode) }
        }
    }

    private var monthStrip: some View {
        let s = store.analytics.summary(for: MonthKey(Date()))
        return Card {
            Text("Bu ay").font(.headline)
            HStack(spacing: 10) {
                TotalTile(title: "Gelir", value: s.income, color: ExpenseStyle.income)
                TotalTile(title: "Gider", value: s.expense, color: ExpenseStyle.expense)
                TotalTile(title: "Kalan", value: s.net, color: s.net < 0 ? ExpenseStyle.expense : Theme.personal)
            }
        }
    }

    private var shoppingModules: some View {
        ModuleSection(title: "Alışveriş ve enflasyon") {
            ModuleButton(title: "Fiş tara", symbol: "doc.viewfinder", color: .indigo,
                         subtitle: "Kamerayla ekle") { flow = .scan }
            ModuleTile(title: "Fişler", symbol: "doc.text.fill", color: .blue,
                       subtitle: "\(store.receipts.count) fiş") { ReceiptsView() }
            ModuleTile(title: "Ürünler ve fiyatlar", symbol: "cart.fill", color: .green,
                       subtitle: "\(store.products.count) ürün") { ProductsView() }
            ModuleTile(title: "Raporlar", symbol: "chart.bar.doc.horizontal.fill", color: .orange,
                       subtitle: "Aylık oranlar") { ReportsView() }
        }
    }

    private var moneyModules: some View {
        ModuleSection(title: "Para yönetimi") {
            ModuleTile(title: "Bütçe limitleri", symbol: "target", color: .red,
                       subtitle: "\(store.budgets.count) limit") { BudgetsView() }
            ModuleTile(title: "Kartlar", symbol: "creditcard.fill", color: .purple,
                       subtitle: "Son ödeme, taksit") { CardsView() }
            ModuleTile(title: "Tekrarlayan işlemler", symbol: "arrow.triangle.2.circlepath", color: .teal,
                       subtitle: "Maaş, fatura") { RecurringRulesView() }
            ModuleTile(title: "Kategoriler", symbol: "tag.fill", color: .pink,
                       subtitle: "Düzenle") { CategoriesView() }
        }
    }

    private var dataModules: some View {
        ModuleSection(title: "Veri") {
            ModuleTile(title: "Dışa aktar ve yedekle", symbol: "square.and.arrow.up.fill", color: .gray,
                       subtitle: "CSV, yedek") { DataExportView() }
        }
    }
}

struct ModuleSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        Card {
            Text(title).font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                content
            }
        }
    }
}

private struct ModuleLabel: View {
    var title: String
    var symbol: String
    var color: Color
    var subtitle: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ModuleTile<D: View>: View {
    var title: String
    var symbol: String
    var color: Color
    var subtitle: String
    @ViewBuilder var destination: D

    var body: some View {
        NavigationLink {
            destination
        } label: {
            ModuleLabel(title: title, symbol: symbol, color: color, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }
}

struct ModuleButton: View {
    var title: String
    var symbol: String
    var color: Color
    var subtitle: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ModuleLabel(title: title, symbol: symbol, color: color, subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }
}
