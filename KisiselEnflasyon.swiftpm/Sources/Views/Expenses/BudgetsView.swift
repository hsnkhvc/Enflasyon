import SwiftUI

/// Özet ekranındaki bütçe kartı: en kötü durumdaki limitleri gösterir.
struct BudgetCard: View {
    @Environment(DataStore.self) private var store
    var month: MonthKey

    var body: some View {
        let statuses = store.budgetStatuses(for: month)
        NavigationLink { BudgetsView() } label: {
            Card {
                HStack {
                    Text("Bütçe").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                if statuses.isEmpty {
                    Text("Kategori başına aylık limit koy; sınıra yaklaşınca ve aşınca haber verelim.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(statuses.prefix(3)) { BudgetRow(status: $0) }
                    if statuses.count > 3 {
                        Text("+\(statuses.count - 3) limit daha").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct BudgetRow: View {
    @Environment(DataStore.self) private var store
    var status: BudgetStatus

    private var tint: Color {
        switch status.level {
        case .ok: return Color.green
        case .warning: return Color.orange
        case .over: return Color.red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if status.limit.categoryID == nil {
                    Image(systemName: "sum")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.personal)
                        .frame(width: 30, height: 30)
                        .background(Theme.personal.opacity(0.15), in: Circle())
                } else {
                    CategoryBadge(category: store.category(status.limit.categoryID), size: 30)
                }
                Text(store.budgetName(status.limit)).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Fmt.money(status.spent)) / \(Fmt.money(status.limit.amount))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: min(max(status.ratio, 0), 1))
                .tint(tint)
            HStack {
                if status.remaining >= 0 {
                    Text("Kalan \(Fmt.money(status.remaining))")
                } else {
                    Text("\(Fmt.money(-status.remaining)) aşıldı").foregroundStyle(Color.red)
                }
                Spacer()
                Text("%\(Int(status.ratio * 100))")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            if let projected = status.projected {
                Text("Bu hızla ay sonunda yaklaşık \(Fmt.money(projected))")
                    .font(.caption)
                    .foregroundStyle(status.projectedOver ? Color.orange : Color.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

struct BudgetsView: View {
    @Environment(DataStore.self) private var store
    @State private var month = MonthKey(Date())
    @State private var editing: BudgetLimit?
    @State private var showAdd = false

    var body: some View {
        let statuses = store.budgetStatuses(for: month)
        List {
            Section { MonthSwitcher(month: $month) }
            if statuses.isEmpty {
                Section {
                    ContentUnavailableView("Henüz limit yok", systemImage: "target",
                                           description: Text("Market, kira, eğlence gibi kategoriler ya da tüm giderler için aylık limit koy."))
                }
            } else {
                Section {
                    ForEach(statuses) { status in
                        Button { editing = status.limit } label: { BudgetRow(status: status) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button(role: .destructive) { store.deleteBudget(status.limit.id) } label: {
                                    Label("Sil", systemImage: "trash")
                                }
                            }
                    }
                } footer: {
                    Text("Limitin %80'ine ulaşınca ve aşınca uygulama açıkken uyarı çıkar. Düzenlemek için dokun, silmek için sola kaydır.")
                }
            }
        }
        .navigationTitle("Bütçe limitleri")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Limit ekle")
            }
        }
        .sheet(item: $editing) { BudgetEditView(budget: $0) }
        .sheet(isPresented: $showAdd) { BudgetEditView(budget: nil) }
    }
}

struct BudgetEditView: View {
    var budget: BudgetLimit?
    @Environment(DataStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var categoryID: UUID?
    @State private var amountText = ""
    @State private var loaded = false

    private var amount: Decimal? { Money.parse(amountText).map { Money.round($0) } }

    /// Limiti olmayan kategoriler (düzenlenen limitin kendi kategorisi hariç tutulmaz).
    private var available: [ExpenseCategory] {
        let used = Set(store.budgets.filter { $0.id != budget?.id }.compactMap(\.categoryID))
        return store.categories(.expense).filter { !used.contains($0.id) }
    }

    private var totalAvailable: Bool {
        !store.budgets.contains { $0.categoryID == nil && $0.id != budget?.id }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Kategori") {
                    if totalAvailable {
                        row(title: "Tüm giderler (toplam)", icon: "sum", id: nil)
                    }
                    ForEach(available) { c in
                        Button { categoryID = c.id } label: {
                            HStack {
                                CategoryBadge(category: c, size: 28)
                                Text(c.name)
                                Spacer()
                                if categoryID == c.id { Image(systemName: "checkmark").foregroundStyle(Theme.personal) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section {
                    HStack {
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                        Text("₺ / ay").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Aylık limit")
                } footer: {
                    Text("Seçtiğin kategorinin her ay harcayabileceğin en yüksek tutar.")
                }
                if let budget {
                    Section {
                        Button("Limiti sil", role: .destructive) {
                            store.deleteBudget(budget.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(budget == nil ? "Yeni limit" : "Limiti düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        guard let amount, amount > 0 else { return }
                        store.save(BudgetLimit(id: budget?.id ?? UUID(), categoryID: categoryID, amount: amount,
                                               createdAt: budget?.createdAt ?? Date()))
                        dismiss()
                    }
                    .disabled((amount ?? 0) <= 0 || !isSelectionValid)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let budget {
                    categoryID = budget.categoryID
                    amountText = Fmt.editable(budget.amount)
                } else if !totalAvailable {
                    categoryID = available.first?.id
                }
            }
        }
    }

    /// Toplam limit varsa ve yeni limit toplam için seçiliyse kaydedilemez.
    private var isSelectionValid: Bool {
        if categoryID == nil { return totalAvailable }
        return available.contains { $0.id == categoryID }
    }

    private func row(title: String, icon: String, id: UUID?) -> some View {
        Button { categoryID = id } label: {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.personal)
                    .frame(width: 28, height: 28)
                    .background(Theme.personal.opacity(0.15), in: Circle())
                Text(title)
                Spacer()
                if categoryID == id { Image(systemName: "checkmark").foregroundStyle(Theme.personal) }
            }
        }
        .buttonStyle(.plain)
    }
}
