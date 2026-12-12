import SwiftUI

struct TransactionFilter: Equatable {
    var kind: TransactionKind?
    var categoryID: UUID?
    var cardID: UUID?
    var useDates = false
    var start = Calendar.turkey.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    var end = Date()

    var isActive: Bool { kind != nil || categoryID != nil || cardID != nil || useDates }
}

/// İşlemler sekmesi: günlere göre gruplu liste, arama ve filtre.
struct TransactionListView: View {
    @Environment(DataStore.self) private var store
    @State private var search = ""
    @State private var filter = TransactionFilter()
    @State private var showFilter = false
    @State private var editing: MoneyTransaction?
    @State private var deleting: MoneyTransaction?

    private var items: [MoneyTransaction] {
        let query = TextNormalizer.fold(search.trimmingCharacters(in: .whitespaces))
        let calendar = Calendar.turkey
        return store.transactions.filter { t in
            if let k = filter.kind, t.kind != k { return false }
            if let c = filter.categoryID, t.categoryID != c { return false }
            if let card = filter.cardID, t.cardID != card { return false }
            if filter.useDates {
                let day = calendar.startOfDay(for: t.date)
                if day < calendar.startOfDay(for: filter.start) || day > calendar.startOfDay(for: filter.end) { return false }
            }
            if !query.isEmpty {
                let text = TextNormalizer.fold(t.note + " " + (store.category(t.categoryID)?.name ?? ""))
                if !text.contains(query) { return false }
            }
            return true
        }
    }

    private var grouped: [(day: Date, items: [MoneyTransaction])] {
        let calendar = Calendar.turkey
        return Dictionary(grouping: items) { calendar.startOfDay(for: $0.date) }
            .map { ($0.key, $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(grouped, id: \.day) { group in
                    Section {
                        ForEach(group.items) { t in
                            Button { editing = t } label: { TransactionRow(transaction: t) }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { deleting = t } label: { Label("Sil", systemImage: "trash") }
                                    Button { editing = t } label: { Label("Düzenle", systemImage: "pencil") }
                                        .tint(.blue)
                                }
                        }
                    } header: {
                        HStack {
                            Text(Fmt.date(group.day))
                            Spacer()
                            Text(Fmt.signedMoney(group.items.reduce(Decimal(0)) { $0 + $1.signedAmount }))
                                .monospacedDigit()
                        }
                    }
                }
            }
            .overlay {
                if store.transactions.isEmpty {
                    ContentUnavailableView("Henüz işlem yok", systemImage: "list.bullet",
                                           description: Text("Alttaki + ile gelir veya gider ekle."))
                } else if items.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .searchable(text: $search, prompt: "Not veya kategori ara")
            .navigationTitle("İşlemler")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showFilter = true } label: {
                        Image(systemName: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filtre")
                }
            }
            .sheet(item: $editing) { t in AddTransactionView(editing: t) }
            .sheet(isPresented: $showFilter) { TransactionFilterView(filter: $filter) }
            .confirmationDialog(deleting?.installmentPlanID != nil ? "Bu bir taksit. Ne silinsin?" : deleteQuestion,
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { t in
                if let planID = t.installmentPlanID {
                    Button("Yalnızca bu taksit", role: .destructive) { store.deleteTransaction(t.id) }
                    Button("Tüm planı sil", role: .destructive) { store.deleteInstallmentPlan(planID) }
                } else {
                    Button("Sil", role: .destructive) { store.deleteTransaction(t.id) }
                }
            }
        }
    }

    private var deleteQuestion: String {
        deleting?.receiptID != nil ? "Bu gider bir fişe bağlı. Fiş de silinsin mi?" : "Bu işlem silinsin mi?"
    }
}

struct TransactionFilterView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: TransactionFilter

    var body: some View {
        NavigationStack {
            Form {
                Picker("Tür", selection: $filter.kind) {
                    Text("Tümü").tag(TransactionKind?.none)
                    ForEach(TransactionKind.allCases) { Text($0.title).tag(TransactionKind?.some($0)) }
                }
                Picker("Kategori", selection: $filter.categoryID) {
                    Text("Tümü").tag(UUID?.none)
                    ForEach(store.categories(.expense, includeHidden: true) + store.categories(.income, includeHidden: true)) { c in
                        Label(c.name, systemImage: c.icon).tag(UUID?.some(c.id))
                    }
                }
                if !store.cards.isEmpty {
                    Picker("Kart", selection: $filter.cardID) {
                        Text("Tümü").tag(UUID?.none)
                        ForEach(store.cards) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
                Section {
                    Toggle("Tarih aralığı", isOn: $filter.useDates.animation())
                    if filter.useDates {
                        DatePicker("Başlangıç", selection: $filter.start, displayedComponents: .date)
                        DatePicker("Bitiş", selection: $filter.end, in: filter.start..., displayedComponents: .date)
                    }
                }
                if filter.isActive {
                    Button("Filtreleri temizle", role: .destructive) { filter = TransactionFilter() }
                }
            }
            .navigationTitle("Filtre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Tamam") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
