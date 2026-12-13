import SwiftUI

extension Color {
    /// "#RRGGBB" biçimindeki rengi çözer.
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt64(s, radix: 16) ?? 0x8E8E93
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

enum ExpenseStyle {
    static let income = Color.green
    static let expense = Color.red

    static let palette = ["#34C759", "#FF9500", "#AF52DE", "#FFCC00", "#007AFF", "#FF3B30", "#FF2D55",
                          "#5856D6", "#5AC8FA", "#A2845E", "#30B0C7", "#00C7BE", "#8E8E93", "#1C1C1E"]

    static let icons = ["cart", "fork.knife", "cup.and.saucer", "house", "bolt", "drop", "flame", "wifi",
                        "phone", "car", "bus", "fuelpump", "airplane", "cross.case", "pills", "tshirt",
                        "bag", "book", "graduationcap", "film", "gamecontroller", "music.note", "sofa",
                        "pawprint", "gift", "heart", "figure.run", "scissors", "wrench.and.screwdriver",
                        "creditcard", "banknote", "briefcase", "plus.circle", "tray.and.arrow.down", "tag",
                        "ellipsis.circle"]

    static func amountColor(_ kind: TransactionKind) -> Color { kind == .income ? income : .primary }
}

struct CategoryBadge: View {
    var category: ExpenseCategory?
    var size: CGFloat = 36

    var body: some View {
        let color = Color(hex: category?.colorHex ?? "#8E8E93")
        Image(systemName: category?.icon ?? "questionmark")
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.15), in: Circle())
    }
}

/// ← Aralık 2026 →
struct MonthSwitcher: View {
    @Binding var month: MonthKey

    var body: some View {
        HStack {
            Button { month = month.adding(-1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Önceki ay")
            Spacer()
            Text(month.longLabel).font(.headline)
            Spacer()
            Button { month = month.adding(1) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("Sonraki ay")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
    }
}

struct TransactionRow: View {
    @Environment(DataStore.self) private var store
    var transaction: MoneyTransaction
    var showDate = false

    var body: some View {
        let category = store.category(transaction.categoryID)
        HStack(spacing: 12) {
            CategoryBadge(category: category)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(category)).lineLimit(2)
                Text(subtitle(category))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(Fmt.signedMoney(transaction.signedAmount))
                .monospacedDigit()
                .foregroundStyle(ExpenseStyle.amountColor(transaction.kind))
        }
        .accessibilityElement(children: .combine)
    }

    private func title(_ category: ExpenseCategory?) -> String {
        transaction.note.isEmpty ? (category?.name ?? "Kategorisiz") : transaction.note
    }

    private func subtitle(_ category: ExpenseCategory?) -> String {
        var parts: [String] = []
        if showDate { parts.append(Fmt.shortDate(transaction.date)) }
        if !transaction.note.isEmpty { parts.append(category?.name ?? "Kategorisiz") }
        if let card = store.card(transaction.cardID) {
            parts.append(card.name)
        } else if transaction.receiptID == nil {
            parts.append(transaction.paymentMethod.title)
        }
        if let i = transaction.installmentIndex, let plan = store.plan(transaction.installmentPlanID) {
            parts.append("Taksit \(i)/\(plan.count)")
        }
        if transaction.recurringRuleID != nil { parts.append("Tekrarlayan") }
        if transaction.receiptID != nil { parts.append("Fiş") }
        return parts.joined(separator: " · ")
    }
}

/// Gezinme hedefleri.
struct CategoryMonthRoute: Hashable {
    var categoryID: UUID?
    var month: MonthKey
}

/// Bir kategorinin o aydaki işlemleri.
struct CategoryTransactionsView: View {
    @Environment(DataStore.self) private var store
    var route: CategoryMonthRoute
    @State private var editing: MoneyTransaction?

    var body: some View {
        let interval = store.analytics.monthInterval(route.month)
        let items = store.transactions.filter {
            $0.kind == .expense && $0.categoryID == route.categoryID && $0.date >= interval.start && $0.date < interval.end
        }
        List {
            Section {
                LabeledContent("Toplam", value: Fmt.money(items.reduce(Decimal(0)) { $0 + $1.amount }))
            }
            Section {
                ForEach(items) { t in
                    Button { editing = t } label: { TransactionRow(transaction: t, showDate: true) }
                        .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(store.category(route.categoryID)?.name ?? "Kategorisiz")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { t in AddTransactionView(editing: t) }
    }
}

/// Seçim satırı için sayı listesi (1-31).
struct DayPicker: View {
    var title: String
    @Binding var day: Int

    var body: some View {
        Picker(title, selection: $day) {
            ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
        }
    }
}
