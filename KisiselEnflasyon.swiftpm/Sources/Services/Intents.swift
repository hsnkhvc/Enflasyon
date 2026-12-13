import AppIntents
import Foundation

/// Siri ve Kısayollar'daki kategori seçimi.
struct ExpenseCategoryEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Kategori"
    static var defaultQuery = ExpenseCategoryQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ExpenseCategoryQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [ExpenseCategoryEntity] {
        DataStore.shared.categories(.expense)
            .filter { identifiers.contains($0.id) }
            .map { ExpenseCategoryEntity(id: $0.id, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [ExpenseCategoryEntity] {
        DataStore.shared.categories(.expense).map { ExpenseCategoryEntity(id: $0.id, name: $0.name) }
    }
}

/// "Harcama ekle": Siri'den, Kısayollar'dan ya da Apple Pay otomasyonundan çağrılır.
struct AddExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Harcama ekle"
    static var description = IntentDescription("Kişisel Enflasyon'a bugünün tarihiyle bir harcama kaydeder.")

    @Parameter(title: "Tutar (₺)", requestValueDialog: "Kaç lira?")
    var amount: Double

    @Parameter(title: "Kategori")
    var category: ExpenseCategoryEntity?

    @Parameter(title: "Açıklama")
    var note: String?

    @Parameter(title: "Kartla ödendi", default: false)
    var paidWithCard: Bool

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let value = Money.round(Decimal(amount))
        guard value > 0 else {
            return .result(dialog: IntentDialog(stringLiteral: "Tutar sıfırdan büyük olmalı. Harcama eklenmedi."))
        }
        let store = DataStore.shared
        let categoryID = category?.id ?? store.fallbackCategoryID(.expense)
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        store.save(MoneyTransaction(kind: .expense, amount: value, date: Date(), note: trimmed,
                                    paymentMethod: paidWithCard ? .creditCard : .cash, categoryID: categoryID))
        let name = store.category(categoryID)?.name ?? "Diğer"
        return .result(dialog: IntentDialog(stringLiteral: "\(Fmt.money(value)) eklendi: \(name)."))
    }
}

/// "Bu ay ne kadar harcadım?"
struct MonthSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Bu ayki harcamam"
    static var description = IntentDescription("Bu ayın toplam gelir ve giderini söyler.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = DataStore.shared
        let summary = store.analytics.summary(for: MonthKey(Date()))
        guard summary.expense > 0 || summary.income > 0 else {
            return .result(dialog: IntentDialog(stringLiteral: "Bu ay henüz kayıt yok."))
        }
        var text = "Bu ay \(Fmt.money(summary.expense)) harcadın"
        if summary.income > 0 { text += ", \(Fmt.money(summary.income)) gelirin var" }
        text += "."
        if let worst = store.budgetStatuses(for: MonthKey(Date())).first, worst.level != .ok {
            text += " \(store.budgetName(worst.limit)) bütçesinin %\(Int(worst.ratio * 100)) kadarını kullandın."
        }
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct KisiselEnflasyonShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: ["Harcama ekle \(.applicationName)", "\(.applicationName) harcama ekle"],
            shortTitle: "Harcama ekle",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: MonthSummaryIntent(),
            phrases: ["Bu ay ne kadar harcadım \(.applicationName)", "\(.applicationName) bu ay özeti"],
            shortTitle: "Bu ayki harcamam",
            systemImageName: "chart.pie"
        )
    }
}
