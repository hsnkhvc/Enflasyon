import Foundation

/// Aylık bütçe limiti. `categoryID` nil ise tüm giderlerin toplamı için geçerlidir.
struct BudgetLimit: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var categoryID: UUID?
    var amount: Decimal
    var createdAt: Date

    init(id: UUID = UUID(), categoryID: UUID?, amount: Decimal, createdAt: Date = Date()) {
        self.id = id
        self.categoryID = categoryID
        self.amount = amount
        self.createdAt = createdAt
    }
}

enum BudgetLevel: Int, Comparable, Sendable {
    case ok = 0
    /// Limitin %80'ine ulaşıldı.
    case warning = 1
    /// Limit doldu ya da aşıldı.
    case over = 2

    static func < (a: BudgetLevel, b: BudgetLevel) -> Bool { a.rawValue < b.rawValue }
}

struct BudgetStatus: Identifiable, Sendable {
    var limit: BudgetLimit
    var spent: Decimal
    /// 0.85 = limitin %85'i harcandı.
    var ratio: Double
    var level: BudgetLevel
    /// Bu ayın hızıyla ay sonunda tahmini harcama (yalnızca içinde bulunulan ay ve yeterli veri varsa).
    var projected: Decimal?

    var id: UUID { limit.id }
    /// Negatifse limit aşılmıştır.
    var remaining: Decimal { limit.amount - spent }
    var projectedOver: Bool { projected.map { $0 > limit.amount } ?? false }
}

enum BudgetService {
    static let warningRatio = 0.8

    static func level(spent: Decimal, limit: Decimal) -> BudgetLevel {
        guard limit > 0 else { return .ok }
        if spent >= limit { return .over }
        if Money.double(spent / limit) >= warningRatio { return .warning }
        return .ok
    }

    /// `month` için tüm limitlerin durumu; en kötüden iyiye sıralı.
    static func statuses(limits: [BudgetLimit], analytics: ExpenseAnalytics, month: MonthKey,
                         now: Date = Date()) -> [BudgetStatus] {
        guard !limits.isEmpty else { return [] }
        let summary = analytics.summary(for: month)
        let calendar = analytics.calendar
        let isCurrent = MonthKey(now, calendar: calendar) == month
        let daysInMonth = calendar.range(of: .day, in: .month, for: analytics.monthInterval(month).start)?.count ?? 30
        let elapsed = calendar.component(.day, from: now)

        let result = limits.filter { $0.amount > 0 }.map { limit -> BudgetStatus in
            let spent: Decimal
            if let id = limit.categoryID {
                spent = summary.byCategory.first { $0.categoryID == id }?.amount ?? 0
            } else {
                spent = summary.expense
            }
            var projected: Decimal?
            // İlk günlerde tahmin anlamsız: en az 7 gün geçmiş ve harcama olmalı.
            if isCurrent, elapsed >= 7, spent > 0 {
                projected = Money.round(spent / Decimal(elapsed) * Decimal(daysInMonth))
            }
            return BudgetStatus(limit: limit, spent: spent,
                                ratio: Money.double(spent / limit.amount),
                                level: level(spent: spent, limit: limit.amount),
                                projected: projected)
        }
        return result.sorted { ($0.level, $0.ratio) > ($1.level, $1.ratio) }
    }

    /// Önceki duruma göre kötüleşenler (ok → uyarı, uyarı → aşıldı, ok → aşıldı).
    static func worsened(previous: [UUID: BudgetLevel], now: [BudgetStatus]) -> [BudgetStatus] {
        now.filter { $0.level > (previous[$0.limit.id] ?? .ok) }
    }
}

extension Ledger {
    /// Bir kategori (ya da toplam) için tek limit tutulur; aynısı varsa güncellenir.
    mutating func upsertBudget(_ budget: BudgetLimit) {
        if let i = budgets.firstIndex(where: { $0.id == budget.id }) {
            budgets[i] = budget
            return
        }
        if let i = budgets.firstIndex(where: { $0.categoryID == budget.categoryID }) {
            budgets[i].amount = budget.amount
            return
        }
        budgets.append(budget)
    }

    mutating func deleteBudget(_ id: UUID) {
        budgets.removeAll { $0.id == id }
    }
}
